#!/usr/bin/env python3
"""Choose a conservative CI test scope before invoking Flutter's package tooling.

Package discovery and package test execution remain owned by
flutter_plugin_tools. This adapter only handles repository-specific boundaries:
the app lives outside packages/, shared packages have consumers, and package
documentation has contract tests that the upstream tool intentionally ignores.
"""

from __future__ import annotations

import argparse
import os
import subprocess
import sys
from dataclasses import dataclass
from pathlib import PurePosixPath
from typing import Iterable

KNOWN_PACKAGE_ROOTS = (
    "packages/bilibili/",
    "packages/youtube/",
    "packages/data/",
    "packages/model/",
)
SHARED_PACKAGE_ROOTS = ("packages/data/", "packages/model/")
PACKAGE_DOCUMENT_NAMES = {"AGENTS.md", "README.md", "CONTRIBUTING.md", "CHANGELOG.md"}
ROOT_DOCUMENT_FILES = {
    "AUTHORS", "CONTRIBUTING.md", "LICENSE", "README.md",
    "SUGGESTED_REVIEWERS.md", "AGENTS.md",
    ".github/PULL_REQUEST_TEMPLATE.md", ".github/dependabot.yml",
    ".github/labeler.yml", ".github/post_merge_labeler.yml",
}


@dataclass(frozen=True)
class TestScope:
    package_test_mode: str
    run_app_tests: bool
    reason: str


def _is_root_document(path: str) -> bool:
    if path in ROOT_DOCUMENT_FILES:
        return True
    if path.startswith(("docs/", ".agents/", ".github/ISSUE_TEMPLATE/")):
        return True
    return path.endswith(".md") and "/" not in path


def classify_changes(
    changes: Iterable[tuple[str, str]], *, is_main_push: bool = False
) -> TestScope:
    """Return full, selective, or skip package test mode.

    Each change is a (status, repository-relative path) pair. Git is invoked
    with --no-renames so a package move is represented by a deletion and an
    addition; deleting a package manifest forces the safe full matrix.
    """
    if is_main_push:
        return TestScope("full", True, "push to main always runs the complete matrix")

    entries = list(changes)
    if not entries:
        return TestScope("skip", False, "no changed files")

    paths = [path.replace("\\", "/") for _, path in entries]
    package_paths = [path for path in paths if path.startswith("packages/")]
    app_paths = [path for path in paths if path.startswith("app/")]
    global_paths = [
        path for path in paths
        if not path.startswith(("packages/", "app/")) and not _is_root_document(path)
    ]

    if package_paths:
        unknown_package_paths = [
            path for path in package_paths
            if not any(path.startswith(root) for root in KNOWN_PACKAGE_ROOTS)
        ]
        shared_package_changes = any(
            path.startswith(root) for path in package_paths for root in SHARED_PACKAGE_ROOTS
        )
        package_document_changes = any(
            PurePosixPath(path).name in PACKAGE_DOCUMENT_NAMES for path in package_paths
        )
        deleted_package_manifest = any(
            status == "D" and path.endswith("/pubspec.yaml") for status, path in entries
        )

        if (
            unknown_package_paths or shared_package_changes or package_document_changes
            or deleted_package_manifest or global_paths
        ):
            reasons = []
            if unknown_package_paths:
                reasons.append("new or unrecognized package path")
            if shared_package_changes:
                reasons.append("shared data/model package has downstream consumers")
            if package_document_changes:
                reasons.append("package documentation has contract tests")
            if deleted_package_manifest:
                reasons.append("package manifest was deleted or moved")
            if global_paths:
                reasons.append("repository-level configuration changed")
            return TestScope("full", True, "; ".join(reasons))

        return TestScope(
            "selective", True,
            "package changes are selected by flutter_plugin_tools; app consumes workspace packages",
        )

    if global_paths:
        return TestScope(
            "full", True,
            "repository-level or unclassified files changed; use the safe full matrix",
        )

    if app_paths:
        return TestScope("skip", True, "only the app and documentation changed; run App tests only")

    return TestScope("skip", False, "documentation-only change")


def _read_git_changes(base_ref: str) -> list[tuple[str, str]]:
    merge_base = subprocess.run(
        ["git", "merge-base", base_ref, "HEAD"],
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

    is_main_push = (
        os.environ.get("GITHUB_EVENT_NAME") == "push"
        and os.environ.get("GITHUB_REF") == "refs/heads/main"
    )
    try:
        scope = (
            TestScope("full", True, "push to main always runs the complete matrix")
            if is_main_push else classify_changes(_read_git_changes(args.base_ref))
        )
    except (OSError, subprocess.CalledProcessError, RuntimeError) as error:
        print(f"Unable to determine changed-file scope: {error}", file=sys.stderr)
        scope = TestScope("full", True, "scope detection failed; fail safe to full tests")

    print(f"Package test mode: {scope.package_test_mode}")
    print(f"Run App tests: {str(scope.run_app_tests).lower()}")
    print(f"Reason: {scope.reason}")

    output_path = os.environ.get("GITHUB_OUTPUT")
    output = (
        f"package_test_mode={scope.package_test_mode}\n"
        f"run_app_tests={str(scope.run_app_tests).lower()}\n"
        f"reason={scope.reason}\n"
    )
    if output_path:
        with open(output_path, "a", encoding="utf-8") as output_file:
            output_file.write(output)
    else:
        sys.stdout.write(output)
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
