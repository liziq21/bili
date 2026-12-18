#!/usr/bin/env python3
"""Unit tests for tool/check_package_io_imports.py.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v
"""

from __future__ import annotations

import sys
import tempfile
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))

import check_package_io_imports as io_check  # noqa: E402


class _TempTree:
    """A throwaway `packages/` tree with the given relative Dart files."""

    def __init__(self, files: dict[str, str]) -> None:
        self._dir = tempfile.TemporaryDirectory()
        self.root = Path(self._dir.name)
        for name, text in files.items():
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(text, encoding='utf-8')

    def __enter__(self) -> Path:
        return self.root

    def __exit__(self, *_: object) -> None:
        self._dir.cleanup()


class LibraryFilesTest(unittest.TestCase):
    def test_finds_nested_platform_package_libraries(self):
        with _TempTree(
            {
                'bilibili/lib/a.dart': '',
                'bilibili/bpi/lib/src/b.dart': '',
            }
        ) as root:
            found = {
                path.relative_to(root).as_posix()
                for path in io_check.library_files(root)
            }
        self.assertEqual(found, {'bilibili/lib/a.dart', 'bilibili/bpi/lib/src/b.dart'})

    def test_skips_test_and_build_directories(self):
        with _TempTree(
            {
                'bilibili/lib/a.dart': '',
                'bilibili/test/b.dart': '',
                'bilibili/lib/build/c.dart': '',
            }
        ) as root:
            names = [path.name for path in io_check.library_files(root)]
        self.assertEqual(names, ['a.dart'])


class ImportsDartIoTest(unittest.TestCase):
    def test_plain_import(self):
        with _TempTree({'a.dart': "import 'dart:io';\n"}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_show_clause_and_double_quotes(self):
        with _TempTree({'a.dart': 'import "dart:io" show HttpHeaders;\n'}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_export_counts(self):
        with _TempTree({'a.dart': "export 'dart:io';\n"}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_other_core_libraries_are_fine(self):
        with _TempTree({'a.dart': "import 'dart:async';\nimport 'dart:convert';\n"}) as root:
            self.assertFalse(io_check.imports_dart_io(root / 'a.dart'))

    def test_comment_mention_is_not_an_import(self):
        with _TempTree({'a.dart': "// avoid import 'dart:io' here\n"}) as root:
            self.assertFalse(io_check.imports_dart_io(root / 'a.dart'))


class CheckTest(unittest.TestCase):
    def test_reports_unallowlisted_offender(self):
        with _TempTree({'bilibili/lib/a.dart': "import 'dart:io';\n"}) as root:
            problems = io_check.check(root, allowlist=[], root=root)
        self.assertEqual(len(problems), 1)
        self.assertIn('imports dart:io', problems[0])

    def test_allowlisted_offender_passes(self):
        with _TempTree({'bilibili/lib/a.dart': "import 'dart:io';\n"}) as root:
            problems = io_check.check(
                root, allowlist=['bilibili/lib/a.dart'], root=root
            )
        self.assertEqual(problems, [])

    def test_stale_allowlist_entry_fails(self):
        with _TempTree({'bilibili/lib/a.dart': "import 'dart:async';\n"}) as root:
            problems = io_check.check(
                root, allowlist=['bilibili/lib/a.dart'], root=root
            )
        self.assertEqual(len(problems), 1)
        self.assertIn('no longer imports dart:io', problems[0])


class AllowlistFileTest(unittest.TestCase):
    def test_comments_and_blank_lines_are_stripped(self):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'allowlist.txt'
            path.write_text(
                '# header\n\npackages/a/lib/x.dart  # reason\npackages/a/lib/y.dart\n',
                encoding='utf-8',
            )
            self.assertEqual(
                io_check.read_allowlist(path),
                ['packages/a/lib/x.dart', 'packages/a/lib/y.dart'],
            )

    def test_missing_allowlist_is_empty(self):
        missing = Path(tempfile.gettempdir()) / 'definitely-missing-allowlist.txt'
        self.assertEqual(io_check.read_allowlist(missing), [])


class RepositoryTest(unittest.TestCase):
    def test_checked_in_tree_passes(self):
        self.assertEqual(io_check.check(), [])


if __name__ == '__main__':
    unittest.main()
