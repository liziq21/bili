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
# `uses:` whose value sits on a following line: the ref cannot be verified here.
_USES_EMPTY_RE = re.compile(r'^\s*(?:-\s+)?["\']?uses["\']?\s*:\s*$')
# Flow-mapping key: `uses:` or `"uses":` at a key position.
_USES_FLOW_KEY_RE = re.compile(r'["\']?uses["\']?\s*:\s*')
# First block mapping key on a line and its inline value.
_BLOCK_KEY_VALUE_RE = re.compile(
    r'^\s*(?:-\s+)?["\']?[A-Za-z_][\w.-]*["\']?\s*:\s*(?P<value>.*)$'
)
_BLOCK_KEY_RE = re.compile(
    r'^(?:-\s+)?["\']?(?P<key>[A-Za-z_][\w.-]*)["\']?\s*:'
)
# Mapping keys whose children are inputs, never action references.
_INPUT_MAPPING_KEYS = frozenset({
    'with', 'env', 'secrets', 'strategy', 'matrix', 'outputs',
    'permissions', 'defaults', 'concurrency', 'container', 'services',
})
# Flow mappings under these keys hold job ids, event config, or steps.
_FLOW_NON_ACTION_KEYS = _INPUT_MAPPING_KEYS | {'on', 'jobs', 'steps'}
# A `key: |` / `key: >` header opens a block scalar. Its body is indented past
# the key, which is not necessarily the list marker's column (`- run: |`).
_BLOCK_SCALAR_KEY_RE = re.compile(
    r'^\s*(?:-\s+)?(?P<key>["\']?[A-Za-z_][\w.-]*["\']?)\s*:\s*[|>][0-9+\-]*\s*$'
)
_PULL_REQUEST_TARGET_BLOCK_RE = re.compile(
    r'^\s*["\']?pull_request_target["\']?\s*:', re.MULTILINE
)
_PULL_REQUEST_TARGET_INLINE_RE = re.compile(
    r'["\']?\bon["\']?\s*:\s*["\']?pull_request_target\b'
)
# Event sequences may wrap: `on: [push,\n  pull_request_target]`.
_PULL_REQUEST_TARGET_SEQUENCE_RE = re.compile(
    r'["\']?\bon["\']?\s*:\s*\[[^\]]*\bpull_request_target\b'
)
_PULL_REQUEST_TARGET_MAPPING_RE = re.compile(
    r'["\']?\bon["\']?\s*:\s*\{[^\n]*\bpull_request_target\b'
)
_SECRET_RE = re.compile(r'\bsecrets[.:\[]')


def _starts_quoted_scalar(line: str, index: int) -> bool:
    """True when the quote at `index` opens a quoted scalar.

    A quote inside a plain scalar is literal text: `name: Don't` and
    `name: Build '24` must not open quote tracking that hides `uses`.
    """
    if index == 0:
        return True
    previous = line[:index].rstrip()
    return not previous or previous[-1] in ':-,[{'


def _starts_flow_collection(line: str, index: int) -> bool:
    """True when the `{`/`[` at `index` opens a YAML flow collection.

    Braces inside a plain scalar (`run: echo {x}`) are text, not structure.
    """
    if index == 0:
        return True
    previous = line[:index].rstrip()
    return not previous or previous[-1] in ':[{,-'


def _strip_comment(line: str) -> str:
    """Drop a YAML comment while keeping `#` inside quotes and URLs.

    YAML only starts a comment at `#` preceded by whitespace (or at line
    start), so `owner/repo#tag` and quoted values survive.
    """
    quote: str | None = None
    index = 0
    while index < len(line):
        char = line[index]
        if quote is not None:
            if quote == '"' and char == '\\':
                index += 2
                continue
            if char == quote:
                quote = None
            index += 1
            continue
        if char in {'"', "'"} and _starts_quoted_scalar(line, index):
            quote = char
            index += 1
            continue
        if char == '#' and (index == 0 or line[index - 1].isspace()):
            return line[:index]
        index += 1
    return line


def _clean_value(raw: str) -> str:
    """Drop a trailing YAML comment and surrounding quotes."""
    value = _strip_comment(raw).strip()
    if len(value) >= 2 and value[0] == value[-1] and value[0] in {'"', "'"}:
        value = value[1:-1]
    return value


