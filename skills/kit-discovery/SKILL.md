---
name: kit-discovery
description: "Architecture Discovery for a new product, library or large feature before any code or repository exists. Use when asked to analyse a concept, compare approaches, or prepare a decision brief and Gate 0 questions."
---

# Architecture Discovery

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

Output is a decision brief, not code. No repository, package, branch, worktree or prototype until the owner approves Gate 0.

Keep local notes under the path printed by `kit task-dir <task-id> <project-root>`. Use the actual project folder, never its parent. If the folder does not exist yet, keep the brief in the conversation until a project path exists. Do not create a repository for notes. If the command is unavailable, follow the Task folder section of `kit-implement`.

## Steps

1. Read the source documents fully. Quote section numbers when you cite them.
2. Clarify intent with the owner through `kit-clarify` rounds (numbered questions, a recommended answer for each, at most 2 rounds) wherever the sources leave intent or priorities open. Only answered questions become `approved` requirements; unanswered ones become Gate 0 rows, not assumptions.
3. Requirements table: `approved` / `open` / `out of scope`, each with its source.
4. Conflicts: list criteria that pull against each other; propose 2-3 explicit policies for each, with a concrete example where they disagree. Do not pick a winner silently.
5. Scenarios: a small set of concrete inputs with the expected outcome, or the question the owner must answer for it.
6. Contract sketch: minimal candidate API, inputs, outputs, error and edge behaviour, invariants that tests could check.
7. Independent views (optional, by budget; at most 2 helpers, see `kit-roles`):
   - Researcher: prior art, algorithms, primary sources, complexity, where the niche is not free.
   - Critic (a different model family than the lead): contradictions, edge cases, counterexamples, blocking questions. Give it the sources, not your conclusions.
   Start each as a read-only helper: the tool's own subagent when you want to steer it, or another model through its own CLI (`kit-roles`). Discovery stays read-only.
8. Synthesis: merge independent findings; mark where they disagree.
9. Project rules, before any code: the parts of the project and which depends on which, the rule profiles that fit each part (the kit's `profiles/`), the stack where a profile gives a default and a condition, and each place this project departs from a profile, with the reason. After Gate 0 and the owner's approval of the repository, `kit vendor --profile` places the rules and these decisions fill `docs/architecture.md`, before the first line of code.
10. Gate 0 table and stop.

## Gate 0 table

| Decision | Options | Recommendation | Owner answer |
|---|---|---|---|

Typical rows: objective and its priority order, product rules for edge cases, infeasible input policy, inputs and units, outputs and tie-breaks, numeric model, measurement and environment, OSS (name, licence, owner), first release scope, rule profiles and the departures from them, assignments (who writes and who reviews each kind of work, `kit-roles`).

The work breakdown that follows the gate carries the approved assignments table.
