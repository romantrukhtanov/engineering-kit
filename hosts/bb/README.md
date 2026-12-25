# bb

bb starts the same tools, and a tool started by bb reads its own configuration. So the kit installed for a tool is already there in a bb thread. Do not also put the kit's rules or skills into bb's own folders: every thread would load them twice.

```sh
bin/kit install --target bb
```

In bb's own folders this adds one thing: a link to the skill `kit-host-bb` in the skills folder (`.bb/skills/` under your home folder, or under `BB_DATA_DIR`). Like every install, it also records what it added in the kit's state folder and puts `.kit/` into your [global git ignore file](../../docs/install.md#task-files-stay-out-of-git); `kit uninstall --target bb` takes the link away, and the ignore block goes with the last target. The skill tells an agent how to start, follow and close helper threads in bb. bb's `AGENTS.md` is not touched.

`kit doctor --target bb` points out `kit-*` entries left in that folder by an older setup, and kit rules copied into bb's `AGENTS.md`, so that nothing is loaded twice.
