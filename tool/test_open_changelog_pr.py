#!/usr/bin/env python3
"""Unit tests for tool/open_changelog_pr.sh.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v
"""

from __future__ import annotations

import os
import shutil
import subprocess  # nosec B404
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[1]
SCRIPT = REPO_ROOT / 'tool' / 'open_changelog_pr.sh'
WORKFLOW = REPO_ROOT / '.github' / 'workflows' / 'ci-changelog.yml'
# Fake token: the test asserts it never appears in stdout/stderr.
SECRET = 'ghs_test_secret_token_value'  # nosec B105

FAKE_GH = r"""#!/usr/bin/env bash
set -u
printf '%s\n' "$*" >> "${GH_LOG:?}"
case "$1 $2" in
  "pr list")
    if [ "${GH_LIST_FAIL:-0}" = "1" ]; then
      echo "gh: API error" >&2
      exit 1
    fi
    count_file="${GH_STATE:?}/list_count"
    count=$(cat "$count_file" 2>/dev/null || echo 0)
    count=$((count + 1))
    printf '%s\n' "$count" > "$count_file"
    if [ "$count" -eq 1 ]; then
      printf '%s\n' "${GH_LIST_FIRST:-0}"
    else
      printf '%s\n' "${GH_LIST_NEXT:-0}"
    fi
    exit 0
    ;;
  "pr create")
    case "${GH_CREATE:-ok}" in
      ok) printf 'https://example.test/pull/1\n'; exit 0 ;;
      fail) echo "gh: create failed" >&2; exit 1 ;;
    esac
    ;;
esac
exit 0
"""


class OpenChangelogPrTest(unittest.TestCase):
    def setUp(self) -> None:
        self.dir = Path(tempfile.mkdtemp())
        self.bin = self.dir / 'bin'
        self.bin.mkdir()
        self.state = self.dir / 'state'
        self.state.mkdir()
        self.log = self.dir / 'gh.log'
        fake = self.bin / 'gh'
        fake.write_text(FAKE_GH, encoding='utf-8')
        fake.chmod(0o755)

    def tearDown(self) -> None:
        shutil.rmtree(self.dir, ignore_errors=True)

    def run_script(self, **env_extra: str) -> subprocess.CompletedProcess[str]:
        # Each invocation starts from a clean call history so subtests do not
        # share the fake's per-command counters.
        (self.state / 'list_count').unlink(missing_ok=True)
        self.log.write_text('', encoding='utf-8')
        env = os.environ.copy()
        env.update(
            {
                'PATH': f'{self.bin}{os.pathsep}{env.get("PATH", "")}',
                'GH_LOG': str(self.log),
                'GH_STATE': str(self.state),
                'GH_TOKEN': SECRET,
                'REPO': 'o/r',
            }
        )
        env.update(env_extra)
        return subprocess.run(  # nosemgrep  # nosec B603 B607
            ['bash', str(SCRIPT)], capture_output=True, text=True, env=env
        )

    def calls(self) -> str:
        return self.log.read_text(encoding='utf-8') if self.log.exists() else ''

    def test_existing_pr_is_success_and_skips_create(self) -> None:
        result = self.run_script(GH_LIST_FIRST='1')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('already open', result.stdout)
        self.assertNotIn('pr create', self.calls())

    def test_creates_pr_when_absent(self) -> None:
        result = self.run_script(GH_LIST_FIRST='0', GH_CREATE='ok')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('https://example.test/pull/1', result.stdout)
        self.assertEqual(self.calls().count('pr create'), 1)

    def test_create_passes_explicit_repo(self) -> None:
        self.run_script(GH_LIST_FIRST='0', GH_CREATE='ok')
        create_line = next(
            line for line in self.calls().splitlines() if line.startswith('pr create')
        )
        self.assertIn('--repo o/r', create_line)

    def test_query_failure_fails_without_creating(self) -> None:
        result = self.run_script(GH_LIST_FAIL='1')
        self.assertNotEqual(result.returncode, 0)
        self.assertNotIn('pr create', self.calls())

    def test_create_failure_without_race_fails(self) -> None:
        result = self.run_script(GH_LIST_FIRST='0', GH_CREATE='fail', GH_LIST_NEXT='0')
        self.assertEqual(result.returncode, 1)
        self.assertIn('failed to create changelog PR', result.stderr)

    def test_create_race_is_treated_as_success(self) -> None:
        result = self.run_script(GH_LIST_FIRST='0', GH_CREATE='fail', GH_LIST_NEXT='1')
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn('concurrent run', result.stdout)

    def test_token_is_never_printed(self) -> None:
        for extra in (
            {'GH_LIST_FIRST': '0', 'GH_CREATE': 'ok'},
            {'GH_LIST_FIRST': '0', 'GH_CREATE': 'fail', 'GH_LIST_NEXT': '0'},
        ):
            with self.subTest(extra=extra):
                result = self.run_script(**extra)
                self.assertNotIn(SECRET, result.stdout)
                self.assertNotIn(SECRET, result.stderr)


class WorkflowWiringTest(unittest.TestCase):
    def test_no_unconditional_true(self) -> None:
        text = WORKFLOW.read_text(encoding='utf-8')
        command_lines = [
            line for line in text.splitlines() if not line.lstrip().startswith('#')
        ]
        self.assertFalse(
            [line for line in command_lines if '|| true' in line],
            'the changelog PR step must not swallow every failure with `|| true`',
        )

    def test_invokes_script_with_app_token(self) -> None:
        text = WORKFLOW.read_text(encoding='utf-8')
        self.assertIn('open_changelog_pr.sh', text)
        self.assertIn('GH_TOKEN', text)


if __name__ == '__main__':
    unittest.main()
