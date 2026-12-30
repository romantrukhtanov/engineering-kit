---
name: kit-discovery
description: "Architecture Discovery for a new product, library or large feature before any code or repository exists. Use when asked to analyse a concept, compare approaches, or prepare a decision brief and Gate 0 questions."
---

# Architecture Discovery

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

Output is a decision brief, not code. No repository, package, branch, worktree or prototype until the owner approves Gate 0.

Keep the brief in chat until the project folder exists. For large tasks, the lead carries decisions forward in one `task.md` as described in `kit-implement`. Keep full reports only on request.

## Steps

1. Read the source documents fully. Quote section numbers when you cite them.
2. Use `kit-clarify` in Deep by default. Honor the owner’s choice of depth. Clarify independent decisions together and revisit dependencies as answers arrive. Only answered questions become approved requirements. Put unresolved choices in the Gate 0 table.
3. Requirements table: `approved` / `open` / `out of scope`, each with its source.
4. Conflicts: list criteria that pull against each other; propose 2-3 explicit policies for each, with a concrete example where they disagree. Do not pick a winner silently.
5. Scenarios: a small set of concrete inputs with the expected outcome, or the question the owner must answer for it.
6. Contract sketch: minimal candidate API, inputs, outputs, error and edge behaviour, invariants that tests could check.
7. Independent views (optional, by budget; at most 2 helpers, see `kit-roles`):
   - Researcher: prior art, algorithms, primary sources, complexity, where the niche is not free.
   - Critic (a different model family than the lead): contradictions, edge cases, counterexamples, blocking questions. Give it the sources, not your conclusions.
   Start each as a read-only helper: the tool's own subagent when you want to steer it, or another model through its own CLI (`kit-roles`). Discovery stays read-only.
8. Synthesis: merge independent findings; mark where they disagree.
9. Project rules, before any code: the parts of the project and which depends on which, the rule profiles that fit each part (the kit's `profiles/`), the stack where a profile gives a default and a condition, and each place this project departs from a profile, with the reason. After Gate 0 and the owner's approval of the repository, use `kit init --profile <name>` for each selected profile in one call. For documentation work, follow the project setup guide to adapt instructions to actual packages, tests and CI. Only use `--guides` for explicitly requested drafts. Keep project guidance authoritative over coding defaults. Keep personal profiles, installation paths and agent setup out of project files. Reserve `kit vendor` for explicitly requested standalone copies.
10. Present the decision brief and Gate 0 table together. Ask for approval once and stop. This is the Deep confirmation. Carry the approved decisions into planning without repeating the interview.

## Gate 0 table

| Decision | Options | Recommendation | Owner answer |
|---|---|---|---|

Typical rows: objective and its priority order, product rules for edge cases, infeasible input policy, inputs and units, outputs and tie-breaks, numeric model, measurement and environment, OSS (name, licence, owner), first release scope, rule profiles and the departures from them, assignments (who writes and who reviews each kind of work, `kit-roles`).

The work breakdown that follows the gate carries the approved assignments table.
