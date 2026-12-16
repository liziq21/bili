#!/usr/bin/env python3
"""Verify the symbol map covers the Dart files changed against a base ref.

Run this locally after touching a file the extractor indexes:

  python3 check_symbol_map.py --base origin/main

The script checks if the committed symbol_index.json covers all Dart files
changed in the current branch vs base. If not, fails with exit code 1.

To update the symbol map:
  python3 extract_symbols.py && python3 clean_symbols.py
  git add symbol_index.json symbol_map_clean.json
"""

import sys
import json
import re
import subprocess
import argparse
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent
SYMBOL_INDEX = REPO_ROOT / "symbol_index.json"

# `--end-of-options` already stops git from reading the value as an option; this
# additionally keeps out whitespace, control characters, revision ranges, and
# shell metacharacters without narrowing the set of valid ref names.
_UNSAFE_REF = re.compile(r"[\s\x00-\x1f\x7f$`;|&<>]")


def is_safe_ref(ref: str) -> bool:
    """Whether `ref` is a revision that cannot be read as an option or a range."""
    return (
        bool(ref)
        and not ref.startswith("-")
        and ".." not in ref
        and not ref.endswith(".lock")
        and not _UNSAFE_REF.search(ref)
    )


def get_changed_files(base: str) -> list[str]:
    """Get list of changed Dart files in current branch vs base.
    
    Shows files that differ in HEAD compared to base (what a PR would introduce).
    """
    try:
        # Use merge-base to find common ancestor, then diff from there to HEAD
        # This works correctly whether HEAD is ahead or behind base
        merge_base = subprocess.run(
            ["git", "merge-base", "--end-of-options", base, "HEAD"],
            capture_output=True, text=True, cwd=REPO_ROOT
        ).stdout.strip()
        
        if not merge_base:
            # Fallback: direct diff (may show reverse if behind)
            result = subprocess.run(
                ["git", "diff", "--name-only", "--end-of-options", f"{base}..HEAD"],
                capture_output=True, text=True, cwd=REPO_ROOT
            )
        else:
            result = subprocess.run(
                ["git", "diff", "--name-only", "--end-of-options", f"{merge_base}..HEAD"],
                capture_output=True, text=True, cwd=REPO_ROOT
            )
        
        files = [f for f in result.stdout.strip().split("\n") if f and f.endswith(".dart")]
        return files
    except Exception as e:
        print(f"Error getting changed files: {e}", file=sys.stderr)
        return []


def check_symbol_map_freshness(changed_files: list[str]) -> tuple[bool, list[str]]:
    """Check if symbol map contains definitions for changed files."""
    if not SYMBOL_INDEX.exists():
        return False, ["Symbol index not found at " + str(SYMBOL_INDEX)]

    with SYMBOL_INDEX.open() as f:
        data = json.load(f)
    index = data["index"]

    # Collect all files that have definitions in the index
    indexed_files = set()
    for locations in index.values():
        for loc in locations:
            indexed_files.add(loc["file"])

    root_prefix = str(REPO_ROOT) + "/"
    missing = []
    for f in changed_files:
        rel = f.replace(root_prefix, "")
        if rel not in indexed_files:
            missing.append(rel)

    return len(missing) == 0, missing


def regenerate() -> int:
    """Rebuild the map: the extractor prints JSON, the cleaner reads that file."""
    extract = subprocess.run(
        [sys.executable, str(REPO_ROOT / "extract_symbols.py")],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
    )
    if extract.returncode != 0:
        print(f"✗ extract_symbols.py failed:\n{extract.stderr}", file=sys.stderr)
        return 1
    (REPO_ROOT / "symbol_map.json").write_text(extract.stdout, encoding="utf-8")

    clean = subprocess.run(
        [sys.executable, str(REPO_ROOT / "clean_symbols.py")],
        cwd=REPO_ROOT,
        capture_output=True,
        text=True,
    )
    if clean.returncode != 0:
        print(f"✗ clean_symbols.py failed:\n{clean.stderr}", file=sys.stderr)
        return 1

    print(clean.stdout, end="")
    print("Done. Re-run check to verify.")
    return 0


def main():
    parser = argparse.ArgumentParser(description="Check symbol map freshness")
    parser.add_argument("--base", default="origin/main", help="Base ref to compare against")
    parser.add_argument("--update", action="store_true", help="Regenerate symbol map if stale")
    args = parser.parse_args()

    if not is_safe_ref(args.base):
        print(f"Invalid base ref: {args.base!r}", file=sys.stderr)
        return 2

    changed = get_changed_files(args.base)
    if not changed:
        print("No Dart files changed")
        return 0

    print(f"Changed Dart files ({len(changed)}):")
    for f in changed:
        print(f"  {f}")

    ok, missing = check_symbol_map_freshness(changed)

    if ok:
        print("✓ Symbol map is up to date")
        return 0
    else:
        print(f"✗ Symbol map missing definitions for {len(missing)} changed file(s):")
        for f in missing:
            print(f"  {f}")
        if args.update:
            print("\nRegenerating symbol map...")
            return regenerate()
        else:
            print("\nTo update: python3 extract_symbols.py && python3 clean_symbols.py")
            print("Then commit symbol_index.json and symbol_map_clean.json")
            return 1


if __name__ == "__main__":
    sys.exit(main())