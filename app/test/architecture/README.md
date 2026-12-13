# Feature dependency guard

`feature_dependency_test.dart` turns the Feature boundary from a documentation
rule into a CI check.

## Rules

- A file under `app/lib/feature/<name>/` may import another Feature only
  through that Feature's public API barrel:
  `app/lib/feature/<other>/<other>.dart`.
- Any other cross-Feature import is an internal dependency. It must be listed
  in `feature_dependency_allowlist.txt` with a reason, a tracking issue, and an
  expiry no later than 90 days out.
- Same-Feature imports are always allowed.
- Feature-level cycles are detected with strongly connected components. A known
  cycle must be listed in `feature_cycle_allowlist.txt`; the key is the sorted
  set of Features in the component. A new cycle, or a new Feature joining an
  existing cycle, fails until it is reviewed.

## Exceptions

Both allowlists use the same expiry and tracking rules. An entry that no longer
matches an import or cycle fails the test, so fixing a dependency also requires
removing its exception. Current exceptions are tracked by #962.

## Running

```bash
cd app
flutter test test/architecture/feature_dependency_test.dart
```

The test is registered in the `contract` category in `tool/test_matrix.py`, so
the existing CI test matrix runs it with the other structural guardrails.