def _flow_parent_key(line: str, index: int) -> str | None:
    """Return the mapping key whose value starts at `index`, if any."""
    before = line[:index].rstrip()
    if not before.endswith(':'):
        return None
    match = re.search(r'["\']?([A-Za-z_][\w.-]*)["\']?$', before[:-1].rstrip())
    return match.group(1) if match is not None else None


def _block_scalar_body(
    line: str, boundary: int | None
) -> tuple[bool, int | None]:
    """Track a block-scalar body.

    Returns ``(skip_line, new_boundary)``: body and blank lines are skipped
    while the boundary stays; the first line at or past the boundary ends the
    scalar and is parsed normally.
    """
    if boundary is None:
        return False, None
    if not line.strip():
        return True, boundary
    indent = len(line) - len(line.lstrip())
    if indent > boundary:
        return True, boundary
    return False, None


def _line_key(code: str) -> tuple[str | None, int]:
    """Return the first block key on the line and its effective indent."""
    stripped = code.lstrip()
    indent = len(code) - len(stripped)
    match = _BLOCK_KEY_RE.match(stripped)
    if match is None:
        return None, indent
    # The key column follows the list marker and any extra spacing.
    return match.group('key'), indent + match.start('key')


def _uses_values(
    code: str, nested_input: bool, job_context: bool
) -> list[str]:
    """Return the `uses` values on one line, honouring the input-mapping rule."""
    values: list[str] = []
    if not nested_input:
        block_match = _USES_BLOCK_RE.match(code)
        if block_match is not None:
            values.append(block_match.group(1))
        elif _USES_EMPTY_RE.match(code) is not None:
            values.append('')
    if _has_flow_collection(code):
        values.extend(_iter_flow_uses(code, job_context))
    return values


def _code_lines(lines: list[str]) -> list[str]:
    """Strip comments but keep block-scalar bodies, which may hold secrets."""
    result: list[str] = []
    boundary: int | None = None
    for line in lines:
        skip, boundary = _block_scalar_body(line, boundary)
        if skip:
            result.append(line)
            continue
        code = _strip_comment(line)
        result.append(code)
        scalar_match = _BLOCK_SCALAR_KEY_RE.match(code)
        if scalar_match is not None:
            boundary = scalar_match.start('key')
    return result


def _has_flow_collection(code: str) -> bool:
    """True when the line's value can contain a YAML flow collection.

    `run: echo {uses: x}` puts braces inside a plain scalar, so there is no
    flow mapping to inspect.
    """
    if '{' not in code and '[' not in code:
        return False
    match = _BLOCK_KEY_VALUE_RE.match(code)
    if match is None:
        return True
    return match.group('value').lstrip().startswith(('{', '['))


def _is_flow_key_start(line: str, index: int) -> bool:
    """True when `index` is the first non-space char after `{`, `[`, or `,`."""
    before = line[:index].rstrip()
    return bool(before) and before[-1] in '{[,'


def _read_flow_value(line: str, start: int) -> tuple[str, int]:
    """Read a flow-mapping value up to `,`, `}` or `]` outside quotes."""
    quote: str | None = None
    index = start
    while index < len(line):
        char = line[index]
        if quote is not None:
            if quote == '"' and char == '\\':
                index += 2
                continue
            if char == quote:
                quote = None
            index += 1
            continue
        if char in {'"', "'"} and _starts_quoted_scalar(line, index):
            quote = char
            index += 1
            continue
        if char in ',}]':
            break
        index += 1
    return _clean_value(line[start:index]), index


