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
6. Run the narrowest relevant test first, then the affected package suite and required
   static/format/matrix checks.
7. Review the diff for duplicated Arrange blocks, copied fixture payloads, redundant assertions,
   over-generalized helpers, and lifecycle leaks.
8. Update the generated App test matrix through its script when App test files are added, moved,
   or removed. Never edit the generated matrix by hand.

## Project-specific notes

- Follow helper and harness implementations in the current repository; do not assume upstream
  template paths or copy examples from another project.
- Tests and CI must not access the real network.
- API endpoint tests follow the shared fixture/request/parse/failure contract in
  [packages/AGENTS.md](../../../packages/AGENTS.md).
- SDK selection, commands, golden provenance, and host-runner recovery follow root
  [AGENTS.md](../../../AGENTS.md) and the canonical testing guide.
