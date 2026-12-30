---
name: kit-clarify
description: "Choose Quick, Standard or Deep clarification. Use for open decisions before planning, new products and libraries, architecture and public API design, complex business rules, or an explicit request to stress-test an idea or plan. Use the grilling interview method when available."
---

# Clarify a task

Speak the owner's language. Explain decisions in plain words. Keep internal procedure names out of the conversation.

## Choose the depth

Honor the owner's explicit choice, including a change of mode mid-task. Otherwise use the first matching case:

- **Deep** for a new product or library, an architecture decision, public API design, complex business logic, or a request with several interdependent choices. Also use it when the owner asks for a design interview or a challenge to their thinking, including `grill-me` or `grilling`. A mention of an API or a question about the interview method alone does not trigger an interview.
- **Quick** for a small low-risk fix with clear behavior and no open owner decisions. Make the change, verify and self-check without a clarification round.
- **Standard** for other features and refactors. Ask only about unresolved choices, in at most two rounds. Skip questions entirely when the request is clear.

Depth controls the conversation only. Keep the risk classification, approvals, independent review and verification from `kit-risk-gate` and `kit-implement`. In Quick, skip the interview and ask only for blocking decisions and required approvals. If new information changes the scope, reassess depth without discarding earlier answers.

## Prepare a round

Read the request, earlier decisions, code, tests and docs first. Look up facts yourself. Decide reversible implementation details and state material assumptions. Ask the owner about product behavior, public contracts, data, dependencies, cost and external actions. Ask about end-to-end coverage only when the project and requirements leave a real choice.

Group independent decisions in one numbered round. Include a recommendation, the reason and the main trade-off for each question. Phrase each so that “yes” accepts the recommendation. Wait for answers before asking dependent questions. Carry partial answers forward. Reopen a decision only if new evidence changes it and explain why.

After two Standard rounds, proceed on stated assumptions only for reversible details. List unresolved owner decisions and pause affected work. Silence never grants approval. If the decisions turn out to depend on each other, continue in Deep unless the owner chose a different depth.

## Deep interview

If the host exposes `grilling`, read it and apply its interview technique within the steps below. Use only its questioning method. Do not invoke the manual `grill-me` shortcut, install anything, start helpers automatically or run a second interview. If unavailable, follow the same steps directly. Host permissions, helper limits and owner approvals still apply.

1. Map the goal, constraints and acceptance criteria to the decisions they affect. Mark each decision as settled, open, dependent or out of scope.
2. Challenge the highest-impact assumption with a concrete failure case. Compare viable options against the same criteria. Explain when the recommendation would change.
3. Ask the open questions whose prerequisites are settled. After each answer, update the dependencies, drop irrelevant branches and test the emerging design against edge cases. For example, settle whether a library must run without a browser before choosing where to measure elements.
4. Continue while material decisions remain, with no fixed round limit. If progress needs missing evidence, identify it and pause. If the owner stops the interview, summarize the open points and respect that boundary.
5. Summarize the agreed design, exclusions, assumptions, acceptance checks and remaining blockers. Wait for explicit confirmation of that summary before implementation. In `kit-discovery`, use the final decision brief and Gate 0 for this confirmation. One approval of the same scope suffices. A discussion alone never authorizes implementation or a separate gated action.

Keep decisions in chat. For large work the lead updates the single `task.md` described in `kit-implement`. No separate interview report.
