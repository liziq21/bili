#!/usr/bin/env python3
"""Fail when a workspace package imports `dart:io` from its library code.

The app targets Web alongside Android, iOS, Linux, macOS and Windows. On Web,
`dart:io` compiles to an unsupported stub: the build succeeds and the first use
throws `UnsupportedError` at runtime, in the browser, far from the import. That
silent failure is why the rule lives in a static check instead of the compiler —
`flutter build web` cannot report it, and `flutter analyze` sees a valid library.
`packages/*/lib` is the shared layer every source module and the app depend on,
so the rule is enforced there rather than per platform-specific entry point
(see issue #1150).

A directive is safe only when `dart:io` can be selected on the platforms that
have it and nowhere else, which is what `if (dart.library.io)` expresses:

    import 'stub.dart' if (dart.library.io) 'dart:io';   # safe, not reported

`dart:io` as the default URI, or behind any other condition, is still selected
on Web and is reported. Comments and string literals are lexed out first, so a
directive quoted in a comment or a fixture string never counts as an import.

Remaining offenders live in `tool/package_io_imports_allowlist.txt`, one path
per line with the reason attached. The list may only shrink: an entry that no
longer needs `dart:io`, or no longer exists, fails the check so it is deleted in
the same change, and `--base-ref` fails on entries the base revision does not
have, so a new entry cannot be appended quietly.

Usage:
  python3 tool/check_package_io_imports.py           # check every package
  python3 tool/check_package_io_imports.py --check   # same, CI spelling
  python3 tool/check_package_io_imports.py --check --base-ref FETCH_HEAD
"""

from __future__ import annotations

import argparse
import re
import subprocess
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent
PACKAGES_DIR = REPO_ROOT / 'packages'
ALLOWLIST_PATH = REPO_ROOT / 'tool' / 'package_io_imports_allowlist.txt'

# Build outputs and generated caches can contain copies of sources.
_IGNORED_DIRS = frozenset({'build', '.dart_tool', '.symlinks'})

# The condition that makes a `dart:io` branch unreachable on Web.
_IO_CONDITION = 'dart.library.io'

# `import`/`export` keywords and the `if (condition)` of a configuration URI.
_DIRECTIVE = re.compile(r'\b(?:import|export)\b')
_CONDITION = re.compile(r'\bif\s*\(\s*([\w.]+)\s*\)')


def library_files(packages_dir: Path = PACKAGES_DIR) -> list[Path]:
    """Every `.dart` file under a package `lib/`, sorted for stable output.

    `packages/` nests one extra level for the platform API sub-packages
    (`packages/bilibili/bpi`, `packages/youtube/ypi`), so the glob has to match
    a `lib/` at any depth below a package root.
    """
    return sorted(
        path
        for path in packages_dir.glob('**/lib/**/*.dart')
        if not _IGNORED_DIRS & set(path.parts)
    )


def _blanked(source: str) -> tuple[str, list[tuple[int, str]]]:
    """`source` with comments and string literals blanked, plus the literals.

    Blanking keeps every offset and newline in place, so a match on the result
    still maps back to the original text. Literals are returned with their
    offsets because directive URIs are plain string literals that have to be
    read back after blanking.
    """
    length = len(source)
    blanked = list(source)
    literals: list[tuple[int, str]] = []

    def blank(start: int, end: int) -> None:
        for index in range(start, min(end, length)):
            if blanked[index] != '\n':
                blanked[index] = ' '

    def skip_line_comment(start: int) -> int:
        end = source.find('\n', start)
        return length if end < 0 else end

    def skip_block_comment(start: int) -> int:
        depth = 0
        index = start
        while index < length:
            if source.startswith('/*', index):
                depth += 1
                index += 2
            elif source.startswith('*/', index):
                depth -= 1
                index += 2
                if depth == 0:
                    return index
            else:
                index += 1
        return length

    def skip_string(start: int) -> int:
        quote = source[start]
        raw = start > 0 and source[start - 1] in 'rR'
        delimiter = quote * 3 if source.startswith(quote * 3, start) else quote
        index = start + len(delimiter)
        while index < length:
            if not raw and source[index] == '\\':
                index += 2
                continue
            if source.startswith(delimiter, index):
                return index + len(delimiter)
            if source.startswith('${', index):
                index = skip_interpolation(index + 2)
                continue
            index += 1
        return length

    def skip_interpolation(start: int) -> int:
        depth = 1
        index = start
        while index < length:
            char = source[index]
            if char in '\'"':
                index = skip_string(index)
            elif source.startswith('//', index):
                index = skip_line_comment(index)
            elif source.startswith('/*', index):
                index = skip_block_comment(index)
            elif char == '{':
                depth += 1
                index += 1
            elif char == '}':
                depth -= 1
                index += 1
                if depth == 0:
                    return index
            else:
                index += 1
        return length

    index = 0
    while index < length:
        if source.startswith('//', index):
            end = skip_line_comment(index)
            blank(index, end)
            index = end
        elif source.startswith('/*', index):
            end = skip_block_comment(index)
            blank(index, end)
            index = end
        elif source[index] in '\'"':
            end = skip_string(index)
            literals.append((index, source[index:end]))
            blank(index, end)
            index = end
        else:
            index += 1
    return ''.join(blanked), literals


