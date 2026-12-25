#!/usr/bin/env python3
"""Choose conservative CI scopes before invoking Flutter's package tooling.

flutter_plugin_tools owns Package test selection and execution. This adapter
uses tracked pubspec manifests only to recognize Package paths on both PR base
and head, then applies bili-specific App/shared-package/documentation rules.
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
from dataclasses import dataclass
from pathlib import PurePosixPath
from typing import Iterable

SHARED_PACKAGE_ROOTS = ("packages/data/", "packages/model/")
PACKAGE_DOCUMENT_NAMES = {"AGENTS.md", "README.md", "CONTRIBUTING.md", "CHANGELOG.md"}
ROOT_DOCUMENT_FILES = {
    "AUTHORS", "CONTRIBUTING.md", "LICENSE", "README.md",
    "SUGGESTED_REVIEWERS.md", "AGENTS.md",
    ".github/PULL_REQUEST_TEMPLATE.md",
}


@dataclass(frozen=True)
class TestScope:
    package_test_mode: str
    run_app_tests: bool
    run_static_checks: bool
    run_builds: bool
    reason: str


def _is_root_document(path: str) -> bool:
    if path in ROOT_DOCUMENT_FILES:
        return True
    if path.startswith(("docs/", ".agents/", ".github/ISSUE_TEMPLATE/")):
        return True
    if path.startswith(".github/") and path.count("/") == 1 and path.endswith(".md"):
        return True
    return path.endswith(".md") and "/" not in path


def _is_package_document(path: str) -> bool:
    return path == "packages/AGENTS.md" or PurePosixPath(path).name in PACKAGE_DOCUMENT_NAMES


def _is_package_test_or_fixture(path: str) -> bool:
    parts = path.split("/")
    return _is_package_document(path) or "test" in parts or "testing" in parts


def _is_analyzer_config(path: str) -> bool:
    return PurePosixPath(path).name == "analysis_options.yaml"


def _requires_app_tests(path: str) -> bool:
    if path.startswith("app/"):
        if _is_analyzer_config(path):
            return False
        if _is_app_non_runtime(path):
            # App test sources and non-Markdown fixtures affect test results;
            # generated inventories and other Markdown documentation do not.
            return path.startswith("app/test/") and not path.endswith(".md")
        return True
    if path.startswith("packages/"):
        return not _is_package_test_or_fixture(path) and not _is_analyzer_config(path)
    return not _is_non_runtime_global(path)


def _is_app_non_runtime(path: str) -> bool:
    return (
        path.startswith(("app/test/", "app/docs/"))
        or PurePosixPath(path).name in PACKAGE_DOCUMENT_NAMES
    )


def _is_non_runtime_global(path: str) -> bool:
    return (
        _is_root_document(path)
        or path.startswith((".github/", "tool/"))
        or path in {"analysis_options.yaml", ".repo_tool_config.yaml"}
    )


def _needs_static_checks(path: str) -> bool:
    if path == ".repo_tool_config.yaml":
        return False
    if path.startswith("app/"):
        if _is_analyzer_config(path):
            return True
        if _is_app_non_runtime(path):
            return path.endswith(".dart")
        return path.endswith((".dart", ".yaml", ".yml")) or path == "app/pubspec.yaml"
    if path.startswith("packages/"):
        if _is_package_document(path):
            return False
        return path.endswith((".dart", ".yaml", ".yml"))
    if path.startswith("tool/"):
        return path.endswith(".dart")
    if _is_non_runtime_global(path) and not path == "analysis_options.yaml":
        return False
    return True


def _requires_runtime_build(path: str) -> bool:
    if _is_analyzer_config(path):
        return False
    if path.startswith("app/"):
        return not _is_app_non_runtime(path)
    if path.startswith("packages/"):
        return not _is_package_test_or_fixture(path)
    return not _is_non_runtime_global(path)


def _validate_git_revision(revision: str) -> None:
    """Reject option-shaped or malformed revisions before passing them to Git."""
    if (
        not revision
        or revision.startswith("-")
        or ".." in revision
        or "\0" in revision
        or any(character.isspace() for character in revision)
    ):
        raise ValueError(f"Unsafe Git revision: {revision!r}")


def _discover_package_roots(revision: str) -> tuple[str, ...]:
    """Discover Package roots from tracked pubspec manifests at a Git revision."""
    _validate_git_revision(revision)

    output = subprocess.run(
        [
            "git", "ls-tree", "-r", "-z", "--name-only", "--full-tree",
            "--end-of-options", revision, "--", "packages",
        ],
        check=True, text=True, capture_output=True,
    ).stdout
    paths = [path for path in output.split("\0") if path]
    return tuple(sorted({
        path.removesuffix("/pubspec.yaml") + "/"
        for path in paths
        if path.startswith("packages/") and path.endswith("/pubspec.yaml")
    }))


def _discover_package_roots_for_diff(base_revision: str) -> tuple[str, ...]:
    """Discover the union of Package roots present at the PR base and head."""
    return tuple(dict.fromkeys((
        *_discover_package_roots(base_revision),
        *_discover_package_roots("HEAD"),
    )))


def classify_changes(
    changes: Iterable[tuple[str, str]], *,
    is_main_push: bool = False,
    package_roots: Iterable[str] | None = None,
) -> TestScope:
    """Return full, selective, or skip package test mode plus build/test gates.

    Each change is a (status, repository-relative path) pair. Git is invoked
    with --no-renames so a package move is represented by a deletion and an
    addition; deleting a package manifest forces the safe full matrix.
    """
    if is_main_push:
        return TestScope(
            "full", True, True, True, "push to main always runs all checks and the full matrix"
        )

    entries = list(changes)
    if not entries:
        return TestScope("skip", False, False, False, "no changed files")

    paths = [path.replace("\\", "/") for _, path in entries]
    package_paths = [path for path in paths if path.startswith("packages/")]
    app_paths = [path for path in paths if path.startswith("app/")]
    global_paths = [
        path for path in paths
        if not path.startswith(("packages/", "app/"))
        and path != ".repo_tool_config.yaml" and not _is_root_document(path)
    ]

    if package_paths:
        discovered_roots = tuple(package_roots or ())
        # Omitting discovery data is not evidence that every path is known.
        # Treat it as an unknown-package change and fail safe to the full matrix.
        unknown_package_paths = [
            path for path in package_paths
            if path != "packages/AGENTS.md"
            and not any(path.startswith(root) for root in discovered_roots)
        ]
        shared_package_runtime_changes = any(
            path.startswith(root) and not _is_package_test_or_fixture(path)
            for path in package_paths for root in SHARED_PACKAGE_ROOTS
        )
        package_document_changes = any(_is_package_document(path) for path in package_paths)
        added_package_manifest = any(
            status == "A" and path.endswith("/pubspec.yaml") for status, path in entries
        )
        deleted_package_manifest = any(
            status == "D" and path.endswith("/pubspec.yaml") for status, path in entries
        )

        if (
            unknown_package_paths or shared_package_runtime_changes
            or package_document_changes or added_package_manifest
            or deleted_package_manifest or global_paths
        ):
            reasons = []
            if unknown_package_paths:
                reasons.append("path is not inside a Package discovered from pubspec.yaml")
            if shared_package_runtime_changes:
                reasons.append("shared data/model package has downstream consumers")
            if package_document_changes:
                reasons.append("package documentation has contract tests")
            if added_package_manifest:
                reasons.append("new package manifest was added")
            if deleted_package_manifest:
                reasons.append("package manifest was deleted or moved")
            if global_paths:
                reasons.append("repository-level configuration changed")
            package_mode = "full"
            reason = "; ".join(reasons)
        else:
            package_mode = "selective"
            reason = "package changes are selected by flutter_plugin_tools"

        runtime_package_changes = any(
            _requires_app_tests(path) for path in package_paths
        )
        run_app_tests = any(_requires_app_tests(path) for path in paths)
        run_builds = any(_requires_runtime_build(path) for path in paths)
        run_static_checks = any(_needs_static_checks(path) for path in paths)
        if not run_app_tests:
            reason += "; only package tests/docs changed, so App tests are unnecessary"
        if not run_builds:
            reason += "; no runtime build inputs changed"
        return TestScope(
            package_mode, run_app_tests, run_static_checks, run_builds, reason
        )

    if paths and all(path == ".repo_tool_config.yaml" for path in paths):
        # This file configures flutter_plugin_tools' validate command. CI invokes
        # dart-test, which does not read it, so Package tests need not run.
        return TestScope(
            "skip", False, False, False,
            ".repo_tool_config.yaml configures validate, not any CI command",
        )

    if global_paths:
        run_static_checks = any(_needs_static_checks(path) for path in paths)
        run_builds = any(_requires_runtime_build(path) for path in paths)
        run_app_tests = any(_requires_app_tests(path) for path in paths)
        return TestScope(
            "full", run_app_tests, run_static_checks, run_builds,
            "repository-level or unclassified files changed; use the safe full Package matrix",
        )

    if app_paths:
        run_app_tests = any(_requires_app_tests(path) for path in app_paths)
        run_static_checks = any(_needs_static_checks(path) for path in app_paths)
        run_builds = any(_requires_runtime_build(path) for path in app_paths)
        return TestScope(
            "skip", run_app_tests, run_static_checks, run_builds,
            "App changes select App tests when needed; analyzer-only changes run static checks without App tests or runtime builds",
        )

    return TestScope("skip", False, False, False, "documentation-only change")


def _read_git_changes(base_ref: str) -> list[tuple[str, str]]:
    _validate_git_revision(base_ref)

    merge_base = subprocess.run(
        ["git", "merge-base", "--end-of-options", base_ref, "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout.strip()
    output = subprocess.run(
        ["git", "diff", "--name-status", "--no-renames", "-z", merge_base, "HEAD"],
        check=True, text=True, capture_output=True,
    ).stdout
    fields = output.split("\0")
    if fields and not fields[-1]:
        fields.pop()
    if len(fields) % 2:
        raise RuntimeError(f"Unexpected git diff --name-status output: {output!r}")
    return [(fields[index], fields[index + 1]) for index in range(0, len(fields), 2)]


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--base-ref", default="main")
    args = parser.parse_args()

    is_main_push = os.environ.get("GITHUB_REF") == "refs/heads/main"
    try:
        scope = (
            TestScope("full", True, True, True, "push to main always runs all checks and the full matrix")
            if is_main_push else classify_changes(
                _read_git_changes(args.base_ref),
                package_roots=_discover_package_roots_for_diff(args.base_ref),
            )
        )
    except (OSError, subprocess.CalledProcessError, RuntimeError, ValueError) as error:
        print(f"Unable to determine changed-file scope: {error}", file=sys.stderr)
        scope = TestScope(
            "full", True, True, True, "scope detection failed; fail safe to all tests and builds"
        )

    print(f"Package test mode: {scope.package_test_mode}")
    print(f"Run App tests: {str(scope.run_app_tests).lower()}")
    print(f"Run static checks: {str(scope.run_static_checks).lower()}")
    print(f"Run runtime builds: {str(scope.run_builds).lower()}")
    print(f"Reason: {scope.reason}")

    output_path = os.environ.get("GITHUB_OUTPUT")
    output = (
        f"package_test_mode={scope.package_test_mode}\n"
        f"run_app_tests={str(scope.run_app_tests).lower()}\n"
        f"run_static_checks={str(scope.run_static_checks).lower()}\n"
        f"run_builds={str(scope.run_builds).lower()}\n"
        f"reason={scope.reason}\n"
    )
    if output_path:
        with open(output_path, "a", encoding="utf-8") as output_file:
            output_file.write(output)
    else:
        sys.stdout.write(output)

    summary_path = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary_path:
        with open(summary_path, "a", encoding="utf-8") as summary_file:
            summary_file.write(
                "## CI change scope\n\n"
                "| Gate | Decision |\n| --- | --- |\n"
                f"| Package tests | {scope.package_test_mode} |\n"
                f"| App tests | {str(scope.run_app_tests).lower()} |\n"
                f"| Flutter static checks | {str(scope.run_static_checks).lower()} |\n"
                f"| Android/Web runtime builds | {str(scope.run_builds).lower()} |\n\n"
                f"**Reason:** {scope.reason}\n"
            )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
