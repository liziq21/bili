#!/usr/bin/env python3
"""Unit tests for tool/retry_transient_command.sh.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v
"""

from __future__ import annotations

import os
import subprocess  # nosec B404
import sys
import tempfile
import textwrap
import unittest
from pathlib import Path
from unittest import mock

SCRIPT = Path(__file__).resolve().parent / 'retry_transient_command.sh'

FAKE_COMMAND = textwrap.dedent(
    '''
    import os
    import pathlib
    import sys

    counter = pathlib.Path(os.environ["FAKE_COUNTER"])
    attempts = int(counter.read_text()) + 1
    counter.write_text(str(attempts))
    if attempts <= int(os.environ.get("FAKE_FAIL_UNTIL", "0")):
        messages = os.environ.get("FAKE_MESSAGES")
        if messages:
            parts = messages.split("|")
            print(parts[min(attempts - 1, len(parts) - 1)])
        else:
            print(os.environ.get("FAKE_MESSAGE", "Received status code 429 from server: Too Many Requests"))
        sys.exit(int(os.environ.get("FAKE_EXIT", "1")))
    print("command succeeded")
    '''
)


class RetryTransientCommandTest(unittest.TestCase):
    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.tmp = Path(self._tmp.name)
        self.counter = self.tmp / 'counter'
        self.counter.write_text('0')
        self.fake = self.tmp / 'fake_command.py'
        self.fake.write_text(FAKE_COMMAND)

    def run_script(self, *args: object, **env: str) -> subprocess.CompletedProcess:
        # A minimal environment: inheriting the caller's shell would let a
        # developer's exported RETRY_LOG_PATH point the wrapper at a real file,
        # which it truncates, and would make the tests depend on ambient state.
        merged = {
            'PATH': os.environ.get('PATH', '/usr/local/bin:/usr/bin:/bin'),
            'FAKE_COUNTER': str(self.counter),
            **env,
        }
        # The wrapper under test is this repository's own script; every argument
        # is a literal from this file, so there is no external input and no shell.
        return subprocess.run(  # nosemgrep  # nosec B603
            [str(SCRIPT), *(str(arg) for arg in args)],
            capture_output=True,
            text=True,
            env=merged,
            check=False,
        )

    def attempts(self) -> int:
        return int(self.counter.read_text())

    def command(self) -> tuple[str, str]:
        return (sys.executable, str(self.fake))

    def test_success_on_first_attempt_is_not_retried(self) -> None:
        # given a command that succeeds immediately
        result = self.run_script(3, 0, *self.command())

        # then it runs once and the exit code is preserved
        self.assertEqual(result.returncode, 0)
        self.assertEqual(self.attempts(), 1)
        self.assertIn('Attempt 1/3', result.stdout)
        self.assertNotIn('retrying', result.stdout)

    def test_transient_failure_is_retried_until_success(self) -> None:
        # given two 429 responses followed by success
        result = self.run_script(3, 0, *self.command(), FAKE_FAIL_UNTIL='2')

        # then the wrapper retries and reports each retry
        self.assertEqual(result.returncode, 0)
        self.assertEqual(self.attempts(), 3)
        self.assertEqual(result.stdout.count('::warning::'), 2)
        self.assertIn('Received status code 429', result.stdout)

    def test_server_error_is_treated_as_transient(self) -> None:
        # given a 503 response followed by success
        result = self.run_script(
            2,
            0,
            *self.command(),
            FAKE_FAIL_UNTIL='1',
            FAKE_MESSAGE='Received status code 503 from server: Service Unavailable',
        )

        # then it is retried
        self.assertEqual(result.returncode, 0)
        self.assertEqual(self.attempts(), 2)

    def test_connection_reset_is_treated_as_transient(self) -> None:
        # given a dropped connection followed by success
        result = self.run_script(
            2,
            0,
            *self.command(),
            FAKE_FAIL_UNTIL='1',
            FAKE_MESSAGE='Connection reset by peer',
        )

        # then it is retried
        self.assertEqual(result.returncode, 0)
        self.assertEqual(self.attempts(), 2)

    def test_non_transient_failure_is_not_retried(self) -> None:
        # given a compile error
        result = self.run_script(
            3,
            0,
            *self.command(),
            FAKE_FAIL_UNTIL='99',
            FAKE_MESSAGE="error: undefined name 'foo'",
        )

        # then the wrapper fails immediately with the original status
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.attempts(), 1)
        self.assertIn('not retrying', result.stdout)

    def test_missing_artifact_is_not_retried(self) -> None:
        # given a permanent 404 wrapped in Gradle's "Could not GET" message
        result = self.run_script(
            3,
            0,
            *self.command(),
            FAKE_FAIL_UNTIL='99',
            FAKE_MESSAGE=(
                "Could not GET 'https://repo.maven.apache.org/maven2/io/flutter/x.pom'. "
                '> Received status code 404 from server: Not Found'
            ),
        )

        # then only the transient status codes trigger a retry
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.attempts(), 1)

    def test_earlier_transient_attempt_does_not_mask_later_compile_error(self) -> None:
        # given a 429 on the first attempt and a compile error on the second
        result = self.run_script(
            3,
            0,
            *self.command(),
            FAKE_FAIL_UNTIL='99',
            FAKE_MESSAGES=(
                'Received status code 429 from server: Too Many Requests|'
                "error: undefined name 'foo'"
            ),
        )

        # then the second attempt is classified on its own output, so it stops
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.attempts(), 2)
        self.assertIn('not retrying', result.stdout)

    def test_ambient_retry_log_path_is_not_inherited(self) -> None:
        # given a developer shell that exports RETRY_LOG_PATH
        victim = self.tmp / 'keep.txt'
        victim.write_text('keep me')

        # when the wrapper runs through the helper
        with mock.patch.dict(os.environ, {'RETRY_LOG_PATH': str(victim)}):
            result = self.run_script(1, 0, *self.command())

        # then the ambient path is not inherited and stays untouched
        self.assertEqual(result.returncode, 0)
        self.assertEqual(victim.read_text(), 'keep me')

    def test_attempts_are_bounded(self) -> None:
        # given a rate limit that never clears
        result = self.run_script(3, 0, *self.command(), FAKE_FAIL_UNTIL='99')

        # then the wrapper stops after MAX_ATTEMPTS
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.attempts(), 3)
        self.assertIn('still failing after 3 attempts', result.stdout)

    def test_exit_code_is_propagated(self) -> None:
        # given a non-transient failure with a custom status
        result = self.run_script(
            2,
            0,
            *self.command(),
            FAKE_FAIL_UNTIL='99',
            FAKE_MESSAGE='error: build failed',
            FAKE_EXIT='7',
        )

        # then that status is what the caller sees
        self.assertEqual(result.returncode, 7)

    def test_retry_log_path_keeps_all_attempts(self) -> None:
        # given a caller that wants the combined log
        log = self.tmp / 'build.log'
        result = self.run_script(
            2,
            0,
            *self.command(),
            FAKE_FAIL_UNTIL='1',
            RETRY_LOG_PATH=str(log),
        )

        # then both attempts are written to the file
        self.assertEqual(result.returncode, 0)
        contents = log.read_text()
        self.assertIn('Received status code 429', contents)
        self.assertIn('command succeeded', contents)

    def test_missing_arguments_print_usage(self) -> None:
        # given no arguments
        result = self.run_script()

        # then the wrapper refuses to run
        self.assertEqual(result.returncode, 2)
        self.assertIn('usage:', result.stderr)

    def test_non_numeric_arguments_print_usage(self) -> None:
        # given a non-numeric attempt count
        result = self.run_script('abc', 0, *self.command())

        # then the wrapper refuses to run
        self.assertEqual(result.returncode, 2)
        self.assertIn('usage:', result.stderr)


if __name__ == '__main__':
    unittest.main()
