---
name: kit-review
description: "Independent, read-only code review of a stable revision by a model of a different family than the author, with verified findings in a fixed format. Use before declaring medium or high risk work ready, or when asked for an independent review of a diff, branch or PR."
---

# Independent code review

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

## Inputs (pin them before starting)

- base SHA and head SHA of the branch (the usual case: the review comes before the pull request), or a PR number when one is already open; for uncommitted work, the base SHA and a saved patch file; never a moving working tree
- the issue or acceptance criteria and approved decisions
- CI or local check results for that head SHA or patch
- risk level from `kit-risk-gate`

The reviewer reads requirements and the diff before the author's explanation.

## Patch for uncommitted work

Use the task folder from the `kit-implement` Task folder section, including its fallback if `kit` is unavailable. Set `task_folder` to that absolute path.

List the task's files explicitly and build the patch in a temporary index, so the owner's index and unrelated files stay as they are:

```text
: "${task_folder:?Set the absolute task folder first}"
GIT_INDEX_FILE=<temp file> git read-tree <base SHA>
GIT_INDEX_FILE=<temp file> git add -- <task files, new ones included>
GIT_INDEX_FILE=<temp file> git diff --cached --binary <base SHA> > "$task_folder/review.patch"
```

Check that the patch lists exactly the task's files and not the patch itself. `--binary` keeps binary files appliable.

## Rules

- The reviewer is the one named in the approved assignments (`kit-roles`). If that model is unavailable, stop and ask the owner; never substitute silently.
- A different model family than the author; start it through its own CLI when the author's tool cannot run it. A second reviewer from a third family only for high-risk architecture.
- Read-only: no edits, no commands that modify the checkout. If the writer needs to keep working, review a separate read-only checkout of the head SHA.
- Do not invent test results; run read-only checks or cite CI.
- Separate bugs from preferences. Preferences go under `nit`.
- Documentation is reviewed as a list of claims about behaviour: a README, a command description, a comment that says what the code does. Check each claim against the code or by running it; a claim you could not confirm is a finding, with the input that contradicts it.
- A repeated mistake is one finding about the pattern, with the list of places, not one finding per place.
- A later round reviews only what changed since the previous round and does not reopen a finding that was closed, unless the new change broke it again.
- A change to code that many callers share, and any fix to code made after a review, is checked against the base, the revision before the change: run the same commands on copies of the base and of the head over a table of states, compare exit code, output and the files afterwards, and report each difference as intended or not. The copies live in a temporary folder outside the checkout, so the checkout stays untouched; a reviewer that may not create files compares the results of CI on the two revisions instead. Where neither is possible, or there is no base, say that the comparison was not made.
- No findings: state what was checked and the residual risk.
- No second model available: say so, and report the work as not independently reviewed.

## Finding format

```text
[severity: blocker|major|minor|nit] path/to/file.ts:123
What: one sentence.
Evidence: repro, failing input, or the exact code path.
Expected vs actual: ...
Minimal fix: ...
Confidence: high|medium|low
```

## Verify before reporting

Each blocker or major finding gets an adversarial check (the lead or a second agent tries to refute it against the code). Report only findings that survive, and mark the rest as dismissed with a reason.