def _uri(literal: str) -> str:
    """The value of a string literal, without its quotes or `r` prefix."""
    return literal.strip().lstrip('rR').strip('\'"').strip()


def dart_io_directives(source: str) -> list[int]:
    """Offsets of directives that can select `dart:io` without it existing.

    A `dart:io` URI guarded by `if (dart.library.io)` is skipped: that branch is
    never selected on Web, which is the supported way to keep platform code out
    of the Web build.
    """
    blanked, literals = _blanked(source)
    offences = []
    for keyword in _DIRECTIVE.finditer(blanked):
        end = blanked.find(';', keyword.end())
        end = len(blanked) if end < 0 else end
        uris = [
            (start, _uri(literal))
            for start, literal in literals
            if keyword.end() <= start < end
        ]
        if not uris:
            continue
        conditions = [
            (match.start(), match.group(1))
            for match in _CONDITION.finditer(blanked, keyword.end(), end)
        ]
        for start, uri in uris:
            if uri != 'dart:io':
                continue
            guard = next(
                (
                    condition
                    for position, condition in reversed(conditions)
                    if position < start
                ),
                None,
            )
            if guard != _IO_CONDITION:
                offences.append(keyword.start())
                break
    return offences


def imports_dart_io(path: Path) -> bool:
    return bool(dart_io_directives(path.read_text(encoding='utf-8')))


def _parse_allowlist(text: str) -> list[str]:
    entries = []
    for line in text.splitlines():
        entry = line.split('#', 1)[0].strip()
        if entry:
            entries.append(entry)
    return entries


def read_allowlist(path: Path = ALLOWLIST_PATH) -> list[str]:
    """Allowlisted repo-relative paths, in file order, comments stripped."""
    if not path.is_file():
        return []
    return _parse_allowlist(path.read_text(encoding='utf-8'))


def read_allowlist_at(ref: str, path: Path = ALLOWLIST_PATH) -> list[str] | None:
    """Allowlist as committed at `ref`; `None` when that revision lacks it.

    Raises `ValueError` when `ref` is not a commit, so a typo in the CI wiring
    fails loudly instead of silently comparing against an empty list.
    """
    relative = path.relative_to(REPO_ROOT).as_posix()
    resolved = subprocess.run(
        ['git', 'rev-parse', '--verify', '--quiet', f'{ref}^{{commit}}'],
        cwd=REPO_ROOT,
        capture_output=True,
    )
    if resolved.returncode != 0:
        raise ValueError(f'unknown git ref: {ref}')
    exists = subprocess.run(
        ['git', 'cat-file', '-e', f'{ref}:{relative}'],
        cwd=REPO_ROOT,
        capture_output=True,
    )
    if exists.returncode != 0:
        return None
    shown = subprocess.run(
        ['git', 'show', f'{ref}:{relative}'],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
        check=True,
    )
    return _parse_allowlist(shown.stdout)


def check(
    packages_dir: Path = PACKAGES_DIR,
    allowlist: list[str] | None = None,
    root: Path = REPO_ROOT,
    base_allowlist: list[str] | None = None,
) -> list[str]:
    """Problems found, as human-readable lines; empty means the check passes."""
    entries = read_allowlist() if allowlist is None else allowlist
    allowed = set(entries)
    files = library_files(packages_dir)
    offenders = {
        path.relative_to(root).as_posix()
        for path in files
        if imports_dart_io(path)
    }

    problems = [
        f'{path}: imports dart:io; the Web target throws UnsupportedError '
        'on first use (see issue #1150)'
        for path in sorted(offenders - allowed)
    ]
    problems.extend(
        f'{entry}: allowlisted but no longer imports dart:io; '
        f'delete the entry from {ALLOWLIST_PATH.relative_to(REPO_ROOT)}'
        for entry in sorted(allowed - offenders)
    )
    if base_allowlist is not None:
        base = set(base_allowlist)
        problems.extend(
            f'{entry}: allowlist entry is not in the base revision; the list may '
            'only shrink (fix the import instead of adding an entry)'
            for entry in entries
            if entry not in base
        )
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        '--check',
        action='store_true',
        help='CI spelling; the check runs either way',
    )
    parser.add_argument(
        '--base-ref',
        metavar='REF',
        help='git ref the allowlist is compared against; entries it does not '
        'have are rejected, so the list can only shrink',
    )
    args = parser.parse_args(argv)

    base_allowlist = None
    if args.base_ref:
        try:
            base_allowlist = read_allowlist_at(args.base_ref) or []
        except ValueError as error:
            print(error, file=sys.stderr)
            return 2

    problems = check(base_allowlist=base_allowlist)
    if problems:
        for problem in problems:
            print(problem, file=sys.stderr)
        return 1
    print(
        f'No unexpected dart:io imports in {len(library_files())} '
        f'package library file(s).'
    )
    return 0


if __name__ == '__main__':
    raise SystemExit(main())
