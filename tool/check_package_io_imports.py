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

# `import`/`export` keywords and the `if (` of a configuration URI test.
_DIRECTIVE = re.compile(r'\b(?:import|export)\b')
_IF = re.compile(r'\bif\s*\(')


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
            self.literals.append((index, self._literal(index, end)))
            return self._blank(index, end)
        return index + 1

    def _literal(self, start: int, end: int) -> str:
        """The value of the string literal at `start`, escapes decoded."""
        delimiter = self._delimiter(start)
        body = self.source[start + len(delimiter) : end - len(delimiter)]
        return body if self._is_raw(start) else _unescape(body)

    def _is_raw(self, start: int) -> bool:
        return start > 0 and self.source[start - 1] in 'rR'

    def _delimiter(self, start: int) -> str:
        quote = self.source[start]
        return quote * 3 if self.source.startswith(quote * 3, start) else quote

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
        raw = self._is_raw(start)
        delimiter = self._delimiter(start)
        index = start + len(delimiter)
        while index < self.length:
            if not raw and self.source[index] == '\\':
                index += 2
            elif self.source.startswith(delimiter, index):
                return index + len(delimiter)
            elif not raw and self.source.startswith('${', index):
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


_SIMPLE_ESCAPES = {
    'n': '\n',
    'r': '\r',
    't': '\t',
    'b': '\b',
    'f': '\f',
    'v': '\v',
    '\\': '\\',
    "'": "'",
    '"': '"',
    '$': '$',
}


def _unescape(body: str) -> str:
    """Decode Dart escapes, so `'\\u0064art:io'` compares as `dart:io`."""
    out = []
    index = 0
    while index < len(body):
        char = body[index]
        if char != '\\' or index + 1 >= len(body):
            out.append(char)
            index += 1
        elif body[index + 1] in _SIMPLE_ESCAPES:
            out.append(_SIMPLE_ESCAPES[body[index + 1]])
            index += 2
        else:
            decoded, index = _decode_escape(body, index)
            out.append(decoded)
    return ''.join(out)


def _decode_escape(body: str, index: int) -> tuple[str, int]:
    """`\\xNN`, `\\uNNNN` and `\\u{...}`; anything else keeps its character."""
    marker = body[index + 1]
    try:
        if marker == 'x':
            return chr(int(body[index + 2 : index + 4], 16)), index + 4
        if marker == 'u' and body.startswith('{', index + 2):
            close = body.index('}', index + 3)
            return chr(int(body[index + 3 : close], 16)), close + 1
        if marker == 'u':
            return chr(int(body[index + 2 : index + 6], 16)), index + 6
    except ValueError:
        return body[index], index + 1
    return marker, index + 2


def dart_io_directives(source: str) -> list[int]:
    """Offsets of directives that can select `dart:io` without it existing.

    A `dart:io` URI whose test is `dart.library.io` (or its string form
    `dart.library.io == 'true'`) is skipped: that branch is never selected on
    Web, which is the supported way to keep platform code out of the Web build.
    """
    scanner = _Scanner(source)
    blanked = scanner.text
    offences = []
    for keyword in _DIRECTIVE.finditer(blanked):
        end = _directive_end(blanked, keyword.end())
        uris, tests = _parse_directive(
            blanked, scanner.literals, keyword.end(), end
        )
        if any(_selects_dart_io(uri, guard) for uri, guard in _guarded(uris, tests)):
            offences.append(keyword.start())
    return offences


def _directive_end(blanked: str, start: int) -> int:
    end = blanked.find(';', start)
    return len(blanked) if end < 0 else end


def _parse_directive(
    blanked: str, literals: list[tuple[int, str]], start: int, end: int
) -> tuple[list[str], list[tuple[str, str | None]]]:
    """The directive's URIs, and the `if (...)` test that selects each extra one.

    A test may compare against a string (`X == 'true'`), so the literals inside
    the parentheses are tests, not URIs.
    """
    spans = _test_spans(blanked, start, end)
    tests = [_test(blanked, literals, span) for span in spans]
    uris = [
        value
        for offset, value in literals
        if start <= offset < end and not _inside(offset, spans)
    ]
    return uris, tests


def _test_spans(blanked: str, start: int, end: int) -> list[tuple[int, int]]:
    spans = []
    for match in _IF.finditer(blanked, start, end):
        open_paren = match.end() - 1
        close = blanked.find(')', open_paren)
        if close < 0:
            break
        spans.append((open_paren, close))
    return spans


def _inside(offset: int, spans: list[tuple[int, int]]) -> bool:
    return any(open_paren < offset < close for open_paren, close in spans)


def _test(
    blanked: str, literals: list[tuple[int, str]], span: tuple[int, int]
) -> tuple[str, str | None]:
    """`(identifier, value)` of one `if (...)`; `value` is the `==` string."""
    open_paren, close = span
    identifier = blanked[open_paren + 1 : close].split('==')[0].strip()
    values = [
        value for offset, value in literals if open_paren < offset < close
    ]
    return identifier, values[0] if values else None


def _guarded(
    uris: list[str], tests: list[tuple[str, str | None]]
) -> list[tuple[str, tuple[str, str | None] | None]]:
    """Each URI with the test that selects it; the default URI has none."""
    guards: list[tuple[str, str | None] | None] = [None, *tests]
    return [
        (uri, guards[index] if index < len(guards) else None)
        for index, uri in enumerate(uris)
    ]


def _selects_dart_io(uri: str, guard: tuple[str, str | None] | None) -> bool:
    """Whether this URI is `dart:io` and can be picked off an io platform."""
    if uri != 'dart:io':
        return False
    if guard is None:
        return True
    identifier, value = guard
    return identifier != _IO_CONDITION or value not in (None, 'true')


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
