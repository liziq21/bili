#!/usr/bin/env python3
"""Tests for the root-level symbol map scripts.

Run from the repo root:
    python3 -m unittest discover -s tool -p 'test_*.py' -v

The scripts used to resolve the repository through a hardcoded
``/workspace/bili``, which made them report "No Dart files changed" (exit 0)
from any other checkout. These tests run them from a throwaway repository to
keep that from coming back.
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
sys.path.insert(0, str(REPO_ROOT))

import clean_symbols  # noqa: E402


def _git(repo: Path, *args: str) -> None:
    subprocess.run(
        ["git", *args],
        cwd=repo,
        check=True,
        capture_output=True,
        text=True,
    )


def _commit(repo: Path, message: str) -> None:
    _git(repo, "add", "-A")
    _git(repo, "commit", "-q", "-m", message)


class CheckSymbolMapTest(unittest.TestCase):
    """check_symbol_map.py must inspect the checkout it lives in."""

    def setUp(self) -> None:
        self._tmp = tempfile.TemporaryDirectory()
        self.addCleanup(self._tmp.cleanup)
        self.repo = Path(self._tmp.name)
        _git(self.repo, "init", "-q", "-b", "main")
        _git(self.repo, "config", "user.email", "test@example.com")
        _git(self.repo, "config", "user.name", "test")
        shutil.copy(REPO_ROOT / "check_symbol_map.py", self.repo)
        (self.repo / "lib").mkdir()
        (self.repo / "lib" / "indexed.dart").write_text('class Indexed {}\n')
        self._write_index({"Indexed": ["lib/indexed.dart"]})
        _commit(self.repo, "base")

    def _write_index(self, symbols: dict[str, list[str]]) -> None:
        index = {
            name: [{"file": path, "type": "definition.class", "line": 1, "col": 0}]
            for name, paths in symbols.items()
            for path in paths
        }
        (self.repo / "symbol_index.json").write_text(
            json.dumps(
                {"generated_at": "2026-01-01T00:00:00Z", "total_symbols": len(index), "index": index}
            )
        )

    def _run(self, *args: str) -> subprocess.CompletedProcess[str]:
        return subprocess.run(
            [sys.executable, "check_symbol_map.py", "--base", "main", *args],
            cwd=self.repo,
            capture_output=True,
            text=True,
        )

    def test_reports_a_changed_file_the_index_misses(self) -> None:
        # given a branch that adds a Dart file the committed index does not list
        _git(self.repo, "checkout", "-q", "-b", "work")
        (self.repo / "lib" / "added.dart").write_text('class Added {}\n')
        _commit(self.repo, "add a file")

        # when the check runs from this checkout
        result = self._run()

        # then the missing file fails the check
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("lib/added.dart", result.stdout)

    def test_passes_when_the_index_covers_the_change(self) -> None:
        # given a branch that only touches a file the index already lists
        _git(self.repo, "checkout", "-q", "-b", "work")
        (self.repo / "lib" / "indexed.dart").write_text('class Indexed {\n  int x = 1;\n}\n')
        _commit(self.repo, "edit an indexed file")

        # when the check runs
        result = self._run()

        # then it reports success instead of an empty diff
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("Symbol map is up to date", result.stdout)

    def test_reports_no_changes_on_the_base_commit(self) -> None:
        result = self._run()

        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("No Dart files changed", result.stdout)

    def _stub_pipeline(self, extract_exit_code: int = 0) -> None:
        (self.repo / "extract_symbols.py").write_text(
            "import json, sys\n"
            "print(json.dumps({'generated_at': 'fresh', 'symbols': []}))\n"
            f"sys.exit({extract_exit_code})\n"
        )
        (self.repo / "clean_symbols.py").write_text(
            "import json, pathlib\n"
            "raw = json.loads(pathlib.Path('symbol_map.json').read_text())\n"
            "pathlib.Path('symbol_index.json').write_text(\n"
            "    json.dumps({'cleaned': raw['generated_at']})\n"
            ")\n"
        )

    def test_update_feeds_the_extractor_output_to_the_cleaner(self) -> None:
        # given a changed file the index misses and a working pipeline
        _git(self.repo, "checkout", "-q", "-b", "work")
        (self.repo / "lib" / "added.dart").write_text('class Added {}\n')
        _commit(self.repo, "add a file")
        self._stub_pipeline()

        # when the check regenerates the map
        result = self._run("--update")

        # then the extractor's stdout reached the cleaner instead of being lost
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        written = json.loads((self.repo / "symbol_map.json").read_text())
        self.assertEqual(written["generated_at"], "fresh")
        cleaned = json.loads((self.repo / "symbol_index.json").read_text())
        self.assertEqual(cleaned["cleaned"], "fresh")

    def test_update_reports_a_failed_extractor(self) -> None:
        # given a changed file the index misses and a broken extractor
        _git(self.repo, "checkout", "-q", "-b", "work")
        (self.repo / "lib" / "added.dart").write_text('class Added {}\n')
        _commit(self.repo, "add a file")
        self._stub_pipeline(extract_exit_code=1)

        # when the check regenerates the map
        result = self._run("--update")

        # then the failure surfaces instead of a silent success
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("extract_symbols.py failed", result.stderr)
        self.assertFalse((self.repo / "symbol_map.json").exists())


class CleanSymbolsTest(unittest.TestCase):
    """Generated artifacts must not carry a checkout-specific path."""

    def test_file_paths_are_relative_to_the_checkout(self) -> None:
        raw = {
            "generated_at": "2026-01-01T00:00:00Z",
            "symbols": [
                {
                    "file": str(REPO_ROOT / "app" / "lib" / "main.dart"),
                    "definitions": [
                        {"type": "definition.class", "name": "App", "line": 3, "col": 6}
                    ],
                    "references": [],
                }
            ],
        }

        cleaned = clean_symbols.clean_symbols(raw)
        index = clean_symbols.build_index(cleaned)

        self.assertEqual(cleaned["symbols"][0]["file"], "app/lib/main.dart")
        self.assertEqual(index["App"][0]["file"], "app/lib/main.dart")


if __name__ == "__main__":
    unittest.main()
