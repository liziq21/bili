# External Agent Dispatch

Before assigning work to an external coding agent:

1. Read [postmortems index](postmortems/README.md) and the workflows relevant to the task. Historical incidents may define constraints that are not obvious from the Issue.
2. Check the task brief against the executable workflows. Every brief must state the expected CI outcome and the approved recovery path for **each generated-artifact gate** that applies (including generated source, Golden baselines, and release artifacts); every required check and artifact must have a compliant path, and the intersection between the brief and available CI behavior must be satisfiable.
3. For Golden work, state explicitly that CI may remain red until the generated baseline is produced, identify the approved baseline workflow, and list the workflow constraints the agent must preserve.
4. State the expected PR title prefix/category, required validation, and what must not be bypassed.
5. If the task cannot be completed through a compliant CI path, stop and escalate to the maintainer rather than inventing a bypass or weakening a gate.
6. Enforce the one-Issue-one-delivery-PR rule from [CONTRIBUTING.md §Issue 与交付 PR](../CONTRIBUTING.md#issue-与交付-pr): the brief must name exactly one implementation Issue and reserve closing keywords (`Closes #N`, `Fixes #N`, `Resolves #N`) for full delivery; parent or dependency Issues use `Refs #N`.

The [Issue → PR agent prompt](../.agents/audits/issue-to-pr-agent-prompt.md) defines the execution workflow. This document defines the pre-dispatch safety gate; it does not replace repository architecture, testing, or contribution rules.
