---
name: kit-stack
description: "Split a large change into a stack of small pull requests with the GitHub `gh stack` extension: when to stack, how to slice, naming, review fixes and the commands. Use when planning a feature expected to pass about 750 lines of code, when a diff has outgrown that during work, or when asked to stack, restack or sync pull requests."
---

# Stacked pull requests

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

A stack is a chain of branches, each with its own pull request on top of the previous one. The point is review: agents write code faster than people can read it, and a stack keeps every review small enough to be read. When a slicing rule below and "does this slicing make the review easier?" disagree, the question wins; approvals, checks and reviews are not slicing rules.

## When to stack

Plan the change as a stack when one of these holds, unless the owner said otherwise:

- **Planning:** the change is expected to pass about 750 lines of code. Count code only: tests, translations, lockfiles and generated files do not count.
- **Planning:** the change splits naturally into steps of about 300 lines each, even when the total is smaller.
- **During work:** the diff has outgrown the threshold. Stop and split it: reslice the commits into a chain of branches, then adopt them with `gh stack init <branch1> <branch2> ...`.

Do not stack small fixes and single-concern changes: one branch, one pull request.

## Approval

A stack needs branches, commits, pushes and pull requests. Name the stack in the plan (branches bottom to top, one line each). The owner's approval of that plan covers creating those branches, committing to them and the force-pushes of `gh stack rebase`, `push` and `sync` on them, and nothing else. Without it, propose the stack and wait. Opening the pull requests is a separate question, asked when a branch is reviewed and ready (`kit-implement`). `gh stack submit` opens one for every branch that has none (its interactive editor lets you leave some out), changes the base of existing pull requests to match the stack and links them on GitHub: run it only when every branch it would open is reviewed and the owner said yes for all of them.

## How to slice

Each branch in the stack:

- builds on the previous one and passes the project's checks on its own;
- is reviewable in isolation, one concern per pull request, for example core logic with shared types, then the backend, then the interface, then the wiring or flag flip;
- carries a normal pull request title and description, like a standalone one.

Shape:

- A guide, not a limit: a stack is easiest to handle up to about six pull requests. Deeper is fine. The cost of depth is that a fix in a lower branch rebases every branch above it, with conflicts and repeated checks. Merge lower pull requests as they become ready instead of waiting for the upper ones; when a stack is deeper than six and the lower ones are not being merged, tell the owner.
- Name branches like any other, by content. No position numbers: the order lives in the stack and can change.
- An export a lower pull request adds only for one above it is marked as such until its first import lands, when the project forbids unused exports.

## Review and fixes

- Each branch gets its own independent review (`kit-review`) on its own diff, before its pull request is opened.
- A fix goes as a commit on the branch it belongs to. `gh stack rebase --no-trunk` then puts the branches above it on top of the fix, locally and without touching the base; `gh stack push` publishes them with a force-push. The approved stack covers both.
- Before `gh stack sync`, compare the approved stack with both `gh stack view` (your local branches) and the stack shown on a pull request page on GitHub (a branch added there is not in the local view yet): sync also pulls in branches that were added to the stack on GitHub and force-pushes the whole stack. A branch you did not get approved is not covered: stop and ask.
- A fix below invalidates the review of the branches above only where their own diff changed.
- Merging stays with the owner. Never run `gh stack merge` yourself.

## Commands

Needs the extension: `gh extension install github/gh-stack`.

```text
gh stack init [branches...]   start a stack on the default branch, or adopt existing branches bottom to top
gh stack add <branch>         add the next branch on top (commit first)
gh stack view                 show the chain and the pull request links
gh stack submit               push all branches and open a pull request for every branch that has none
gh stack rebase --no-trunk    rebase every branch onto the one below it, locally, after a fix in a lower branch
gh stack rebase               the same, and onto the fetched base branch too
gh stack push                 force-push the stack's branches with a lease check; read its output, a rejected push may update none or some depending on the version
gh stack sync                 fetch, pull in branches added on GitHub, rebase onto the moved base and force-push all
```

If a command reports that stacked pull requests are not enabled for the repository, do not retry and do not work around it: report it and ship the work as ordinary sequential pull requests.

## Report

```text
STACK: <bottom branch -> ... -> top branch>
PRS: <number and title, one line each, bottom first>
CHECKS: <per branch: command -> exit code>
REVIEW: <per pull request: reviewer, verdict>
NEEDS OWNER: <merge order or decision, or none>
```