def _iter_flow_uses(line: str, job_context: bool = False) -> Iterator[str]:
    """Yield `uses` values that can be step or job action references.

    A `uses` key names an action when its mapping is a sequence element
    (`steps: [{uses: x}]`, `- {uses: x}`) or a job mapping
    (`jobs: {build: {uses: x}}`), not when it belongs to an input mapping
    (`with: {uses: production}`) or to text inside a plain scalar.
    """
    # (collection, action_mapping, introducing_key) per open flow collection.
    stack: list[tuple[str, bool, str | None]] = []
    quote: str | None = None
    index = 0
    while index < len(line):
        char = line[index]
        if quote is not None:
            if quote == '"' and char == '\\':
                index += 2
                continue
            if char == quote:
                quote = None
            index += 1
            continue
        if stack and stack[-1][1] and _is_flow_key_start(line, index):
            match = _USES_FLOW_KEY_RE.match(line, index)
            if match is not None:
                value, end = _read_flow_value(line, match.end())
                yield value
                index = end
                continue
        if char in {'"', "'"} and _starts_quoted_scalar(line, index):
            quote = char
            index += 1
            continue
        if char in '{[':
            if not _starts_flow_collection(line, index):
                index += 1
                continue
            previous = line[:index].rstrip()
            element = not previous or previous[-1] in '[,-'
            key = _flow_parent_key(line, index)
            # The first mapping on a line under `jobs` is a job mapping even
            # when its id collides with an input key name (`matrix`, `env`).
            top_level = not stack
            parent_jobs = bool(stack) and stack[-1][2] == 'jobs'
            action = char == '{' and (
                element
                or parent_jobs
                or (top_level and job_context)
                or (key is not None and key not in _FLOW_NON_ACTION_KEYS)
            )
            stack.append((char, action, key))
            index += 1
            continue
        if char in '}]':
            if stack:
                stack.pop()
            index += 1
            continue
        index += 1


def iter_uses(lines: list[str]) -> Iterator[tuple[int, str]]:
    """Yield ``(line_number, value)`` for every ``uses:`` entry.

    Handles block and single-line flow mappings, quoted keys and values, and
    skips literal block scalars so text like ``echo "uses: x"`` inside
    ``run: |`` is not mistaken for an action reference. Comments and quoted
    scalars are never scanned for `uses`. A quoted scalar is assumed to start
    and end on the same line; a block scalar is the supported way to embed
    multi-line text. A `uses:` whose value is on a following line yields an
    empty value so the caller can fail closed instead of ignoring it. A
    `uses:` under an input mapping (``with``, ``env``, ...) is an input, not an
    action, and is skipped in both block and flow form.

    This is a line-oriented subset of YAML, not a full parser. The supported
    shapes are the ones GitHub workflows use in practice; a new shape the gate
    cannot classify belongs in an adversarial test here rather than in an
    assumption that it is covered.
    """
    boundary: int | None = None
    parents: list[tuple[int, str, str | None]] = []
    seen: set[tuple[int, str]] = set()
    for line_number, line in enumerate(lines, 1):
        skip, boundary = _block_scalar_body(line, boundary)
        if skip:
            continue
        if not line.strip() or line.lstrip().startswith('#'):
            continue

        code = _strip_comment(line)
        key, indent = _line_key(code)
        while parents and parents[-1][0] >= indent:
            parents.pop()
        parent_key = parents[-1][1] if parents else None
        # A job id under `jobs` may collide with an input key name.
        nested_input = (
            parent_key in _INPUT_MAPPING_KEYS
            and (parents[-1][2] if parents else None) != 'jobs'
        )

        job_context = parent_key == 'jobs'
        for raw in _uses_values(code, nested_input, job_context):
            value = _clean_value(raw)
            if (line_number, value) in seen:
                continue
            seen.add((line_number, value))
            yield line_number, value

        if key is not None:
            parents.append((indent, key, parent_key))
        scalar_match = _BLOCK_SCALAR_KEY_RE.match(code)
        if scalar_match is not None:
            boundary = scalar_match.start('key')


def is_pull_request_target(text: str) -> bool:
    return (
        _PULL_REQUEST_TARGET_BLOCK_RE.search(text) is not None
        or _PULL_REQUEST_TARGET_INLINE_RE.search(text) is not None
        or _PULL_REQUEST_TARGET_SEQUENCE_RE.search(text) is not None
        or _PULL_REQUEST_TARGET_MAPPING_RE.search(text) is not None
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
    if not value:
        return False, 'uses has no ref on this line; it cannot be verified'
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
    # Comments cannot declare events or pass secrets, but block-scalar bodies
    # are content and may still hold expressions.
    code_lines = _code_lines(lines)
    on_pull_request_target = is_pull_request_target('\n'.join(code_lines))
    problems: list[str] = []
    for line_number, value in iter_uses(lines):
        is_pinned, reason = classify(value)
        if is_pinned:
            continue
        problems.append(f'{path}:{line_number}: {reason}')
        if on_pull_request_target:
            step_text = '\n'.join(_block_lines(line_number, blocks, code_lines))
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
