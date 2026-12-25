#!/usr/bin/env python3
"""Tests for the repository-specific CI test-scope adapter."""

import unittest
from types import SimpleNamespace
from unittest.mock import patch

from ci_test_scope import (
    _discover_package_roots,
    _discover_package_roots_for_diff,
    _read_git_changes,
    classify_changes as _classify_changes,
)


KNOWN_PACKAGE_ROOTS = (
    "packages/bilibili/", "packages/bilibili/bpi/", "packages/data/",
    "packages/model/", "packages/youtube/", "packages/youtube/ypi/",
)


def classify_changes(changes, **kwargs):
    """Test helper with explicit fixture discovery, never an implicit default."""
    kwargs.setdefault("package_roots", KNOWN_PACKAGE_ROOTS)
    return _classify_changes(changes, **kwargs)


class ClassifyChangesTest(unittest.TestCase):

    @patch("ci_test_scope.subprocess.run")
    def test_package_roots_are_discovered_from_tracked_manifests(self, run):
        run.return_value = SimpleNamespace(
            stdout=(
                "packages/bilibili/pubspec.yaml\0"
                "packages/bilibili/bpi/pubspec.yaml\0"
                "packages/new_nested/api/pubspec.yaml\0"
            )
        )
        self.assertEqual(
            _discover_package_roots("HEAD"),
            (
                "packages/bilibili/",
                "packages/bilibili/bpi/",
                "packages/new_nested/api/",
            ),
        )

    def test_unrecognized_packages_path_fails_safe_without_static_allowlist(self):
        roots = (
            "packages/bilibili/",
            "packages/bilibili/bpi/",
            "packages/data/",
            "packages/model/",
        )
        scope = classify_changes(
            [("A", "packages/not_a_package/README.txt")],
            package_roots=roots,
        )
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)

    def test_new_package_manifest_is_discovered_but_still_runs_full_matrix(self):
        roots = ("packages/bilibili/", "packages/new_source/")
        scope = classify_changes(
            [("A", "packages/new_source/pubspec.yaml")],
            package_roots=roots,
        )
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)



    @patch("ci_test_scope.subprocess.run")
    def test_base_and_head_package_roots_are_combined_for_changed_paths(self, run):
        run.side_effect = [
            SimpleNamespace(stdout="packages/existing/pubspec.yaml\0"),
            SimpleNamespace(stdout="packages/new_nested/api/pubspec.yaml\0"),
        ]
        roots = _discover_package_roots_for_diff("release@vendor")
        self.assertEqual(
            roots,
            ("packages/existing/", "packages/new_nested/api/"),
        )
        self.assertEqual(
            run.call_args_list[0].args[0],
            [
                "git", "ls-tree", "-r", "-z", "--name-only", "--full-tree",
                "--end-of-options", "release@vendor", "--", "packages",
            ],
        )
        self.assertEqual(
            run.call_args_list[1].args[0],
            [
                "git", "ls-tree", "-r", "-z", "--name-only", "--full-tree",
                "--end-of-options", "HEAD", "--", "packages",
            ],
        )
        scope = classify_changes(
            [("M", "packages/new_nested/api/lib/client.dart")],
            package_roots=roots,
        )
        self.assertEqual(scope.package_test_mode, "selective")

    def test_repo_tool_config_does_not_expand_package_test_selection(self):
        package_test = [("M", "packages/bilibili/test/client_test.dart")]
        baseline = classify_changes(package_test)
        scope = classify_changes([
            ("M", ".repo_tool_config.yaml"),
            *package_test,
        ])
        self.assertEqual(scope.package_test_mode, baseline.package_test_mode)
        self.assertEqual(scope.run_static_checks, baseline.run_static_checks)
        self.assertEqual(scope.run_app_tests, baseline.run_app_tests)
        self.assertEqual(scope.run_builds, baseline.run_builds)

    def test_repo_tool_config_does_not_force_static_checks_in_mixed_changes(self):
        scope = classify_changes([
            ("M", ".repo_tool_config.yaml"),
            ("M", "tool/ci_test_scope.py"),
        ])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertFalse(scope.run_static_checks)
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_builds)

    def test_repo_tool_config_skips_ci_gates_because_dart_test_does_not_read_it(self):
        scope = classify_changes([("M", ".repo_tool_config.yaml")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    @patch("ci_test_scope.subprocess.run")
    def test_git_diff_nul_records_are_parsed_without_losing_deleted_paths(self, run):
        run.side_effect = [
            SimpleNamespace(stdout="base-sha\n"),
            SimpleNamespace(
                stdout="M\0packages/bilibili/lib/client.dart\0"
                "D\0packages/bilibili/bpi/pubspec.yaml\0"
            ),
        ]
        self.assertEqual(
            _read_git_changes("main"),
            [
                ("M", "packages/bilibili/lib/client.dart"),
                ("D", "packages/bilibili/bpi/pubspec.yaml"),
            ],
        )
        self.assertEqual(
            run.call_args_list[0].args[0],
            ["git", "merge-base", "--end-of-options", "main", "HEAD"],
        )

    def test_option_shaped_base_revision_is_rejected(self):
        with self.assertRaises(ValueError):
            _read_git_changes("--fork-point")

    @patch("ci_test_scope.subprocess.run")
    def test_pr_base_sha_is_accepted_as_git_revision(self, run):
        base_sha = "a" * 40
        run.side_effect = [
            SimpleNamespace(stdout="merge-base-sha\n"),
            SimpleNamespace(stdout=""),
        ]
        _read_git_changes(base_sha)
        self.assertEqual(
            run.call_args_list[0].args[0],
            ["git", "merge-base", "--end-of-options", base_sha, "HEAD"],
        )

    def test_package_path_without_discovery_data_fails_safe(self):
        scope = _classify_changes(
            [("M", "packages/bilibili/lib/client.dart")],
            package_roots=None,
        )
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)

    def test_main_push_runs_all_checks(self):
        scope = classify_changes([], is_main_push=True)
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertTrue(scope.run_builds)

    def test_single_runtime_package_change_is_selective_and_builds(self):
        scope = classify_changes([("M", "packages/bilibili/lib/src/client.dart")])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertTrue(scope.run_builds)

    def test_nested_api_runtime_change_uses_plugin_group(self):
        scope = classify_changes([("M", "packages/youtube/ypi/lib/client.dart")])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)

    def test_package_test_only_change_skips_app_and_runtime_build(self):
        scope = classify_changes([("M", "packages/bilibili/bpi/test/client_test.dart")])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertFalse(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_shared_data_runtime_change_runs_full_matrix_and_consumers(self):
        scope = classify_changes([("M", "packages/data/lib/src/model.dart")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)

    def test_shared_model_runtime_change_runs_full_matrix_and_consumers(self):
        scope = classify_changes([("M", "packages/model/lib/model.dart")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)

    def test_shared_package_test_only_change_is_selective(self):
        scope = classify_changes([("M", "packages/data/test/codec_test.dart")])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_builds)

    def test_app_runtime_change_runs_tests_and_builds(self):
        scope = classify_changes([("M", "app/lib/main.dart")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertTrue(scope.run_builds)

    def test_app_test_inventory_document_does_not_run_app_tests(self):
        scope = classify_changes([("M", "app/test/TEST_MATRIX.md")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_app_test_change_runs_tests_without_runtime_build(self):
        scope = classify_changes([("M", "app/test/widget_test.dart")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_root_documentation_only_skips_all_flutter_work(self):
        scope = classify_changes([("M", "docs/testing-guidelines.md"), ("M", "README.md")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_package_documentation_runs_full_guardrails_without_build(self):
        scope = classify_changes([("M", "packages/bilibili/bpi/AGENTS.md")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_builds)
        self.assertFalse(scope.run_static_checks)

    def test_repository_package_guidance_runs_full_guardrails(self):
        scope = classify_changes([("M", "packages/AGENTS.md")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_builds)

    def test_workflow_change_runs_package_tests_but_not_runtime_builds(self):
        scope = classify_changes([("M", ".github/workflows/ci-test.yml")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_python_tooling_change_runs_package_tests_without_flutter_analysis(self):
        scope = classify_changes([("M", "tool/ci_test_scope.py")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_dart_tooling_change_runs_static_checks_without_runtime_build(self):
        scope = classify_changes([("M", "tool/bloc_lint.dart")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_static_checks)
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_builds)

    def test_analysis_options_runs_analysis_without_app_build(self):
        scope = classify_changes([("M", "analysis_options.yaml")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_static_checks)
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_builds)

    def test_app_analyzer_config_runs_static_checks_only(self):
        scope = classify_changes([("M", "app/analysis_options.yaml")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertFalse(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_package_analyzer_config_skips_consumers_and_runtime_build(self):
        scope = classify_changes([("M", "packages/bilibili/analysis_options.yaml")])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertFalse(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_root_workspace_change_runs_full_matrix_and_build(self):
        scope = classify_changes([("M", "pubspec.yaml")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)

    def test_new_unknown_package_runs_full_matrix_and_build(self):
        scope = classify_changes([("A", "packages/new_source/pubspec.yaml")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_builds)

    def test_deleted_package_manifest_runs_full_matrix_and_build(self):
        scope = classify_changes([("D", "packages/bilibili/bpi/pubspec.yaml")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_builds)

    def test_added_nested_package_manifest_runs_full_matrix(self):
        scope = classify_changes([("A", "packages/bilibili/new_api/pubspec.yaml")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)

    def test_top_level_github_markdown_is_documentation(self):
        scope = classify_changes([("M", ".github/SECURITY.md")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_github_config_is_global_but_not_runtime(self):
        scope = classify_changes([("M", ".github/dependabot.yml")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertFalse(scope.run_app_tests)
        self.assertFalse(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_mixed_app_runtime_and_package_change_runs_both(self):
        scope = classify_changes([
            ("M", "app/lib/main.dart"),
            ("M", "packages/youtube/lib/source.dart"),
        ])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_builds)

    def test_mixed_app_test_and_package_test_skips_runtime_build(self):
        scope = classify_changes([
            ("M", "app/test/widget_test.dart"),
            ("M", "packages/youtube/test/source_test.dart"),
        ])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertTrue(scope.run_app_tests)
        self.assertFalse(scope.run_builds)

    def test_mixed_app_runtime_and_workflow_change_keeps_app_gates(self):
        scope = classify_changes([
            ("M", "app/lib/main.dart"),
            ("M", ".github/workflows/ci-test.yml"),
        ])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertTrue(scope.run_builds)

    def test_mixed_app_test_and_workflow_change_keeps_app_tests(self):
        scope = classify_changes([
            ("M", "app/test/widget_test.dart"),
            ("M", ".github/workflows/ci-test.yml"),
        ])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertFalse(scope.run_builds)

    def test_unknown_root_file_fails_safe(self):
        scope = classify_changes([("M", ".unknown-config")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)
        self.assertTrue(scope.run_static_checks)
        self.assertTrue(scope.run_builds)


if __name__ == "__main__":
    unittest.main()
