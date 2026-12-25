#!/usr/bin/env python3
"""Contract tests for the CI workflow layout (Issues #1225).

These are text-level assertions on the YAML so a future edit cannot silently
drop the per-version SARIF category, re-add label triggers, or reintroduce the
`needs: [test]` dependency that would skip the required build check.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v
"""

from __future__ import annotations

import re
import unittest
from pathlib import Path

WORKFLOWS = Path(__file__).resolve().parents[1] / '.github' / 'workflows'
CI = WORKFLOWS / 'ci.yml'
CI_TEST = WORKFLOWS / 'ci-test.yml'
CI_BUILD = WORKFLOWS / 'ci-build.yml'
CI_SKILLS = WORKFLOWS / 'ci-skills.yml'

_JOB_START = re.compile(r'^  (?P<name>[A-Za-z_][\w-]*):\s*$')


def job_block(text: str, name: str) -> str:
    """Return the YAML text of job ``name`` (until the next job at the same level)."""
    lines = text.splitlines()
    start = None
    for index, line in enumerate(lines):
        match = _JOB_START.match(line)
        if match and match.group('name') == name:
            start = index + 1
            break
    if start is None:
        raise AssertionError(f'job {name!r} not found')
    end = len(lines)
    for index in range(start, len(lines)):
        if _JOB_START.match(lines[index]):
            end = index
            break
    return '\n'.join(lines[start:end])


def pull_request_types(text: str) -> set[str]:
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith('types:') and '[' in stripped and stripped.endswith(']'):
            inside = stripped[stripped.index('[') + 1 : stripped.rindex(']')]
            return {item.strip() for item in inside.split(',') if item.strip()}
    return set()


def category(text: str) -> str | None:
    for line in text.splitlines():
        stripped = line.strip()
        if stripped.startswith('category:'):
            return stripped.split(':', 1)[1].strip()
    return None


class SarifCategoryTest(unittest.TestCase):
    def test_dart_analyzer_category_tracks_matrix_version(self) -> None:
        value = category(CI_TEST.read_text(encoding='utf-8'))
        self.assertEqual(
            value, 'dart-analyzer-flutter-${{ matrix.release.flutter }}'
        )

    def test_category_is_stable_across_runs(self) -> None:
        value = category(CI_TEST.read_text(encoding='utf-8')) or ''
        self.assertNotIn('run_id', value)
        self.assertNotIn('run_number', value)

    def test_skills_category_is_unchanged(self) -> None:
        self.assertEqual(category(CI_SKILLS.read_text(encoding='utf-8')), 'skills_lint')


class TriggerTest(unittest.TestCase):
    def test_pr_triggers_keep_opened_synchronize_reopened(self) -> None:
        types = pull_request_types(CI.read_text(encoding='utf-8'))
        self.assertTrue({'opened', 'synchronize', 'reopened'} <= types, types)

    def test_pr_triggers_drop_label_events(self) -> None:
        types = pull_request_types(CI.read_text(encoding='utf-8'))
        self.assertFalse({'labeled', 'unlabeled'} & types, types)

    def test_pr_trigger_has_no_path_filters(self) -> None:
        text = CI.read_text(encoding='utf-8')
        pr_block = text[text.index('pull_request:') : text.index('concurrency:')]
        self.assertNotIn('paths:', pr_block)
        self.assertNotIn('paths-ignore:', pr_block)


class BuildDependencyTest(unittest.TestCase):
    def test_build_job_does_not_need_test(self) -> None:
        block = job_block(CI.read_text(encoding='utf-8'), 'build')
        self.assertIn('needs: change_scope', block)
        self.assertNotIn('needs: test', block)
        self.assertIn('ci-build.yml', block)

    def test_build_header_comment_matches_reality(self) -> None:
        text = CI_BUILD.read_text(encoding='utf-8')
        self.assertNotIn('用 needs: [test] 恢复该依赖', text)


