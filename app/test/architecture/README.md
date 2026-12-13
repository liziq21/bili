# Feature dependency guard

`feature_dependency_test.dart` turns the Feature boundary from a documentation
rule into a CI check.

## Rules

- A file under `app/lib/feature/<name>/` may import, export, or `part` another
  Feature only through that Feature's public API barrel:
  `app/lib/feature/<other>/<other>.dart`.
- Any other cross-Feature directive is an internal dependency. It must be
  listed in `feature_dependency_allowlist.txt` with a reason, a tracking issue,
  and an expiry no later than 90 days out.
- Same-Feature imports are always allowed.
- Feature-level cycles are detected with strongly connected components. Every
  directed edge inside a known component must be listed in
  `feature_cycle_allowlist.txt` as `source -> target`. A new edge, or a new
  Feature joining an existing component, fails until it is reviewed.

## Exceptions

Both allowlists use the same expiry and tracking rules. Import entries are
`source_path | import_uri | expires | reason | tracking`; cycle entries are
`source -> target | expires | reason | tracking`. An entry that no longer
matches an import or cycle fails the test, so fixing a dependency also requires
removing its exception. Current exceptions are tracked by #962.

## Running

```bash
cd app
flutter test test/architecture/feature_dependency_test.dart
```

The test is registered in the `contract` category in `tool/test_matrix.py`, so
the existing CI test matrix runs it with the other structural guardrails.
