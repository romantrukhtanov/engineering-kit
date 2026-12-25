---
name: kit-roles
description: "Role presets and delegation rules for multi-agent work: roles by capability tier, the reviewer rule (a different model family than the author), one-shot read-only commands for starting another model, the handoff format and the budget. Use before starting a helper agent or another model, choosing a model, or deciding who reviews."
---

# Roles, presets and delegation

## Roles

| Role | Capability tier | Reasoning | Writes code |
|---|---|---|---|
| Lead (plan, synthesis, architecture) | strongest available | high | only in implementation phase |
| Implementer (code, fixes, verification) | strong coding model | high | yes, single writer |
| Critic / reviewer (independent) | strong model, different family than the author | high | no |
| Alternative implementer | strong coding model, other family | medium | yes, own worktree only, with owner approval |
| Code researcher (read-only map of an existing repository, `kit-research`) | strong coding model | high | no |
| Researcher (sources, prior art) | strong model with web search | high | no |
| Command runner (run checks and report output, smoke tests) | fast, low-cost tier | low | no |

Model names come from the tool's live catalog (its model list or picker), never from memory. When a start fails on the model, re-check the catalog; do not guess.

Reviewer rule: review with a different model family than the author. Add a third family only for high-risk architecture questions.

## Assignments

Before work starts, the lead writes an assignments table, with model names from the tool's live catalog, and the owner approves it.

| Work item | Kind of work | Author | Reviewer |
|---|---|---|---|

- Kind of work: shell code, application code, rules and docs, research.
- The reviewer is always a different model family than the author.
- Work does not start on an item whose row is not approved: approval comes before any step of the item, research included.
- A small low-risk fix needs no table.
- Changing an author or a reviewer later needs the owner's yes and an updated row.
- Show the owner the table and say what each reviewer will read and what it costs. Do not name this skill or any other when you ask.

## Two ways to delegate

1. **In-session helper**: the tool's own subagent feature, for questions you may want to steer or follow up.
2. **Another model through its own CLI**: a one-shot, read-only run for an independent view (review, critique). Run it from the repository root so it sees the same checkout.

## One-shot commands

| Tool | Command |
|---|---|
| Claude Code | `claude -p --model <name> --permission-mode plan "<prompt>"` |
| Codex CLI | `codex exec --model <name> --sandbox read-only "<prompt>"` |
| Antigravity CLI | `agy --model <name> --mode plan -p "<prompt>"` (`-p` goes last: it takes the next argument as the prompt) |
| OpenCode | `opencode run --model <provider/name> --agent plan "<prompt>"` |

- `kit review-cli` wraps these calls with a snapshot and a timeout.
- `<name>` is the model from the approved assignments, taken from the live catalog. The second flag is each tool's read-only or planning mode; when a tool rejects a flag, read its `--help` instead of dropping the restriction.
- Read-only is still a prompt contract: say it in the prompt and never give a reviewer a write task.
- Save the output as `helpers/<role>-<topic>.md` under the task folder printed by `kit task-dir <task-id>`. Pass this folder to each helper. If the command is unavailable, follow the Task folder section of `kit-implement`.

Prompt skeleton:

```text
Role: independent reviewer. Read-only: do not edit files, do not run commands that modify the checkout.
Goal: ...
Inputs: base SHA ..., head SHA ..., acceptance criteria ...
Return: the kit-review finding format, nothing else.
```

## Handoff format (helper to lead, keep it short)

```text
ROLE / MODEL:
QUESTION:
ANSWER (5 lines max):
EVIDENCE (commands, files, links):
OPEN QUESTIONS / RISKS:
NEXT ACTION:
```

## Closing a helper

- A helper's report is a claim. Before accepting it, look at the checkout (status and diff) and run the checks yourself. An empty or garbled report proves nothing either way: the result is unconfirmed until you have looked.
- A helper is closed only after its result is saved in the task folder: keep the decisions with the project’s task files.
- An implementer is closed right after its work is accepted, a reviewer after its final verdict on the change.
- Close it with the tool's own means (archive the chat or session where the tool keeps one; a one-shot CLI run and an in-session helper end by themselves).
- Deleting helper history is a script's job on an age rule the owner switched on, never an agent's decision.

## Budget

- Lead plus at most 2 active helpers. The lead plans and synthesises; the implementer tier does the hands-on work; command runners use the fast tier at low reasoning.
- No fan-out to every model family by default; add a family only when it answers a different question.
- If a model hits a usage limit: record state and hand off at a safe checkpoint with the handoff format, or wait for the reset. Never bypass subscription limits.