class RequiredChecksContractTest(unittest.TestCase):
    def test_required_checks_covers_every_ci_child_job(self) -> None:
        text = CI.read_text(encoding='utf-8')
        jobs_text = text.split('jobs:', 1)[1]
        job_names = {
            match.group('name')
            for line in jobs_text.splitlines()
            if (match := _JOB_START.match(line))
        }
        self.assertIn('required_checks', job_names)
        child_jobs = job_names - {'required_checks', 'change_scope'}
        self.assertIn('change_scope', job_names)
        block = job_block(text, 'required_checks')
        needs_section = block.split('    needs:', 1)[1].split('    runs-on:', 1)[0]
        needs = set(re.findall(r"      - ([\w-]+)", needs_section))
        self.assertEqual(needs, child_jobs)

        # Every dependency must be bound and checked, not merely listed in needs.
        for name in child_jobs:
            env_name = f'{name.upper()}_RESULT'
            self.assertIn(env_name, block)
            self.assertIn(f'\"{name}:${env_name}\"', block)

    def test_required_checks_runs_after_non_success_dependencies(self) -> None:
        block = job_block(CI.read_text(encoding='utf-8'), 'required_checks')
        self.assertIn('if: always()', block)
        self.assertIn('!= "success"', block)

    def test_documented_required_check_name_matches_reported_job_name(self) -> None:
        ci_text = CI.read_text(encoding='utf-8')
        block = job_block(ci_text, 'required_checks')
        self.assertIn('name: Required Checks', block)
        docs = (WORKFLOWS.parent.parent / 'docs' / 'ci-workflow-map.md').read_text(encoding='utf-8')
        self.assertIn('稳定的 `Required Checks`', docs)
        self.assertNotIn('`CI / Required Checks`', docs)

    def test_ci_entrypoint_preserves_trigger_and_concurrency_constraints(self) -> None:
        text = CI.read_text(encoding='utf-8')
        self.assertIn('pull_request:', text)
        pr_block = text[text.index('pull_request:'):text.index('concurrency:')]
        pr_block = re.sub(r'(?m)#.*$', '', pr_block)
        self.assertNotIn('branches:', pr_block)
        self.assertIn('子 workflow', text)
        self.assertIn('互相取消', text)

    def test_scope_skips_are_explicitly_reported(self) -> None:
        test_workflow = CI_TEST.read_text(encoding='utf-8')
        build_workflow = CI_BUILD.read_text(encoding='utf-8')
        self.assertIn('Not run — static checks excluded by change scope', test_workflow)
        self.assertIn('Flutter static checks were intentionally not executed.', test_workflow)
        self.assertNotIn('Flutter setup/analyze or App tests were intentionally not executed.', test_workflow)
        self.assertIn('Not run — App tests excluded by change scope', test_workflow)
        self.assertIn('Not run — Android builds excluded by change scope', build_workflow)
        self.assertIn('Not run — Web build excluded by change scope', build_workflow)
        android_block = job_block(build_workflow, 'build_androidApp')
        web_block = job_block(build_workflow, 'build_webApp')
        for block in (android_block, web_block):
            self.assertIn("if: always() && inputs.run_builds != 'true'", block)
            self.assertIn('SCOPE_REASON: ${{ inputs.scope_reason }}', block)
            self.assertIn('>> "$GITHUB_STEP_SUMMARY"', block)

        test_inputs = test_workflow.split('jobs:', 1)[0]
        build_inputs = build_workflow.split('jobs:', 1)[0]
        for inputs_text, names in (
            (test_inputs, ('run_app_tests', 'run_static_checks')),
            (build_inputs, ('run_builds',)),
        ):
            lines = inputs_text.splitlines()
            for name in names:
                index = next(i for i, line in enumerate(lines) if line.strip() == f'{name}:')
                input_block = lines[index + 1:index + 6]
                self.assertTrue(any(line.strip() == "default: 'true'" for line in input_block))

    def test_change_scope_is_computed_once_and_shared(self) -> None:
        ci_text = CI.read_text(encoding='utf-8')
        test_text = CI_TEST.read_text(encoding='utf-8')
        build_text = CI_BUILD.read_text(encoding='utf-8')
        self.assertEqual(ci_text.count('tool/ci_test_scope.py'), 1)
        self.assertNotIn('test_scope:', test_text)
        self.assertNotIn('build_scope:', build_text)
        self.assertIn('needs: change_scope', job_block(ci_text, 'test'))
        self.assertIn('needs: change_scope', job_block(ci_text, 'build'))
        self.assertIn('if: always()', job_block(ci_text, 'test'))
        self.assertIn('if: always()', job_block(ci_text, 'build'))

    def test_scope_failure_falls_back_to_full_checks(self) -> None:
        ci_text = CI.read_text(encoding='utf-8')
        test_block = job_block(ci_text, 'test')
        build_block = job_block(ci_text, 'build')
        self.assertIn("needs.change_scope.outputs.package_test_mode || 'full'", test_block)
        for name in ('run_app_tests', 'run_static_checks'):
            self.assertIn(f"needs.change_scope.outputs.{name} || 'true'", test_block)
        self.assertIn("needs.change_scope.outputs.run_builds || 'true'", build_block)

    def test_invalid_scope_outputs_are_normalized_to_full_ci(self) -> None:
        scope_block = job_block(CI.read_text(encoding='utf-8'), 'change_scope')
        self.assertIn('steps.validated.outputs.package_test_mode', scope_block)
        self.assertIn('name: Validate change-scope outputs', scope_block)
        self.assertIn('full|selective|skip', scope_block)
        self.assertIn('true|false', scope_block)
        self.assertIn('package_test_mode=full', scope_block)
        self.assertIn('run_app_tests=true', scope_block)
        self.assertIn('run_static_checks=true', scope_block)
        self.assertIn('run_builds=true', scope_block)

    def test_reusable_package_mode_defaults_invalid_values_to_full(self) -> None:
        package_test_block = job_block(CI_TEST.read_text(encoding='utf-8'), 'package_test')
        self.assertIn('name: Validate Package Test Mode', package_test_block)
        self.assertIn('full|selective|skip', package_test_block)
        self.assertIn('mode=full', package_test_block)
        self.assertIn('steps.package_scope.outputs.mode', package_test_block)

    def test_package_skip_reason_is_passed_through_environment(self) -> None:
        test_workflow = CI_TEST.read_text(encoding='utf-8')
        block = test_workflow.split('      - name: Explain package test selection', 1)[1]
        run_script = block.split('        run: |', 1)[1]
        self.assertIn('SCOPE_REASON: ${{ inputs.scope_reason }}', block)
        self.assertIn('echo "Reason: $SCOPE_REASON"', run_script)
        self.assertIn('echo "**Scope reason:** $SCOPE_REASON"', run_script)
        self.assertNotIn('${{ inputs.scope_reason }}', run_script)


if __name__ == '__main__':
    unittest.main()
