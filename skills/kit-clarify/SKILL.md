---
name: kit-clarify
description: "Settle the open decisions of a task with the owner before planning, with the fewest questions: decide reversible details yourself, ask about behaviour, public API, data, dependencies and cost, at most 2 rounds, and write spec.md. Use before planning a medium or large task, when a request leaves choices open, or when another kit skill says to clarify."
---

# Clarify a task

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

Goal: every decision that shapes the work is either answered by the owner or recorded as an assumption, with as few questions as possible.

## Decide or ask

- **Decide yourself** and record the assumption when the choice is easy to reverse and does not change what a user sees: names, file layout, a choice between equivalent approaches.
- **Ask the owner** when the choice changes product behaviour, public API, data, dependencies, cost, or anything that leaves the machine. Also ask when a changed user flow may need new end-to-end coverage and the project's practice does not answer it.

## Steps

1. **Size.** A small low-risk task (`kit-risk-gate`) gets no questions: change, verify, show, and list the assumptions in one report line. Stop here. A task with an "ask" item is not small and low-risk: continue with step 2.
2. **Open decisions.** List every choice the task leaves open and mark each one "decide" or "ask" by the rules above.
3. **Facts first.** Look up whatever the code, docs, issue, history or a read-only command can answer. Never ask the owner for something you can find yourself.
4. **One round.** Ask the remaining "ask" items as one numbered list. Each question states your recommended answer and is worded so that "yes" accepts it. Independent questions go in the same round; a question that depends on another answer waits for the next round.
5. **At most 2 rounds.** Whatever is still open after the second round: act on your recommendation and mark it as an assumption in the spec and the report. Exception: anything `kit-risk-gate` lists under "always stop and ask" blocks until the owner answers. A calling skill may be stricter: in `kit-discovery` every unanswered question becomes a Gate 0 row.
6. **Write `spec.md`** in the task folder: use the path printed by `kit task-dir <task-id>`. For an existing folder without Git, pass the project path after the task ID. Until the project folder exists, keep answers in the decision brief in the conversation. If the command is unavailable, follow the Task folder section of `kit-implement`.

## Question format

```text
1. <recommended choice, phrased as a yes/no question>? Why: <one line>. Otherwise: <the alternative>.
2. ...
Reply "yes" to accept all, or answer by number.
```

## spec.md

```markdown
# Spec: <task>
## Goal
## Acceptance criteria
## Out of scope
## Assumptions
- <decision>: <choice> (agent decision | recommendation after 2 rounds)
```

## Report

```text
ROUNDS: <0|1|2>   QUESTIONS: <n>
ANSWERED: <owner decisions, one line each>
ASSUMPTIONS: <decided without the owner, one line each>
BLOCKED: <always-ask items without an answer, or none>
SPEC: <path to spec.md, or none for a small task>
```
