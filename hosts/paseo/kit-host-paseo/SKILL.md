---
name: kit-host-paseo
description: "How to start, follow and close helper agents when the work is run through Paseo: the agent commands, where provider and model names come from, how one writer per checkout is kept, and how a finished helper is closed. Use only when this session was started by Paseo or the owner asks for helpers in Paseo, before starting a helper, a reviewer or another model there, and when a helper has finished."
---

# Helpers in Paseo

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

Use this when helpers are run through Paseo. It adds the commands for this host to `kit-roles`; the roles, the assignments, the budget and the handoff format stay as that skill says.

## Start a helper

```sh
paseo run --provider <provider>/<model> --mode <mode> \
  --title "<role> / <topic>" --cwd "<checkout>" \
  --no-wait --json "<prompt>"
```

- `paseo provider ls` and `paseo provider models <provider>` are the live catalog: take the provider, the model and the mode names from there, never from memory. The model is the one in the approved assignments.
- A reviewer gets the provider's planning or read-only mode from that list, and a prompt that says: read by revision (`git show <sha>:<path>`, `git diff <base> <head>`), run things only in a copy made with `git archive`.
- `--cwd` on the same checkout keeps the helper in the shared workspace. One writer per checkout still holds: at most one helper may write there, and while it does, the lead does not.
- A separate checkout (`--new-workspace worktree`) is for concurrent writers and needs the owner's yes, as for any worktree.
- The prompt is the helper's whole context: give the goal, the inputs, what it must not touch and the format of the answer. The JSON output carries the agent id.

## Follow, wait, read

| Need | Command |
|---|---|
| send a follow-up | `paseo send <id> "<message>"` |
| wait for it to finish | `paseo wait <id> --timeout <seconds>` |
| read its answer | `paseo logs <id> --filter text --tail <n>` |
| see its state | `paseo inspect <id>` |

Do not poll in a loop: call `paseo wait` once with a timeout.

## Close a helper

1. Save its answer as `helpers/<role>-<topic>.md` under the task folder printed by `kit task-dir <task-id>`. If the command is unavailable, follow the Task folder section of `kit-implement`.
2. `paseo archive <id>`: an implementer right after its work is accepted, a reviewer after its final verdict.

`paseo delete` removes an agent for good and is not an agent's decision.

## What this host changes in the kit's rules

Nothing. Paseo starts the same tools, and each reads its own configuration, so a helper started here follows the same rules and skills: at most 2 beside the lead, a reviewer from another model family than the author, and no pull request before the owner's yes.
