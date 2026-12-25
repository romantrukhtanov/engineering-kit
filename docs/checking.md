# Check that it works

## Check local files

```sh
bin/kit doctor --target codex
```

`kit doctor` reads files and each CLI's help text without calling a model. It looks for the CLI on `PATH` or its configuration folder and tells you which it found.

It reports missing or stale rules and skills. It also flags options the kit passes that the tool's help no longer lists. Help text can tell you that a flag name disappeared. It cannot tell you whether the tool still behaves the same.

Doctor prints a notice if you have never probed a tool or if its version has changed since the last successful probe.

## Check what reaches the model

Each probe starts every selected tool once, for real. Read [what leaves your machine](privacy.md) before you run it. A tool gets 900 seconds unless you pass `--timeout <seconds>`.

```sh
bin/kit probe --target codex
```

`kit probe` creates a throwaway repository with the layout that [`kit vendor`](vendor.md) produces. It puts random codes in one rule line and one skill, runs the real CLI there once and asks the model which codes it sees. This tests whether that repository layout reaches the model. It leaves your global installation untested.

To check the global installation, run the following command.

```sh
bin/kit probe --target codex --installed
```

This asks for the first words of the installed rules and the kit skills the tool lists. The result line shows how many of the kit's skills the model named, such as `skills 9/13`. The probe passes when it named at least one, so read the count: a low one means part of the install does not reach the model.

## Read each result

- The prompt forbids tools, but the model could still read the marker files directly. A pass cannot prove the model saw the codes in its instructions.
- The kit reports a skip when a tool is missing or its run fails for any reason: no sign-in, no quota, too slow, or another error of the tool. The tool's last error lines are printed with the skip.
- With several [targets](install.md#choose-a-tool), the kit tries every selected tool. Each tool is started once. The command exits with code 0 if at least one passed and none failed. Check for skips even on success.
- `kit probe` builds its throwaway repository under `TMPDIR` (or `/tmp`), which must not lie inside a git repository.
