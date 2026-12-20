#!/usr/bin/env python3
"""Validate the ``target_ref`` input of the golden re-record workflow.

``.github/workflows/rerecord-goldens.yml`` checks out a caller-supplied ref,
runs the test suite with ``--update-goldens`` inside a job that holds
``contents: write`` and opens pull requests. The input is therefore untrusted:
before the workflow installs Flutter, runs tests, uploads artifacts or opens a
pull request, it must prove that ``target_ref`` names an existing *branch* on
the remote.

Only a branch is accepted. Tags, arbitrary commit SHAs and other ref types are
rejected, because the generated pull request is opened with
``base: <target_ref>`` and a non-branch base is not a valid review target.

The ``slug`` output used to build the pull-request branch name is derived from
the validated branch, never from the raw input, and is written to
``$GITHUB_OUTPUT`` in a way that cannot inject additional output fields.

Usage:
  python3 tool/validate_golden_target_ref.py

Environment:
  TARGET_REF     Raw, untrusted input to validate (required).
  REMOTE_URL     Remote to query for the branch (default: origin).
  GITHUB_OUTPUT  When set, ``slug=<value>`` is appended to this file.
"""

from __future__ import annotations

# Git is invoked with a literal argv list (no shell); callers pass a validated ref.
import argparse
import os
import subprocess  # nosec B404
import sys
from pathlib import Path
from typing import Callable

MAX_REF_LENGTH = 255
_REF_PREFIX = 'refs/'

Runner = Callable[..., subprocess.CompletedProcess]


class ValidationError(Exception):
    """The supplied ref is not an acceptable branch target."""


def _reject_control_characters(name: str) -> None:
    for char in name:
        if ord(char) < 0x20 or ord(char) == 0x7F:
            raise ValidationError(
                'target_ref must not contain control characters or newlines'
            )


def validate_ref_syntax(name: str, *, runner: Runner = subprocess.run) -> None:
    """Reject anything that is not a syntactically valid branch name.

    ``git check-ref-format --branch`` is the authoritative check: it rejects
    spaces, ``~^:?*[\\``, ``..``, ``@{``, a trailing ``/`` or ``.``, a
    ``.lock`` suffix, a leading ``-`` and an empty name.
    """
    if not name:
        raise ValidationError('target_ref must not be empty')
    _reject_control_characters(name)
    if len(name) > MAX_REF_LENGTH:
        raise ValidationError(
            f'target_ref must be at most {MAX_REF_LENGTH} characters'
        )
    if name.startswith(_REF_PREFIX):
        raise ValidationError(
            'target_ref must be a branch name, not a fully-qualified ref'
        )
    result = runner(
        ['git', 'check-ref-format', '--branch', name],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        detail = (result.stderr or result.stdout or '').strip()
        suffix = f': {detail}' if detail else ''
        raise ValidationError(f'target_ref is not a valid branch name{suffix}')


def branch_slug(name: str) -> str:
    """Return a ref-safe slug for the generated pull-request branch name.

    ``/`` is the only separator that would nest the generated ref, so it is
    replaced with ``-``. Every other character has already passed
    :func:`validate_ref_syntax`, so the slug cannot introduce unsafe bytes.
    """
    slug = name.replace('/', '-')
    _reject_control_characters(slug)
    return slug


def remote_branch_exists(
    remote_url: str,
    name: str,
    *,
    runner: Runner = subprocess.run,
) -> bool:
    """Return whether ``refs/heads/<name>`` exists on ``remote_url``.

    ``git ls-remote --exit-code --heads`` exits ``0`` when the ref matches and
    ``2`` when it does not. Any other exit status is a real failure (bad URL,
    network error), not "branch missing", so it is surfaced instead of being
    read as a valid branch.
    """
    result = runner(
        [
            'git',
            'ls-remote',
            '--exit-code',
            '--heads',
            '--',
            remote_url,
            f'refs/heads/{name}',
        ],
        capture_output=True,
        text=True,
    )
    if result.returncode == 0:
        return True
    if result.returncode == 2:
        return False
    detail = (result.stderr or result.stdout or '').strip()
    raise RuntimeError(
        f'failed to query {remote_url} for branch {name!r}'
        + (f': {detail}' if detail else '')
    )


def write_output(path: Path, key: str, value: str) -> None:
    """Append ``key=value`` to a ``$GITHUB_OUTPUT`` file safely.

    GitHub reads one ``name=value`` pair per line, so a value containing a
    newline could add fields the workflow never intended. Both the key and the
    value are validated here rather than trusting the caller.
    """
    if not key or not (key[0].isalpha() or key[0] == '_'):
        raise ValueError(f'invalid output key: {key!r}')
    if not all(char.isalnum() or char in {'_', '-'} for char in key):
        raise ValueError(f'invalid output key: {key!r}')
    if '\n' in value or '\r' in value:
        raise ValueError('output value must not contain newlines')
    _reject_control_characters(value)
    with path.open('a', encoding='utf-8') as handle:
        handle.write(f'{key}={value}\n')


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        '--remote-url',
        default=os.environ.get('REMOTE_URL', 'origin'),
        help='Remote to query (default: $REMOTE_URL or origin)',
    )
    parser.add_argument(
        '--output',
        default=os.environ.get('GITHUB_OUTPUT'),
        help='File to append step outputs to (default: $GITHUB_OUTPUT)',
    )
    args = parser.parse_args(argv)

    target_ref = os.environ.get('TARGET_REF', '')
    try:
        validate_ref_syntax(target_ref)
        if not remote_branch_exists(args.remote_url, target_ref):
            raise ValidationError(
                f'target_ref {target_ref!r} is not an existing branch on {args.remote_url}'
            )
        slug = branch_slug(target_ref)
    except (ValidationError, RuntimeError) as error:
        print(f'::error::{error}', file=sys.stderr)
        return 1

    if args.output:
        write_output(Path(args.output), 'slug', slug)
    else:
        print(f'slug={slug}')

    print(f'target_ref validated: {target_ref} (slug={slug})')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
