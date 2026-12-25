---
name: kit-experiment
description: "Bounded algorithm experiments and Autoloop-style improvement cycles with frozen fixtures, a deterministic evaluator and an evidence ledger. Use when comparing algorithm candidates, tuning a scoring policy, or running an iterate-measure-decide loop."
---

# Algorithm experiments (bounded Autoloop)

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

Inspired by Autoloop; not a dependency on GitHub Next Autoloop.

## Before the first iteration (owner approves)

- Hard invariants (must never break) vs soft score (to improve). Tie-breaks explicit.
- Frozen inputs: fixtures, seeds, holdout set; record their hash.
- One deterministic evaluator command that prints a JSON summary and exits non-zero on invariant failure.
- Budget: max iterations (default 5, never unbounded), max agents (at most 2 helpers, `kit-roles`), stop rules.
- Workspace: sequential candidates reuse one branch with one commit per candidate. Concurrent competing writers get separate worktrees only with approval (max 2).

## Iteration

1. Baseline: clean commit, evaluator run, store result.
2. One candidate change, small and explained.
3. Run the evaluator. Missing or failed evaluation is a failure, not a pass.
4. Accept only if invariants hold, the approved score improves by the agreed margin, and there is no unacceptable regression. Otherwise keep the evidence and revert the candidate in a reversible way (new commit or discarded branch, never `reset --hard` on owner work).
5. Append one ledger line.

Stop early on: no meaningful improvement for 2 iterations, infrastructure failure, quota trouble, a question for the owner.

## Ledger (`experiments/<id>/ledger.jsonl`, one object per iteration)

`{"iteration":1,"baseSha":"...","candidateSha":"...","fixturesHash":"...","scoreVersion":"...","command":"...","exitCode":0,"metrics":{},"decision":"accept|reject","reason":"...","model":"..."}`

Changes to fixtures, score or evaluator are a separate reviewed change, never mid-experiment. The owner picks the winning candidate before anything lands on the main branch.
