---
name: testing
description: >
  Use when adding, modifying, reviewing, or refactoring Dart unit tests, Flutter widget tests,
  golden tests, fixtures, fakes, mocks, or test helpers in bili. Binding test-quality and
  deduplication rules live in docs/testing-guidelines.md.
allowed-tools: Read Glob Grep mcp__very-good-cli__test
argument-hint: [file-or-directory]
---

# bili Testing Skill

This Skill is an execution entry point, not a second source of truth. **Before changing tests,
read [docs/testing-guidelines.md](../../../docs/testing-guidelines.md)** and follow its binding
rules for test boundaries, duplication control, fixture reuse, isolation, Flutter harnesses,
lifecycle, classification, and verification.

## Workflow

1. Inspect target production code and callers to identify the behavior contract.
2. Search adjacent tests and existing test support before writing setup, fake/mock, fixture,
   pump wrapper, or assertions.
3. Choose the narrowest test type that proves the behavior. Do not add tests merely to increase
   test count or duplicate an existing assertion.
4. Keep important inputs and expected outcomes visible at the call site. Extract shared support
   only when multiple real consumers share stable semantics.
5. Keep tests independently controllable; never share mutable test instances.
6. Invoke the test runner with the narrowest target file/directory and an explicit finite
   `timeout_seconds`; do not default to an unscoped repository-wide run. If the runner does not
   support a timeout parameter, enforce a command-level timeout. Then run the affected package
   suite from that package's directory.
7. Run applicable static analysis, formatting, and matrix checks through the repository's
   available shell/CI workflow; this Skill's declared tools do not themselves provide those
   checks, so delegate them to the host agent when unavailable.
8. Review the diff for duplicated Arrange blocks, copied fixture payloads, redundant assertions,
   over-generalized helpers, and lifecycle leaks.
9. When any `*_test.dart` file is added, moved, or removed under `app/test`, update the App-only
   `TEST_MATRIX` classification mapping in the repository-root `tool/test_matrix.py` according to
   the test's actual behavior. Package tests are discovered and executed by `flutter_plugin_tools`
   and must not be added to this App matrix; follow the Package test policy in
   [docs/testing-guidelines.md §8](../../../docs/testing-guidelines.md#8-组织分类与执行).
   Before editing that mapping or running the matrix script, locate the repository root with `git rev-parse --show-toplevel`
   and execute the commands from that directory (for example:
   `cd "$(git rev-parse --show-toplevel)" && python3 tool/test_matrix.py --report && python3 tool/test_matrix.py --check`).
   Never edit generated matrix output by hand.

## Project-specific notes

- Follow helper and harness implementations in the current repository; do not assume upstream
  template paths or copy examples from another project.
- Tests and CI must not access the real network.
- API endpoint tests follow the shared fixture/request/parse/failure contract in
  [packages/AGENTS.md](../../../packages/AGENTS.md).
- SDK selection, commands, golden provenance, and host-runner recovery follow
  [docs/testing-guidelines.md](../../../docs/testing-guidelines.md) and the relevant package
  [AGENTS.md](../../../AGENTS.md).
