#!/usr/bin/env python3
"""Tests for the root-level symbol extractor.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v

The extractor needs the grammar and runtime (``pip install tree-sitter
tree-sitter-dart``), which the Tool Tests job does not install, so this file
skips there instead of adding a dependency to a standard-library-only job.
"""

from __future__ import annotations

import json
import shutil
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent.parent

try:
    import tree_sitter  # noqa: F401
    import tree_sitter_dart  # noqa: F401
except ImportError:
    HAVE_GRAMMAR = False
else:
    HAVE_GRAMMAR = True


@unittest.skipUnless(
    HAVE_GRAMMAR, "needs pip install tree-sitter tree-sitter-dart"
)
class ExtractSymbolsTest(unittest.TestCase):
    """The extractor must report checkout-relative paths and real names."""

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.repo = Path(self._tmp.name)
        shutil.copy(REPO_ROOT / "extract_symbols.py", self.repo)
        (self.repo / "app" / "lib").mkdir(parents=True)

    def _extract(self, source: str) -> dict:
        (self.repo / "app" / "lib" / "sample.dart").write_text(source, encoding="utf-8")
        result = subprocess.run(
            [sys.executable, "extract_symbols.py"],
            cwd=self.repo,
            capture_output=True,
            text=True,
        )
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_names_survive_a_multibyte_comment(self) -> None:
        # given a file whose comment is multibyte, so byte offsets run ahead of
        # character offsets
        map_ = self._extract(
            "// 弹幕帧上限：中文注释会移动后续字符的下标\n"
            "class Decoder {}\n"
            "\n"
            "void helper() {}\n"
        )

        # then the extracted names are the declarations, not shifted slices
        names = {d["name"] for d in map_["symbols"][0]["definitions"]}
        self.assertIn("Decoder", names)
        self.assertIn("helper", names)

    def test_paths_are_relative_to_the_checkout(self) -> None:
        map_ = self._extract("class Decoder {}\n")

        self.assertEqual(map_["symbols"][0]["file"], "app/lib/sample.dart")


if __name__ == "__main__":
    unittest.main()
