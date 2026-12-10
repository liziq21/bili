# Postmortems

[`docs/runbook.md`](../runbook.md) answers **how to recover**. These files answer
**why it happened and what changes so it does not happen again**. Both are needed:
a runbook that is written during an incident captures what worked that day, and it
is rarely consulted before the next one.

The template is [`postmortem-template.md`](postmortem-template.md), adapted from
Flutter's [`docs/postmortems/postmortem-template.md`](https://github.com/flutter/flutter/blob/master/docs/postmortems/postmortem-template.md).
Flutter's version is a good fit because its action items are already split into
Prevention / Detection / Mitigation / Process, which is the part most postmortems
drop and the part that makes the next incident cheaper.

## When to write one

Write a postmortem when any of these held:

- Something reached `main` that should not have.
- A CI gate did not hold, or a rule and a workflow turned out to contradict each other.
- An agent, a bot, or a person pushed a commit that had to be reverted.
- The recovery depended on judgement that the runbook did not cover.
- The same class of problem has now happened twice. Write the first one next time.

Do not write one for a routine red build that the runbook handled directly.

## Rules

- **Causes without blame.** "The brief omitted that CI would be red", not "the agent
  ignored the brief". The second tells a reader nothing and points at nothing to fix.
- **Every action item has an owner and a link.** An item with no issue is a wish.
- **Every timeline entry has evidence** — a commit SHA, a PR, a run ID. Not "around 3pm".
- **One incident per file**, named `YYYY-MM-DD-short-slug.md`.
- **Track every open item.** A postmortem must show an owner and a link for each
  action; close completed items with evidence and keep unresolved items visible until
  their tracking issue or change is complete.

## Index

| Date | Incident | Component | Status |
|---|---|---|---|
| 2026-09-30 | [External agent blocked by main-only golden recording](2026-09-30-agent-golden-baseline-deadlock.md) ([#155](https://github.com/liziq21/bili/pull/155)) | agent dispatch / golden baselines | action items 1-6 closed; detection gate landed in [#587](https://github.com/liziq21/bili/pull/587); fail-open fallback fixed in [#594](https://github.com/liziq21/bili/pull/594); baseline PR paths narrowed to `app/test/golden/goldens/ci/*.png` in [#727](https://github.com/liziq21/bili/pull/727) |