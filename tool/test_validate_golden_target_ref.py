#!/usr/bin/env python3
"""Unit tests for tool/validate_golden_target_ref.py.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v
"""

from __future__ import annotations

import os
import shutil
import subprocess  # nosec B404
import sys
import tempfile
import types
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import validate_golden_target_ref as ref  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[1]
WORKFLOW = REPO_ROOT / '.github' / 'workflows' / 'rerecord-goldens.yml'


# Test helpers run git with a literal argv list; no shell is involved.
def _git(*args: str, cwd: Path) -> None:
    subprocess.run(  # nosemgrep  # nosec B603 B607
        ['git', '-c', 'user.email=a@b.c', '-c', 'user.name=t', *args],
        cwd=cwd,
        check=True,
        capture_output=True,
        text=True,
    )


def _make_remote_with_branch(branch: str) -> tuple[Path, Path]:
    """Create a bare remote containing ``branch`` and a work clone."""
    root = Path(tempfile.mkdtemp())
    work = root / 'work'
    remote = root / 'remote.git'
    subprocess.run(  # nosemgrep  # nosec B603 B607
        ['git', 'init', '-q', '-b', branch, str(work)], check=True, capture_output=True
    )
    _git('commit', '-q', '--allow-empty', '-m', 'x', cwd=work)
    subprocess.run(  # nosemgrep  # nosec B603 B607
        ['git', 'init', '-q', '--bare', str(remote)], check=True, capture_output=True
    )
    _git('remote', 'add', 'origin', str(remote), cwd=work)
    _git('push', '-q', 'origin', branch, cwd=work)
    return work, remote


class ValidateRefSyntaxTest(unittest.TestCase):
    def assert_invalid(self, name: str) -> None:
        with self.assertRaises(ref.ValidationError, msg=name):
            ref.validate_ref_syntax(name)

    def test_accepts_common_branch_names(self) -> None:
        for name in ('main', 'feature/example', 'release/1.2.3', 'fix-123', 'a_b'):
            with self.subTest(name=name):
                ref.validate_ref_syntax(name)

    def test_rejects_empty(self) -> None:
        self.assert_invalid('')

    def test_rejects_whitespace(self) -> None:
        self.assert_invalid('feature example')

    def test_rejects_control_and_newline_characters(self) -> None:
        self.assert_invalid('main\nslug=evil')
        self.assert_invalid('main\rinjected')
        self.assert_invalid('main\tvalue')

    def test_rejects_git_invalid_sequences(self) -> None:
        for name in ('-x', 'a..b', 'a.lock', 'a~b', 'a^b', 'a:b', 'a?b', 'a*b', 'foo/'):
            with self.subTest(name=name):
                self.assert_invalid(name)

    def test_rejects_fully_qualified_ref(self) -> None:
        self.assert_invalid('refs/heads/main')
        self.assert_invalid('refs/tags/v1')

    def test_rejects_overlong_input(self) -> None:
        self.assert_invalid('a' * (ref.MAX_REF_LENGTH + 1))

    def test_accepts_max_length_input(self) -> None:
        ref.validate_ref_syntax('a' * ref.MAX_REF_LENGTH)


class BranchSlugTest(unittest.TestCase):
    def test_replaces_slashes(self) -> None:
        self.assertEqual(ref.branch_slug('feature/example'), 'feature-example')

    def test_keeps_simple_name(self) -> None:
        self.assertEqual(ref.branch_slug('main'), 'main')

    def test_keeps_dots_and_dashes(self) -> None:
        self.assertEqual(ref.branch_slug('release/1.2.3-rc1'), 'release-1.2.3-rc1')


