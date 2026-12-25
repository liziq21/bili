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
        self.assertNotIn('needs:', block)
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
        child_jobs = job_names - {'required_checks'}
        block = job_block(text, 'required_checks')
        needs_match = re.search(r'^    needs:\\s*\\n((?:      - [\\w-]+\\s*\\n)+)', block, re.MULTILINE)
        self.assertIsNotNone(needs_match, 'required_checks must enumerate its needs')
        needs = set(re.findall(r'^      - ([\\w-]+)\\s*
    unittest.main()
, needs_match.group(1), re.MULTILINE))
        self.assertEqual(needs, child_jobs)

    def test_required_checks_runs_after_non_success_dependencies(self) -> None:
        block = job_block(CI.read_text(encoding='utf-8'), 'required_checks')
        self.assertRegex(block, r'^    if: always\\(\\)
    unittest.main()
)
        self.assertIn('!= "success"', block)

    def test_documented_required_check_name_matches_reported_job_name(self) -> None:
        ci_text = CI.read_text(encoding='utf-8')
        block = job_block(ci_text, 'required_checks')
        self.assertRegex(block, r'name:\\s*Required Checks')
        docs = (WORKFLOWS.parent.parent / 'docs' / 'ci-workflow-map.md').read_text(encoding='utf-8')
        self.assertIn('稳定的 `Required Checks`', docs)
        self.assertNotIn('`CI / Required Checks`', docs)

    def test_ci_entrypoint_preserves_trigger_and_concurrency_constraints(self) -> None:
        text = CI.read_text(encoding='utf-8')
        self.assertIn('pull_request:', text)
        self.assertNotIn('branches:', text[text.index('pull_request:'):text.index('concurrency:')])
        self.assertIn('子 workflow', text)
        self.assertIn('互相取消', text)


if __name__ == '__main__':
    unittest.main()
