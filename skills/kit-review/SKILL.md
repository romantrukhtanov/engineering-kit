---
name: kit-review
description: "Independent, read-only code review of a stable revision by a model of a different family than the author, with verified findings in a fixed format. Use before declaring medium or high risk work ready, or when asked for an independent review of a diff, branch or PR."
---

# Independent code review

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

## Inputs (pin them before starting)

- base SHA and head SHA of the branch (the usual case: the review comes before the pull request), or a PR number when one is already open; for uncommitted work, the base SHA and a stable temporary patch; never a moving working tree
- the issue or acceptance criteria and approved decisions
- CI or local check results for that head SHA or patch
- risk level from `kit-risk-gate`

The reviewer reads requirements and the diff before the author's explanation.

## Patch for uncommitted work

The lead prepares one pinned patch for all reviewers of the same revision. Use a private temporary directory outside the checkout for the patch, temporary index, criteria and logs. Keep it until every reviewer finishes. Clean up only that directory on exit, including errors and interruptions. Never use the owner’s index.

Example for one reviewer in Bash. Set `base`, `reviewer` and `model` to approved values and list the task files explicitly in the `task_files` array. For multiple reviewers, collect each exit code and wait for every review of the same patch before leaving the subshell.

```bash
(
  set -eu
  umask 077
  scratch=$(mktemp -d "${TMPDIR:-/tmp}/kit-review.XXXXXXXX")
  trap 'rm -rf -- "$scratch"' EXIT
  trap 'exit 1' HUP INT TERM
  test "${#task_files[@]}" -gt 0
  GIT_INDEX_FILE="$scratch/index" git read-tree "$base"
  GIT_INDEX_FILE="$scratch/index" git add -- "${task_files[@]}"
  GIT_INDEX_FILE="$scratch/index" git diff --cached --binary "$base" > "$scratch/review.patch"
  git apply --stat "$scratch/review.patch"
  # Verify the reviewed paths before sending the patch.
  kit review-cli --with "$reviewer" --model "$model" --base "$base" --patch "$scratch/review.patch"
)
```

Check the file list against the intended scope before sending the patch. Read the verdict from stdout. Use `--out` only for an explicitly requested report. Summarize verified findings in chat, including the reviewed revision and any checks that were skipped.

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
