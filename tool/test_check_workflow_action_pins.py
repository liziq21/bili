#!/usr/bin/env python3
"""Unit tests for tool/check_workflow_action_pins.py.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v
"""

from __future__ import annotations

import io
import sys
import tempfile
import unittest
from contextlib import redirect_stderr, redirect_stdout
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_workflow_action_pins as pins  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parent.parent
PINNED = 'actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1'


def _write(text: str) -> Path:
    handle = tempfile.NamedTemporaryFile('w', suffix='.yml', delete=False, encoding='utf-8')
    handle.write(text)
    handle.close()
    return Path(handle.name)


class ClassifyTest(unittest.TestCase):
    def test_full_sha_is_pinned(self):
        self.assertEqual(pins.classify(PINNED), (True, None))

    def test_short_sha_is_not_pinned(self):
        ok, reason = pins.classify('actions/checkout@3d3c42e')
        self.assertFalse(ok)
        self.assertIn('40-character', reason)

    def test_branch_ref_is_not_pinned(self):
        ok, reason = pins.classify('aryanbrite/openrabbit@main')
        self.assertFalse(ok)
        self.assertIn('40-character', reason)

    def test_tag_ref_is_not_pinned(self):
        self.assertFalse(pins.classify('actions/checkout@v7')[0])

    def test_missing_ref_is_not_pinned(self):
        ok, reason = pins.classify('actions/checkout')
        self.assertFalse(ok)
        self.assertIn('no @ref', reason)

    def test_local_path_is_allowed(self):
        self.assertEqual(pins.classify('./.github/workflows/ci-format.yml'), (True, None))

    def test_docker_digest_is_pinned(self):
        digest = 'docker://alpine@sha256:' + 'a' * 64
        self.assertEqual(pins.classify(digest), (True, None))

    def test_docker_tag_is_not_pinned(self):
        self.assertFalse(pins.classify('docker://alpine:3.20')[0])


