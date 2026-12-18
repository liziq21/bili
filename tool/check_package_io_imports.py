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

Remaining offenders live in `tool/package_io_imports_allowlist.txt`, one path
per line with the reason attached. The list is meant to shrink: an entry that no
longer needs `dart:io`, or no longer exists, fails the check so it is deleted in
the same change.

Usage:
  python3 tool/check_package_io_imports.py           # check every package
  python3 tool/check_package_io_imports.py --check   # same, CI spelling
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

# `import 'dart:io';`, `import "dart:io" show HttpHeaders;`, `export 'dart:io'`.
_DART_IO_DIRECTIVE = re.compile(
    r"""^\s*(?:import|export)\s+['"]dart:io['"]""",
    re.MULTILINE,
)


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


def imports_dart_io(path: Path) -> bool:
    return _DART_IO_DIRECTIVE.search(path.read_text(encoding='utf-8')) is not None


def read_allowlist(path: Path = ALLOWLIST_PATH) -> list[str]:
    """Allowlisted repo-relative paths, in file order, comments stripped."""
    if not path.is_file():
        return []
    entries = []
    for line in path.read_text(encoding='utf-8').splitlines():
        entry = line.split('#', 1)[0].strip()
        if entry:
            entries.append(entry)
    return entries


def check(
    packages_dir: Path = PACKAGES_DIR,
    allowlist: list[str] | None = None,
    root: Path = REPO_ROOT,
) -> list[str]:
    """Problems found, as human-readable lines; empty means the check passes."""
    allowed = set(read_allowlist() if allowlist is None else allowlist)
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
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        '--check',
        action='store_true',
        help='CI spelling; the check runs either way',
    )
    parser.parse_args(argv)

    problems = check()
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
