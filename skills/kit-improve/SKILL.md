---
name: kit-improve
description: "Continuous improvement of projects and of the engineering kit itself: turn incidents, escaped bugs, failed runs and repeated review comments into durable fixes (tests, fixtures, scripts, rules, skills). Use after a merged PR, an escaped bug, a failed or wasteful agent run, or when asked for a retro or to improve the kit."
---

# Continuous improvement

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

## Trigger

An escaped bug, a failed or wasteful agent run, a repeated review comment, a manual step done twice, a quota or RAM problem.

## Retro (5 lines, in the issue or the task folder)

```text
WHAT HAPPENED:
ROOT CAUSE:
WHY NOT CAUGHT:
DURABLE FIX: test | fixture | lint or CI rule | script | project rule file | skill change
OWNER DECISION NEEDED: yes/no
```

Prefer the most deterministic fix: a test or a script beats a rule in a prompt. When a change turned out riskier than expected, look at the design first (for example, shrink what a critical path loads) before adding another check. Do not add rules without evidence; delete rules that never fire.

## Evidence for evals

Build an eval set for review or for a risk rule from outcomes: incidents traced to the change that caused them, reverts, fix-forwards, bugs users reported. Review comments are not ground truth: they are subjective and never exhaustive.

## Improving the kit

- Edit the kit repository, run `./scripts/check.sh`, and show the diff. Commit only when the owner asks.
- Rules and skills apply to new agent sessions once they are installed for each tool; re-check that a changed skill still loads.
- Update the role tiers in `kit-roles` when the tools' model catalogs change what each tier means.
- Keep the kit's settings reproducible: a change made by hand in a tool's settings goes back into the kit repository.

## Health report (deterministic)

The kit ships no such report. When you want one, make it a scheduled script, not an agent: it reports tool and CLI updates, recent CLI errors, failed agent runs and data folder size. Nothing is sent when there is nothing to act on. An LLM is involved only if the owner asks to analyse the report.
