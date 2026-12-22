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
the same change, and `--base-allowlist` fails on entries the base revision does
not have, so a new entry cannot be appended quietly. CI writes the base
revision's allowlist to a file and passes that path; this script never shells
out, so the check itself needs no repository or network access.

Usage:
  python3 tool/check_package_io_imports.py           # check every package
  python3 tool/check_package_io_imports.py --check   # same, CI spelling
  python3 tool/check_package_io_imports.py --check --base-allowlist BASE.txt
"""

from __future__ import annotations

import argparse
import re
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


class _Scanner:
    """Dart source with comments and string literals blanked out.

    Blanking keeps every offset and newline in place, so a match on the result
    still maps back to the original text. Literals are kept with their offsets
    because directive URIs are plain string literals that have to be read back
    after blanking.
    """

    def __init__(self, source: str) -> None:
        self.source = source
        self.length = len(source)
        self.blanked = list(source)
        self.literals: list[tuple[int, str]] = []
        self._scan()

    @property
    def text(self) -> str:
        return ''.join(self.blanked)

    def _scan(self) -> None:
        index = 0
        while index < self.length:
            index = self._consume(index)

    def _consume(self, index: int) -> int:
        """Blank the comment or literal starting at `index`; return the next one."""
        if self.source.startswith('//', index):
            return self._blank(index, self._line_comment_end(index))
        if self.source.startswith('/*', index):
            return self._blank(index, self._block_comment_end(index))
        if self.source[index] in '\'"':
            end = self._string_end(index)
            self.literals.append((index, self.source[index:end]))
            return self._blank(index, end)
        return index + 1

    def _blank(self, start: int, end: int) -> int:
        for index in range(start, min(end, self.length)):
            if self.blanked[index] != '\n':
                self.blanked[index] = ' '
        return end

    def _line_comment_end(self, start: int) -> int:
        end = self.source.find('\n', start)
        return self.length if end < 0 else end

    def _block_comment_end(self, start: int) -> int:
        depth = 0
        index = start
        while index < self.length:
            if self.source.startswith('/*', index):
                depth += 1
                index += 2
            elif self.source.startswith('*/', index):
                depth -= 1
                index += 2
                if depth == 0:
                    return index
            else:
                index += 1
        return self.length

    def _string_end(self, start: int) -> int:
        quote = self.source[start]
        raw = start > 0 and self.source[start - 1] in 'rR'
        delimiter = quote * 3 if self.source.startswith(quote * 3, start) else quote
        index = start + len(delimiter)
        while index < self.length:
            if not raw and self.source[index] == '\\':
                index += 2
            elif self.source.startswith(delimiter, index):
                return index + len(delimiter)
            elif self.source.startswith('${', index):
                index = self._interpolation_end(index + 2)
            else:
                index += 1
        return self.length

    def _interpolation_end(self, start: int) -> int:
        depth = 1
        index = start
        while index < self.length:
            char = self.source[index]
            if char in '\'"':
                index = self._string_end(index)
            elif self.source.startswith('//', index):
                index = self._line_comment_end(index)
            elif self.source.startswith('/*', index):
                index = self._block_comment_end(index)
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
        return self.length


def _uri(literal: str) -> str:
    """The value of a string literal, without its quotes or `r` prefix."""
    return literal.strip().lstrip('rR').strip('\'"').strip()


def dart_io_directives(source: str) -> list[int]:
    """Offsets of directives that can select `dart:io` without it existing.

    A `dart:io` URI guarded by `if (dart.library.io)` is skipped: that branch is
    never selected on Web, which is the supported way to keep platform code out
    of the Web build.
    """
    scanner = _Scanner(source)
    blanked = scanner.text
    offences = []
    for keyword in _DIRECTIVE.finditer(blanked):
        end = blanked.find(';', keyword.end())
        end = len(blanked) if end < 0 else end
        uris = _uris(scanner.literals, keyword.end(), end)
        if not uris:
            continue
        conditions = _conditions(blanked, keyword.end(), end)
        if any(_selects_dart_io(uri, conditions, offset) for offset, uri in uris):
            offences.append(keyword.start())
    return offences


def _uris(
    literals: list[tuple[int, str]], start: int, end: int
) -> list[tuple[int, str]]:
    """The `(offset, value)` of every string literal inside one directive."""
    return [
        (offset, _uri(literal))
        for offset, literal in literals
        if start <= offset < end
    ]


def _conditions(blanked: str, start: int, end: int) -> list[tuple[int, str]]:
    """`(offset, condition)` for each `if (...)` inside one directive."""
    return [
        (match.start(), match.group(1))
        for match in _CONDITION.finditer(blanked, start, end)
    ]


def _selects_dart_io(
    uri: str, conditions: list[tuple[int, str]], offset: int
) -> bool:
    """Whether this URI is `dart:io` and can be picked off an io platform."""
    if uri != 'dart:io':
        return False
    guard = next(
        (condition for position, condition in reversed(conditions) if position < offset),
        None,
    )
    return guard != _IO_CONDITION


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


def check(
    packages_dir: Path = PACKAGES_DIR,
    allowlist: list[str] | None = None,
    root: Path = REPO_ROOT,
    base_allowlist: list[str] | None = None,
) -> list[str]:
    """Problems found, as human-readable lines; empty means the check passes."""
    entries = read_allowlist() if allowlist is None else allowlist
    allowed = set(entries)
    offenders = _offenders(packages_dir, root)
    problems = _unlisted(offenders - allowed)
    problems.extend(_stale(allowed - offenders))
    if base_allowlist is not None:
        problems.extend(_added(entries, set(base_allowlist)))
    return problems


def _offenders(packages_dir: Path, root: Path) -> set[str]:
    """Repo-relative paths of library files that can reach `dart:io`."""
    return {
        path.relative_to(root).as_posix()
        for path in library_files(packages_dir)
        if imports_dart_io(path)
    }


def _unlisted(offenders: set[str]) -> list[str]:
    return [
        f'{path}: imports dart:io; the Web target throws UnsupportedError '
        'on first use (see issue #1150)'
        for path in sorted(offenders)
    ]


def _stale(allowed: set[str]) -> list[str]:
    return [
        f'{entry}: allowlisted but no longer imports dart:io; '
        f'delete the entry from {ALLOWLIST_PATH.relative_to(REPO_ROOT)}'
        for entry in sorted(allowed)
    ]


def _added(entries: list[str], base: set[str]) -> list[str]:
    return [
        f'{entry}: allowlist entry is not in the base revision; the list may '
        'only shrink (fix the import instead of adding an entry)'
        for entry in entries
        if entry not in base
    ]


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        '--check',
        action='store_true',
        help='CI spelling; the check runs either way',
    )
    parser.add_argument(
        '--base-allowlist',
        metavar='PATH',
        type=Path,
        help='the allowlist as committed on the base revision; entries this '
        'file does not have are rejected, so the list can only shrink',
    )
    args = parser.parse_args(argv)

    base_allowlist = None
    if args.base_allowlist is not None:
        base_allowlist = read_allowlist(args.base_allowlist)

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
