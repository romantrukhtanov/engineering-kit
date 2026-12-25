---
name: kit-evals
description: "Testing and evaluation strategy: unit and property tests, reference oracles, fixtures and holdouts, browser tests, benchmarks with variance, and LLM evals. Use when designing tests or evals, adding fixtures, benchmarking, or judging whether evidence is sufficient."
---

# Testing and evals

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

## Layers (add only what the risk needs)

1. Unit tests for behaviour in the acceptance criteria.
2. Property-based tests for invariants, with recorded seeds.
3. Reference oracle: a small, obviously correct (often exhaustive) implementation for small inputs; compare the real implementation against it.
4. Fixtures: hand-written boundary cases plus a separate holdout set the candidate never tunes on.
5. Integration or browser tests (Playwright or similar) for real environment behaviour; assert observed outcomes, not proxies. For exploratory checks and QA passes on a running app, drive it with `agent-browser` if it is installed, otherwise any browser the agent can drive; turn every bug it finds into a test in the repository.
6. Benchmarks: warmup, repetitions, report median and spread with environment info; a single noisy run is not evidence.
7. LLM evals only for model-facing behaviour: a fixed rubric, labelled examples, and a check that the judge agrees with human labels before trusting it.

## Rules

- Hard invariants fail the run; soft scores are compared under an approved policy.
- Eval rules, fixtures and scoring are frozen during an experiment; changing them is its own reviewed change.
- Store with every result: input hash, seed, base SHA, command, environment, model if any, timing.
- Use synthetic data; no client documents or secrets in fixtures.
- Flaky test: quarantine with an issue, never delete silently. A test that failed once without a change that explains it is a defect until it is explained: collect the diagnostics before forming a theory. A fix for a race is proven by a test that forces the order of events that broke it; hundreds of repeat runs are supporting evidence, and one green run is none.
- Code that depends on time or ordering (locks, timeouts, retries, parallel runs) is not ready after passing on one fast machine: run it on a second, slower environment (CI on another system counts) and with the slow path forced, for example a holder that sleeps.
- When the project has an end-to-end suite: find the specs that cover each changed user flow, run them, and add or update a spec when the change alters what a user does or sees. Unsure whether coverage is needed: ask the owner (`kit-clarify`).

## Report

```text
COMMAND: ...  EXIT: ...
PASSED/FAILED/SKIPPED: ...
INVARIANTS: ok | <which failed, minimal input>
SCORE vs BASELINE: ...
NOT COVERED: ...
```
