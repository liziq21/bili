# Feature dependency guard

`feature_dependency_test.dart` turns the Feature boundary from a documentation
rule into a CI check.

## Shared module rule

`shared_module_dependency_test.dart` covers the other side of the same
boundary. A module that several Features reuse, currently `app/lib/player/`,
may only import `lib/player/`, `lib/ui/`, `lib/design/`, `lib/l10n/`,
`lib/datastore/`, `lib/data/model/` and `lib/main.dart` from the app, and may
not import a platform source package (`package:bilibili`, `package:youtube`).
The Feature guard only scans `app/lib/feature/`, so a
`feature → shared → feature` edge would otherwise stay invisible.

## Raw capability rule

`raw_capability_access_test.dart` guards ADR-0003's effective-capability
boundary: Feature and shared UI code under `app/lib/feature/` and
`app/lib/ui/` must read `EffectiveSourceCapabilities`, not
`MediaSource.capabilities`. A file that only enumerates source metadata can be
allowlisted inside the test with a reason; a stale allowlist entry fails.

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
flutter test test/architecture/
```

All guards are registered in the `contract` category in `tool/test_matrix.py` for the repository's classification inventory. Whenever the CI scope adapter selects App tests, the complete App suite runs and executes these guardrails.
