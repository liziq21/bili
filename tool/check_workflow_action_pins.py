#!/usr/bin/env python3
"""Fail when a GitHub Actions workflow runs an external action by mutable ref.

Every external `uses:` under `.github/workflows/` must resolve to immutable
code: either a 40-character commit SHA or a Docker `sha256:` digest. A branch,
tag, or short SHA can change without any commit in this repository, so a
workflow that hands `secrets.GITHUB_TOKEN` to such a reference lets whoever
controls the upstream ref change what runs next to repository credentials.

A local `./path` reference resolves inside this repository and is allowed.

The check also flags a `pull_request_target` workflow that passes a repository
secret to an action that is not pinned, because that event exposes secrets to
runs started by fork pull requests.

Usage:
  python3 tool/check_workflow_action_pins.py            # check every workflow
  python3 tool/check_workflow_action_pins.py file.yml   # check specific files
"""

from __future__ import annotations

import argparse
import re
import sys
from collections.abc import Iterator
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_WORKFLOW_DIR = REPO_ROOT / '.github' / 'workflows'
DEFAULT_WORKFLOW_FILES = tuple(
    sorted(
        path
        for path in DEFAULT_WORKFLOW_DIR.glob('*')
        if path.suffix in {'.yml', '.yaml'} and path.is_file()
    )
)

_SHA_RE = re.compile(r'^[0-9a-fA-F]{40}$')
_DOCKER_DIGEST_RE = re.compile(r'@sha256:[0-9a-fA-F]{64}$')
# Block-mapping form: `uses:`, `- uses:`, `"uses":`, `uses :`.
_USES_BLOCK_RE = re.compile(r'^\s*(?:-\s+)?["\']?uses["\']?\s*:\s*(.+?)\s*$')
# Flow-mapping form: `- {uses: x}`, `steps: [{uses: x}]`, `{name: a, uses: x}`.
_USES_FLOW_RE = re.compile(r'(?:^|[{,])\s*["\']?uses["\']?\s*:\s*([^,}\]]+)')
# A `run: |` / `run: >` header opens a literal block whose body must be skipped.
_BLOCK_SCALAR_RE = re.compile(r':\s*[|>][0-9+\-]*\s*(?:#.*)?$')
_PULL_REQUEST_TARGET_BLOCK_RE = re.compile(r'^\s*pull_request_target\s*:', re.MULTILINE)
_PULL_REQUEST_TARGET_INLINE_RE = re.compile(r'\bon\s*:\s*pull_request_target\b')
_PULL_REQUEST_TARGET_FLOW_RE = re.compile(r'\bon\s*:\s*\[[^\]]*pull_request_target\b')
_SECRET_RE = re.compile(r'\bsecrets[.:\[]')


def _clean_value(raw: str) -> str:
    """Drop a trailing YAML comment and surrounding quotes."""
    value = raw.split(' #', 1)[0].strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in {'"', "'"}:
        value = value[1:-1]
    return value


def iter_uses(lines: list[str]) -> Iterator[tuple[int, str]]:
    """Yield ``(line_number, value)`` for every ``uses:`` entry.

    Handles block and flow mappings, quoted keys, and skips literal block
    scalars so text like ``echo "uses: x"`` inside ``run: |`` is not mistaken
    for an action reference.
    """
    block_scalar_indent: int | None = None
    seen: set[tuple[int, str]] = set()
    for line_number, line in enumerate(lines, 1):
        if block_scalar_indent is not None:
            if not line.strip():
                continue
            if len(line) - len(line.lstrip()) > block_scalar_indent:
                continue
            block_scalar_indent = None

        values: list[str] = []
        block_match = _USES_BLOCK_RE.match(line)
        if block_match is not None:
            values.append(block_match.group(1))
        if '{' in line or '[' in line:
            values.extend(match.group(1) for match in _USES_FLOW_RE.finditer(line))

        for raw in values:
            value = _clean_value(raw)
            if value and (line_number, value) not in seen:
                seen.add((line_number, value))
                yield line_number, value

        if _BLOCK_SCALAR_RE.search(line):
            block_scalar_indent = len(line) - len(line.lstrip())


def is_pull_request_target(text: str) -> bool:
    return (
        _PULL_REQUEST_TARGET_BLOCK_RE.search(text) is not None
        or _PULL_REQUEST_TARGET_INLINE_RE.search(text) is not None
        or _PULL_REQUEST_TARGET_FLOW_RE.search(text) is not None
    )


def iter_step_blocks(lines: list[str]) -> list[tuple[int, int]]:
    """Return ``(start, end)`` 1-based inclusive ranges for ``- `` list items.

    A block ends at the next sibling list item or at the first non-blank line
    that dedents below the item, so a step never swallows the next job.
    """
    blocks: list[tuple[int, int]] = []
    index = 0
    while index < len(lines):
        match = re.match(r'^(\s*)-\s', lines[index])
        if match is None:
            index += 1
            continue
        indent = len(match.group(1))
        start = index
        end = index + 1
        while end < len(lines):
            line = lines[end]
            if not line.strip():
                end += 1
                continue
            current_indent = len(line) - len(line.lstrip())
            if current_indent < indent:
                break
            if current_indent == indent and re.match(r'^\s*-\s', line):
                break
            end += 1
        blocks.append((start + 1, end))
        index = end
    return blocks


def classify(value: str) -> tuple[bool, str | None]:
    """Return ``(is_pinned, problem)`` for one ``uses:`` value."""
    if value.startswith('./') or value.startswith('.\\'):
        return True, None
    if value.startswith('docker://'):
        if _DOCKER_DIGEST_RE.search(value):
            return True, None
        return False, f'{value} is a Docker reference without a sha256 digest'
    if '@' not in value:
        return False, f'{value} has no @ref and is not a local path'
    ref = value.rsplit('@', 1)[1]
    if _SHA_RE.match(ref):
        return True, None
    return False, f'{value} is not pinned to a 40-character commit SHA'


def _block_lines(line_number: int, blocks: list[tuple[int, int]], lines: list[str]) -> list[str]:
    for start, end in blocks:
        if start <= line_number <= end:
            return lines[start - 1 : end]
    return lines


def check_text(text: str, path: str) -> list[str]:
    lines = text.splitlines()
    blocks = iter_step_blocks(lines)
    on_pull_request_target = is_pull_request_target(text)
    problems: list[str] = []
    for line_number, value in iter_uses(lines):
        is_pinned, reason = classify(value)
        if is_pinned:
            continue
        problems.append(f'{path}:{line_number}: {reason}')
        if on_pull_request_target:
            step_text = '\n'.join(_block_lines(line_number, blocks, lines))
            if _SECRET_RE.search(step_text):
                problems.append(
                    f'{path}:{line_number}: pull_request_target passes a secret '
                    f'to an action that is not pinned to a commit SHA ({value})'
                )
    return problems


def check_file(path: Path) -> list[str]:
    return check_text(path.read_text(encoding='utf-8'), str(path))


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        'files',
        nargs='*',
        type=Path,
        help='Workflow files to check (default: every .github/workflows/*.yml)',
    )
    args = parser.parse_args(argv)
    files = args.files or list(DEFAULT_WORKFLOW_FILES)

    problems: list[str] = []
    for path in files:
        if not path.is_file():
            problems.append(f'{path}: file not found')
            continue
        problems.extend(check_file(path))

    if problems:
        for problem in problems:
            print(problem, file=sys.stderr)
        return 1
    print(f'All external actions in {len(files)} workflow file(s) are pinned.')
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