class IterUsesTest(unittest.TestCase):
    def test_plain_and_list_forms_are_found(self):
        text = 'a:\n  uses: x@' + 'a' * 40 + '\nb:\n  - uses: y@' + 'b' * 40 + '\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['x@' + 'a' * 40, 'y@' + 'b' * 40])

    def test_inline_comment_is_stripped(self):
        text = '  - uses: ' + PINNED + ' # v7\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, [PINNED])

    def test_quoted_value_is_unwrapped(self):
        text = '  uses: "' + PINNED + '"\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, [PINNED])

    def test_quoted_key_is_found(self):
        text = '      "uses": owner/repo@main\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_space_before_colon_is_found(self):
        text = '      uses : owner/repo@main\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_flow_mapping_step_is_found(self):
        text = '      - { name: review, uses: owner/repo@main }\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_flow_sequence_step_is_found(self):
        text = '    steps: [{uses: owner/repo@main}]\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_literal_block_scalar_body_is_skipped(self):
        # 正文本身在标量外会被行内映射扫描识别为 action，用来证明跳过逻辑真的生效。
        text = (
            '      - run: |\n'
            '          {uses: owner/repo@main}\n'
            '      - uses: ' + PINNED + '\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, [PINNED])

    def test_folded_block_scalar_body_is_skipped(self):
        text = (
            '      - run: >\n'
            '          {uses: owner/repo@main}\n'
            '      - uses: ' + PINNED + '\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, [PINNED])

    def test_uses_after_literal_scalar_in_same_step_is_found(self):
        # 标量正文的缩进以 `run` 键为界，不是以列表项的 `-` 为界：同一列表项
        # 里 `run: |` 之后的 `uses` 是真实 action，不能被当成标量正文跳过。
        text = (
            '      - run: |\n'
            '          echo hi\n'
            '        uses: owner/repo@main\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_uses_after_folded_scalar_in_same_step_is_found(self):
        text = (
            '      - name: >-\n'
            '          hello\n'
            '        uses: owner/repo@main\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_comment_with_block_scalar_marker_does_not_hide_following_uses(self):
        # 注释的缩进不影响 YAML 结构；以 `: |` 结尾的注释不能开启标量。
        text = (
            '    steps:\n'
            '    # note: |\n'
            '      - uses: owner/repo@main\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_flow_mapping_in_comment_is_ignored(self):
        text = (
            '      # - {uses: owner/repo@main}\n'
            '      - run: echo hi\n'
        )
        self.assertEqual(list(pins.iter_uses(text.splitlines())), [])

    def test_flow_mapping_in_double_quoted_scalar_is_ignored(self):
        text = '      - run: echo "{uses: owner/repo@main}"\n'
        self.assertEqual(list(pins.iter_uses(text.splitlines())), [])

    def test_flow_mapping_in_single_quoted_scalar_is_ignored(self):
        text = "      - run: echo '{uses: owner/repo@main}'\n"
        self.assertEqual(list(pins.iter_uses(text.splitlines())), [])

    def test_apostrophe_in_plain_scalar_does_not_hide_uses(self):
        # 撇号属于未加引号的名称本身，不能开启引号状态。
        text = (
            "      - {name: Check runner's environment, uses: actions/checkout@v4}\n"
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['actions/checkout@v4'])

    def test_uses_value_on_next_line_is_unverifiable(self):
        text = (
            '      - {name: x, uses:\n'
            '          owner/repo@main}\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, [''])

    def test_uses_in_nested_flow_input_is_ignored(self):
        text = (
            '      - {name: a, with: {uses: production}, '
            'uses: owner/repo@main}\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_comma_before_braces_in_plain_scalar_is_ignored(self):
        text = '      - run: echo a, {uses: owner/repo@main}\n'
        self.assertEqual(list(pins.iter_uses(text.splitlines())), [])

    def test_braces_in_plain_scalar_are_ignored(self):
        text = '      - run: echo {uses: owner/repo@main}\n'
        self.assertEqual(list(pins.iter_uses(text.splitlines())), [])

    def test_uses_after_comment_at_key_indent_is_found(self):
        # 键缩进的注释会结束块标量；其后的兄弟 uses 是真实字段。
        text = (
            '      - run: |\n'
            '          echo hi\n'
            '        # note\n'
            '        uses: owner/repo@main\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_double_quoted_flow_key_is_found(self):
        text = '      - {"uses": "actions/checkout@v4"}\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['actions/checkout@v4'])

    def test_single_quoted_flow_key_is_found(self):
        text = "      - {'uses': 'actions/checkout@v4'}\n"
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['actions/checkout@v4'])

    def test_apostrophe_after_space_does_not_hide_uses(self):
        # 空格后的撇号仍属于 plain scalar（如 `Build '24`），不是引号起点。
        text = (
            "      - {name: Build '24 release, uses: actions/checkout@v4}\n"
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['actions/checkout@v4'])

    def test_flow_job_mapping_uses_is_found(self):
        text = (
            '  build: {uses: owner/repo/.github/workflows/build.yml@main}\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(
            values, ['owner/repo/.github/workflows/build.yml@main']
        )

    def test_block_form_input_uses_is_ignored(self):
        text = (
            f'      - uses: {PINNED}\n'
            '        with:\n'
            '          uses: production\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, [PINNED])

    def test_quoted_uses_text_in_flow_run_is_ignored(self):
        text = (
            "      - {run: 'echo \"{uses: owner/repo@main}\"'}\n"
        )
        self.assertEqual(list(pins.iter_uses(text.splitlines())), [])

    def test_extra_spaces_after_list_marker_keep_sibling_uses(self):
        text = (
            '      -   with:\n'
            '            fetch-depth: 1\n'
            '          uses: owner/repo@main\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])

    def test_quoted_job_id_flow_mapping_is_found(self):
        text = '  "build": {uses: owner/repo/.github/workflows/build.yml@main}\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo/.github/workflows/build.yml@main'])

    def test_job_id_matching_input_key_is_checked(self):
        text = (
            'jobs:\n'
            '  matrix:\n'
            '    uses: owner/repo/.github/workflows/build.yml@main\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo/.github/workflows/build.yml@main'])

    def test_flow_job_id_matching_input_key_is_checked(self):
        text = (
            'jobs:\n'
            '  matrix: {uses: owner/repo/.github/workflows/build.yml@main}\n'
        )
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo/.github/workflows/build.yml@main'])

    def test_flow_matrix_under_strategy_is_ignored(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    strategy:\n'
            '      matrix: {uses: production}\n'
        )
        self.assertEqual(list(pins.iter_uses(text.splitlines())), [])

    def test_quoted_value_in_flow_mapping_is_found(self):
        text = '      - { name: review, uses: "owner/repo@main" }\n'
        values = [value for _, value in pins.iter_uses(text.splitlines())]
        self.assertEqual(values, ['owner/repo@main'])


class CheckTextTest(unittest.TestCase):
    def test_pinned_workflow_is_clean(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            f'      - uses: {PINNED} # v7\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        self.assertEqual(pins.check_text(text, 'w.yml'), [])

    def test_local_reusable_workflow_is_clean(self):
        text = 'jobs:\n  fmt:\n    uses: ./.github/workflows/ci-format.yml\n'
        self.assertEqual(pins.check_text(text, 'w.yml'), [])

    def test_unpinned_action_reports_line(self):
        text = 'jobs:\n  build:\n    steps:\n      - uses: owner/repo@main\n'
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('w.yml:4:', problems[0])
        self.assertIn('40-character', problems[0])

    def test_pull_request_target_secret_to_unpinned_action_is_reported(self):
        text = (
            'on:\n'
            '  pull_request_target:\n'
            '    types: [opened]\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 2)
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_pull_request_target_with_pinned_action_is_clean(self):
        text = (
            'on:\n'
            '  pull_request_target:\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            f'      - uses: {PINNED}\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        self.assertEqual(pins.check_text(text, 'w.yml'), [])

    def test_unpinned_action_without_secret_is_only_a_pin_problem(self):
        text = (
            'on:\n'
            '  push:\n'
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('40-character', problems[0])

    def test_secret_in_a_later_step_does_not_touch_the_unpinned_one(self):
        text = (
            'on:\n'
            '  pull_request_target:\n'
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '      - name: later\n'
            '        run: echo ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('40-character', problems[0])

    def test_flow_mapping_unpinned_action_is_reported(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - { name: b, uses: owner/repo@main }\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('40-character', problems[0])

    def test_inline_pull_request_target_secret_to_unpinned_action_is_reported(self):
        text = (
            'on: pull_request_target\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_flow_sequence_pull_request_target_is_detected(self):
        text = (
            'on: [push, pull_request_target]\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        env:\n'
            '          TOKEN: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_quoted_on_key_detects_pull_request_target(self):
        text = (
            '"on": pull_request_target\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 2)
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_flow_mapping_on_event_detects_pull_request_target(self):
        text = (
            'on: {pull_request_target: {types: [opened]}}\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 2)
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_quoted_event_key_detects_pull_request_target(self):
        text = (
            'on:\n'
            '  "pull_request_target":\n'
            '    types: [opened]\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 2)
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_unpinned_action_after_literal_scalar_is_reported(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - run: |\n'
            '          echo hi\n'
            '        uses: owner/repo@main\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('w.yml:6:', problems[0])
        self.assertIn('40-character', problems[0])

    def test_unpinned_action_after_folded_condition_is_reported_with_secret(self):
        # 标量条件不能把同一步骤的 action 藏起来，尤其是它还会收到 secret。
        text = (
            'on: pull_request_target\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - if: >\n'
            "          github.event_name == 'pull_request_target'\n"
            '        uses: owner/repo@main\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 2)
        self.assertTrue(all('w.yml:7:' in p for p in problems))
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_apostrophe_in_flow_step_reports_unpinned_action(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            "      - {name: Check runner's environment, uses: actions/checkout@v4}\n"
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('w.yml:4:', problems[0])

    def test_uses_value_on_next_line_is_reported(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      - uses:\n'
            '          owner/repo@main\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('cannot be verified', problems[0])

    def test_nested_flow_input_uses_is_not_reported(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            f'      - uses: {PINNED}\n'
            '        with: {uses: production}\n'
        )
        self.assertEqual(pins.check_text(text, 'w.yml'), [])

    def test_cross_line_on_sequence_detects_pull_request_target(self):
        text = (
            'on: [push,\n'
            '  pull_request_target]\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        with:\n'
            '          token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 2)
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_commented_secret_is_not_reported(self):
        text = (
            'on: pull_request_target\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        # token: ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('40-character', problems[0])

    def test_apostrophe_after_space_reports_unpinned_action(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            "      - {name: Build '24 release, uses: actions/checkout@v4}\n"
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('w.yml:4:', problems[0])

    def test_flow_job_mapping_reports_unpinned_action(self):
        text = (
            'jobs:\n'
            '  build: {uses: owner/repo/.github/workflows/build.yml@main}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('w.yml:2:', problems[0])

    def test_block_scalar_body_secret_is_reported(self):
        # 块标量正文里的 `#` 是内容，不是注释，其中的表达式仍会被求值。
        text = (
            'on: pull_request_target\n'
            'jobs:\n'
            '  review:\n'
            '    steps:\n'
            '      - uses: owner/repo@main\n'
            '        with:\n'
            '          body: |\n'
            '            # ${{ secrets.GITHUB_TOKEN }}\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 2)
        self.assertTrue(any('pull_request_target passes a secret' in p for p in problems))

    def test_quoted_job_id_block_mapping_reports_unpinned_action(self):
        text = (
            'jobs:\n'
            '  "build":\n'
            '    uses: owner/repo/.github/workflows/build.yml@main\n'
        )
        problems = pins.check_text(text, 'w.yml')
        self.assertEqual(len(problems), 1)
        self.assertIn('w.yml:3:', problems[0])

    def test_flow_mapping_inside_a_comment_is_not_reported(self):
        text = (
            'jobs:\n'
            '  build:\n'
            '    steps:\n'
            '      # - {uses: owner/repo@main}\n'
            '      - run: echo hi\n'
        )
        self.assertEqual(pins.check_text(text, 'w.yml'), [])


class MainTest(unittest.TestCase):
    def test_main_fails_on_unpinned_action(self):
        path = _write('jobs:\n  b:\n    steps:\n      - uses: owner/repo@main\n')
        stderr = io.StringIO()
        with redirect_stdout(io.StringIO()), redirect_stderr(stderr):
            code = pins.main([str(path)])
        self.assertEqual(code, 1)
        self.assertIn('40-character', stderr.getvalue())
        path.unlink()

    def test_main_passes_on_pinned_action(self):
        path = _write('jobs:\n  b:\n    steps:\n      - uses: ' + PINNED + '\n')
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            code = pins.main([str(path)])
        self.assertEqual(code, 0)
        path.unlink()

    def test_main_fails_on_missing_file(self):
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            code = pins.main([str(REPO_ROOT / 'tool/does-not-exist.yml')])
        self.assertEqual(code, 1)


class RealWorkflowsTest(unittest.TestCase):
    def test_default_set_covers_the_workflow_directory(self):
        names = {path.name for path in pins.DEFAULT_WORKFLOW_FILES}
        self.assertIn('ci.yml', names)
        self.assertIn('reviewer.yml', names)

    def test_committed_workflows_have_no_unpinned_actions(self):
        with redirect_stdout(io.StringIO()) as stdout, redirect_stderr(io.StringIO()) as stderr:
            code = pins.main([str(path) for path in pins.DEFAULT_WORKFLOW_FILES])
        self.assertEqual(code, 0, stdout.getvalue() + stderr.getvalue())


if __name__ == '__main__':
    unittest.main()
