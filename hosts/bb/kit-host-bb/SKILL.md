---
name: kit-host-bb
description: "How to start, follow and close helper agents when the session runs inside bb: the thread commands, where model names come from, how one writer per checkout is kept, how a finished helper is closed, and where a follow-up task is filed. Use inside a bb thread before starting a helper, a reviewer or another model, when a helper has finished, and when filing a task."
---

# Helpers in bb

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

Use this when the session runs in bb (`BB_THREAD_ID` is set). It adds the commands for this host to `kit-roles`; the roles, the assignments, the budget and the handoff format stay as that skill says.

## Start a helper

```sh
bb thread spawn --parent-self \
  --project "$BB_PROJECT_ID" --environment "$BB_ENVIRONMENT_ID" \
  --provider <provider> --model <model> \
  --title "<role> / <topic>" \
  --parent-notifications auto \
  --prompt-file - <<'EOF'
Role: ...
Goal: ...
Inputs: ...
Return: ...
EOF
```

- `bb provider list` and `bb provider models <provider>` are the live catalog: take the provider and the model from there, never from memory. The model is the one in the approved assignments.
- `--environment "$BB_ENVIRONMENT_ID"` puts the helper in the same checkout. One writer per checkout still holds: at most one helper may write there, and while it does, the lead does not.
- A reviewer in the same checkout reads by revision (`git show <sha>:<path>`, `git diff <base> <head>`) and runs things only in a copy made with `git archive`. Say so in its prompt.
- A separate checkout (`--new-environment`) is for concurrent writers and needs the owner's yes, as for any worktree.
- The prompt is the helper's whole context: give the goal, the inputs, what it must not touch and the format of the answer.

## Follow, wait, read

| Need | Command |
|---|---|
| send a follow-up | `bb thread tell <id> '<message>'` |
| wait for it to finish | `bb thread wait <id>`; with `--parent-notifications auto` the parent is also woken when the helper ends its turn |
| read its final answer | `bb thread output <id>` |

Do not poll in a loop: wait for the notification or call `bb thread wait` once.

## Close a helper

1. Save its answer as `helpers/<role>-<topic>.md` under the task folder printed by `kit task-dir <task-id>`. If the command is unavailable, follow the Task folder section of `kit-implement`.
2. `bb thread archive <id>`: an implementer right after its work is accepted, a reviewer after its final verdict.

An archived thread can be brought back with `bb thread unarchive <id>`. Deleting threads is not an agent's decision.

## File a follow-up task

A finding that is not fixed now becomes a task, filed with `bb tasks create` in the tracker project of the repository the work is in, so the owner can tell where it came from.

- The lead files tasks. A read-only reviewer reports findings and files nothing.
- `bb tasks project list` shows the tracker projects. Use the one named after the repository, and never file into another repository's project.
- `bb tasks list --project <prefix>` first: add to a task that already covers the finding instead of filing a second one.
- No project for this repository: ask the owner once whether to create one, with a name and a short prefix, and use it from then on. If the owner says no, list the findings in the report and file nothing.
- In the description say what is wrong, where (`path:line`), and where it was found: the pull request or the commit.

## What this host changes in the kit's rules

Nothing. A helper started here is still a helper under `kit-roles`: at most 2 beside the lead, a reviewer from another model family than the author, and no pull request before the owner's yes.
