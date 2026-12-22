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
from unittest import mock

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


class ConditionalDirectiveTest(unittest.TestCase):
    """`dart:io` is only safe behind `if (dart.library.io)`."""

    def test_io_guarded_branch_is_not_an_import(self):
        source = "import 'stub.dart'\n    if (dart.library.io) 'dart:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertFalse(io_check.imports_dart_io(root / 'a.dart'))

    def test_default_io_uri_is_reported(self):
        source = "import 'dart:io' if (dart.library.js_interop) 'stub.dart';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_branch_guarded_by_another_condition_is_reported(self):
        source = "import 'stub.dart' if (dart.library.js_interop) 'dart:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_string_form_of_the_io_test_is_safe(self):
        source = "import 'stub.dart' if (dart.library.io == 'true') 'dart:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertFalse(io_check.imports_dart_io(root / 'a.dart'))

    def test_negated_string_form_is_reported(self):
        source = "import 'stub.dart' if (dart.library.io == 'false') 'dart:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_string_form_of_another_test_is_reported(self):
        source = (
            "import 'stub.dart'\n"
            "  if (dart.library.io) 'native.dart'\n"
            "  if (dart.library.js_interop == 'true') 'dart:io';\n"
        )
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_escaped_uri_is_reported(self):
        source = "import '\\u0064art:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_hex_escaped_uri_is_reported(self):
        source = "import '\\x64art:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_raw_string_escape_is_not_decoded(self):
        source = "import r'\\u0064art:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertFalse(io_check.imports_dart_io(root / 'a.dart'))

    def test_raw_string_does_not_swallow_the_next_import(self):
        source = "const s = r'${ \"not } interpolation';\nimport 'dart:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_branch_is_guarded_by_the_condition_before_it(self):
        source = (
            "import 'a.dart'\n"
            "  if (dart.library.io) 'b.dart'\n"
            "  if (dart.library.html) 'dart:io';\n"
        )
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))


class CommentAndStringTest(unittest.TestCase):
    """Only code counts: a directive quoted in prose or a fixture is not one."""

    def test_block_comment_is_not_an_import(self):
        source = "/*\nimport 'dart:io';\n*/\nimport 'dart:async';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertFalse(io_check.imports_dart_io(root / 'a.dart'))

    def test_nested_block_comment_is_not_an_import(self):
        source = "/* /* */\nimport 'dart:io';\n*/\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertFalse(io_check.imports_dart_io(root / 'a.dart'))

    def test_string_literal_is_not_an_import(self):
        source = "const snippet = \"import 'dart:io';\";\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertFalse(io_check.imports_dart_io(root / 'a.dart'))

    def test_line_comment_marker_inside_a_string_keeps_the_import(self):
        source = "const url = 'https://example.com/x';\nimport 'dart:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))

    def test_interpolation_with_nested_quotes_keeps_the_import(self):
        source = "const s = '${m['k']}';\nimport 'dart:io';\n"
        with _TempTree({'a.dart': source}) as root:
            self.assertTrue(io_check.imports_dart_io(root / 'a.dart'))


class AllowlistBaseTest(unittest.TestCase):
    """`--base-ref` keeps the allowlist from growing."""

    def test_added_entry_is_rejected(self):
        with _TempTree({'bilibili/lib/a.dart': "import 'dart:io';\n"}) as root:
            problems = io_check.check(
                root,
                allowlist=['bilibili/lib/a.dart'],
                root=root,
                base_allowlist=[],
            )
        self.assertEqual(len(problems), 1)
        self.assertIn('only shrink', problems[0])

    def test_unchanged_entry_passes(self):
        with _TempTree({'bilibili/lib/a.dart': "import 'dart:io';\n"}) as root:
            problems = io_check.check(
                root,
                allowlist=['bilibili/lib/a.dart'],
                root=root,
                base_allowlist=['bilibili/lib/a.dart'],
            )
        self.assertEqual(problems, [])

    def test_removed_entry_passes(self):
        with _TempTree({'bilibili/lib/a.dart': "import 'dart:async';\n"}) as root:
            problems = io_check.check(
                root,
                allowlist=[],
                root=root,
                base_allowlist=['bilibili/lib/a.dart'],
            )
        self.assertEqual(problems, [])

    def test_without_a_base_ref_additions_are_not_checked(self):
        with _TempTree({'bilibili/lib/a.dart': "import 'dart:io';\n"}) as root:
            problems = io_check.check(
                root, allowlist=['bilibili/lib/a.dart'], root=root
            )
        self.assertEqual(problems, [])


class BaseAllowlistFileTest(unittest.TestCase):
    """`--base-allowlist` keeps the allowlist from growing."""

    def test_entries_missing_from_the_base_file_are_rejected(self):
        with _TempTree({'bilibili/lib/a.dart': "import 'dart:io';\n"}) as root:
            base = root / 'base-allowlist.txt'
            base.write_text('# nothing on the base branch\n', encoding='utf-8')
            problems = io_check.check(
                root,
                allowlist=['bilibili/lib/a.dart'],
                root=root,
                base_allowlist=io_check.read_allowlist(base),
            )
        self.assertEqual(len(problems), 1)
        self.assertIn('only shrink', problems[0])

    def test_missing_base_file_reads_as_empty(self):
        missing = Path(tempfile.gettempdir()) / 'definitely-missing-base.txt'
        self.assertEqual(io_check.read_allowlist(missing), [])


class CommandLineTest(unittest.TestCase):
    def test_base_allowlist_flag_is_forwarded(self):
        with tempfile.TemporaryDirectory() as directory:
            base = Path(directory) / 'base-allowlist.txt'
            base.write_text('packages/a/lib/x.dart  # reason\n', encoding='utf-8')
            with mock.patch.object(io_check, 'check', return_value=[]) as check:
                code = io_check.main(
                    ['--check', '--base-allowlist', str(base)]
                )
        self.assertEqual(code, 0)
        self.assertEqual(
            check.call_args.kwargs['base_allowlist'], ['packages/a/lib/x.dart']
        )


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
