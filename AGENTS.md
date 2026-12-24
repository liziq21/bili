# Bili App — Project Map and Rule Index

This repository is a Flutter workspace. The application lives in `app/`; reusable Dart packages live in `packages/`.

## Project structure

- `app/`: Flutter application, features, UI, repositories, persistence and composition root.
- `packages/data`: source-neutral capability contracts and canonical models.
- `packages/model`: shared lower-level models.
- `packages/bilibili`, `packages/youtube`: platform adapters and source-owned localization.
- `packages/bilibili/bpi`, `packages/youtube/ypi`: pure-Dart API clients and DTOs.
- `packages/components/`: reserved directory; not a workspace package unless it gains a `pubspec.yaml`.

## Read the owning specification

This file is an index, not a second copy of every rule. Read the documents that own the area you are changing.

| Task | Authoritative entry point |
|---|---|
| Repository-wide architecture, dependency direction, source ownership, stable IDs and localization boundaries | [Architecture principles](docs/architecture-principles.md) |
| Product scope and read-only client constraints | [Product boundary](docs/product-boundary.md) |
| Product stages and user journeys | [Product roadmap](docs/product-roadmap.md) |
| Make or claim a performance improvement | [Performance baseline](docs/performance-baseline.md) and [performance audit prompt](.agents/audits/performance-prompt.md) |
| Evaluate or integrate aggregate search | [ADR-0004: aggregate search consumer](docs/adr/0004-aggregate-search-consumer.md) |
| Implement source localization migration (#997–#1000) | [Source localization migration](docs/source-localization-migration.md) |
| App-wide Flutter, persistence, DI and repository rules | [App guidelines](app/AGENTS.md) |
| `app/lib` module responsibilities and dependency boundaries | [App source architecture](app/lib/AGENTS.md) |
| Package classification, Data contracts and API package rules | [Package guidelines](packages/AGENTS.md) |
| Source directory, capability injection, scopes and lifecycle | [Source injection contract](app/docs/source-injection.md) |
| Shared UI admission and dependency boundaries | [Shared UI boundaries](app/docs/ui-boundaries.md) |
| Design tokens, themes, colors and icon policy | [Design system](app/docs/design-system.md) |
| Test quality, fixtures, fakes, widget harnesses, lifecycle and test matrix | [Testing guidelines](docs/testing-guidelines.md) |
| Contribution steps and PR workflow | [Contributing](CONTRIBUTING.md) |
| Release versioning, signing and artifact rules | [Release guide](docs/release.md) |
| CI workflow topology and check semantics | [CI workflow map](docs/ci-workflow-map.md) |
| Incident recovery and exceptional workflows | [Runbook](docs/runbook.md) |
| AI Issue → PR execution workflow | [Issue-to-PR agent prompt](.agents/audits/issue-to-pr-agent-prompt.md) |
| GitHub Issue triage and evidence requirements | [Issue triage prompt](.agents/audits/issue-triage-prompt.md) and [triage validation record](docs/issue-triage-validation.md) |
| Architecture decision history | [ADRs](docs/adr/) |

### Rule ownership and conflict resolution

- The most specific applicable `AGENTS.md` governs its directory. A narrower rule may refine a broader rule but must not silently contradict it.
- Executable configuration is authoritative for actual tool behavior: `.fvmrc`, `pubspec.yaml`, `analysis_options.yaml`, package manifests and `.github/workflows/`.
- When documentation conflicts with executable configuration, verify the intended behavior and fix the stale side in the same change; do not guess.
- Architecture principles own long-lived module and source boundaries. ADRs preserve decision context. Local `AGENTS.md` files own their layer-specific rules. Skills and prompts are execution entry points and should link to the owning specification rather than copy it.
- Issues and pull requests live natively in GitHub; there is no external tracker to sync. **One implementation Issue = one delivery PR**: close the Issue only after that PR merges with every acceptance item complete, and split multi-stage work into separate Issues before opening any PR. The authoritative rule and copy-paste `Closes` / `Refs` examples are in [`CONTRIBUTING.md`](CONTRIBUTING.md#issue-与交付-pr); do not restate them here.
- README files, learning journeys, journals and postmortems provide context/history; they must link to the owning rule instead of creating a competing rule.
- Before changing a workflow or Golden baseline, update the relevant reference in [postmortems index](docs/postmortems/README.md).

## Repository-wide hard constraints

- Do not hand-edit generated output. Change its source and run the generator required by the owning package.
- Use `material_ui` rather than `flutter/material.dart` or `flutter/cupertino.dart`; follow the [design system](app/docs/design-system.md).
- App-owned user-facing copy belongs in App localization resources; source-owned labels and feed titles remain owned by their source package and existing resolvers.
- Do not introduce dependencies that reverse the documented package/layer direction. Consult the owning architecture document before adding cross-layer abstractions.
- Verify SDK, formatting and analyzer commands against the repository's pinned SDK and executable configuration; see the [development guide](docs/development-guide.md).
- Golden screenshots use the repository's recorded font and CI baseline workflow; see [Golden screenshot policy](docs/development-guide.md#golden-screenshots) and [runbook](docs/runbook.md).

## Quick workflow references

- [Development guide](docs/development-guide.md): commit conventions, generated files, SDK, analyzer, formatting, localization, Dart syntax and Golden rules.
- [Release guide](docs/release.md): version source, build number, signing and release artifacts.
- [CI workflow map](docs/ci-workflow-map.md): workflow entry points, check names and security boundaries.
- [External agent dispatch](docs/agent-dispatch.md): verify that a task brief has a compliant CI path before dispatch.

## Tests

Read [testing guidelines](docs/testing-guidelines.md) before adding or changing tests. The testing Skill is an execution workflow, not a separate source of policy.