class RemoteBranchExistsTest(unittest.TestCase):
    def test_detects_existing_and_missing_branch(self) -> None:
        work, remote = _make_remote_with_branch('feature/example')
        try:
            self.assertTrue(ref.remote_branch_exists(str(remote), 'feature/example'))
            self.assertFalse(ref.remote_branch_exists(str(remote), 'feature/missing'))
        finally:
            shutil.rmtree(work.parent, ignore_errors=True)

    def test_bad_remote_raises_instead_of_reporting_missing(self) -> None:
        with self.assertRaises(RuntimeError):
            ref.remote_branch_exists(
                str(Path(tempfile.mkdtemp()) / 'does-not-exist.git'), 'main'
            )

    def test_refspec_is_positional_after_double_dash(self) -> None:
        seen: list[list[str]] = []

        def runner(argv, **kwargs):  # type: ignore[no-untyped-def]
            seen.append(list(argv))
            return types.SimpleNamespace(returncode=2, stdout='', stderr='')

        ref.remote_branch_exists(
            'https://example.test/r.git', '--upload-pack=x', runner=runner
        )
        argv = seen[0]
        self.assertIn('--', argv)
        self.assertLess(argv.index('--'), argv.index('https://example.test/r.git'))
        self.assertEqual(argv[-1], 'refs/heads/--upload-pack=x')


class WriteOutputTest(unittest.TestCase):
    def setUp(self) -> None:
        self.dir = Path(tempfile.mkdtemp())
        self.output = self.dir / 'out'

    def tearDown(self) -> None:
        shutil.rmtree(self.dir, ignore_errors=True)

    def test_appends_single_line(self) -> None:
        ref.write_output(self.output, 'slug', 'feature-example')
        ref.write_output(self.output, 'slug', 'second')
        self.assertEqual(
            self.output.read_text(encoding='utf-8'),
            'slug=feature-example\nslug=second\n',
        )

    def test_rejects_value_with_newline(self) -> None:
        with self.assertRaises(ValueError):
            ref.write_output(self.output, 'slug', 'a\ninjected=1')

    def test_rejects_invalid_key(self) -> None:
        with self.assertRaises(ValueError):
            ref.write_output(self.output, 'bad key', 'x')


class MainTest(unittest.TestCase):
    def setUp(self) -> None:
        self.work, self.remote = _make_remote_with_branch('main')
        self.dir = self.work.parent
        self.output = self.dir / 'github_output'

    def tearDown(self) -> None:
        shutil.rmtree(self.dir, ignore_errors=True)

    def _run(self, target_ref: str) -> int:
        old = {key: os.environ.get(key) for key in ('TARGET_REF', 'GITHUB_OUTPUT')}
        os.environ['TARGET_REF'] = target_ref
        os.environ['GITHUB_OUTPUT'] = str(self.output)
        try:
            return ref.main(['--remote-url', str(self.remote)])
        finally:
            for key, value in old.items():
                if value is None:
                    os.environ.pop(key, None)
                else:
                    os.environ[key] = value

    def test_valid_branch_writes_slug(self) -> None:
        self.assertEqual(self._run('main'), 0)
        self.assertEqual(self.output.read_text(encoding='utf-8'), 'slug=main\n')

    def test_missing_branch_fails_without_output(self) -> None:
        self.assertEqual(self._run('does-not-exist'), 1)
        self.assertFalse(self.output.exists())

    def test_invalid_input_fails_without_output(self) -> None:
        self.assertEqual(self._run('bad ref'), 1)
        self.assertFalse(self.output.exists())

    def test_tag_like_input_fails(self) -> None:
        self.assertEqual(self._run('refs/tags/v1'), 1)
        self.assertFalse(self.output.exists())


class WorkflowWiringTest(unittest.TestCase):
    def test_workflow_runs_validator_before_checkout(self) -> None:
        text = WORKFLOW.read_text(encoding='utf-8')
        validate_index = text.index('validate_golden_target_ref.py')
        checkout_index = text.index('actions/checkout@')
        self.assertLess(
            validate_index,
            checkout_index,
            'target_ref must be validated before checkout',
        )

    def test_workflow_does_not_derive_slug_from_raw_input(self) -> None:
        text = WORKFLOW.read_text(encoding='utf-8')
        self.assertNotIn('${TARGET_REF//', text)


if __name__ == '__main__':
    unittest.main()
