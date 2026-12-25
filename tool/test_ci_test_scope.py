#!/usr/bin/env python3
"""Tests for the repository-specific CI test-scope adapter."""

import unittest

from ci_test_scope import classify_changes


class ClassifyChangesTest(unittest.TestCase):
    def test_main_push_runs_full_matrix(self):
        scope = classify_changes([], is_main_push=True)
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)

    def test_single_source_package_uses_official_selective_selection(self):
        scope = classify_changes([("M", "packages/bilibili/lib/src/client.dart")])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertTrue(scope.run_app_tests)

    def test_nested_api_package_uses_its_known_plugin_group(self):
        scope = classify_changes([("M", "packages/youtube/ypi/lib/client.dart")])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertTrue(scope.run_app_tests)

    def test_shared_data_package_runs_full_matrix_for_consumers(self):
        scope = classify_changes([("M", "packages/data/lib/src/model.dart")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)

    def test_shared_model_package_runs_full_matrix_for_consumers(self):
        scope = classify_changes([("M", "packages/model/lib/model.dart")])
        self.assertEqual(scope.package_test_mode, "full")

    def test_app_only_change_runs_app_without_package_matrix(self):
        scope = classify_changes([("M", "app/lib/main.dart")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertTrue(scope.run_app_tests)

    def test_root_documentation_only_skips_both_test_suites(self):
        scope = classify_changes([("M", "docs/testing-guidelines.md"), ("M", "README.md")])
        self.assertEqual(scope.package_test_mode, "skip")
        self.assertFalse(scope.run_app_tests)

    def test_package_documentation_runs_full_matrix_for_doc_guardrails(self):
        scope = classify_changes([("M", "packages/bilibili/bpi/AGENTS.md")])
        self.assertEqual(scope.package_test_mode, "full")

    def test_workflow_change_runs_full_matrix(self):
        scope = classify_changes([("M", ".github/workflows/ci-test.yml")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)

    def test_root_workspace_change_runs_full_matrix(self):
        scope = classify_changes([("M", "pubspec.yaml")])
        self.assertEqual(scope.package_test_mode, "full")

    def test_tooling_change_runs_full_matrix(self):
        scope = classify_changes([("M", "tool/test_matrix.py")])
        self.assertEqual(scope.package_test_mode, "full")

    def test_new_unknown_package_runs_full_matrix(self):
        scope = classify_changes([("A", "packages/new_source/pubspec.yaml")])
        self.assertEqual(scope.package_test_mode, "full")

    def test_deleted_package_manifest_runs_full_matrix(self):
        scope = classify_changes([("D", "packages/bilibili/bpi/pubspec.yaml")])
        self.assertEqual(scope.package_test_mode, "full")

    def test_mixed_app_and_package_change_runs_both(self):
        scope = classify_changes([
            ("M", "app/lib/main.dart"),
            ("M", "packages/youtube/lib/source.dart"),
        ])
        self.assertEqual(scope.package_test_mode, "selective")
        self.assertTrue(scope.run_app_tests)

    def test_unknown_root_file_fails_safe(self):
        scope = classify_changes([("M", ".unknown-config")])
        self.assertEqual(scope.package_test_mode, "full")
        self.assertTrue(scope.run_app_tests)


if __name__ == "__main__":
    unittest.main()
