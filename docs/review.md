# Review by another model

Run this inside the repository under review. Call `kit` from the kit's clone and choose a reviewer from a different model family than the author. Read [what leaves your machine](privacy.md) first.

```sh
/path/to/engineering-kit/bin/kit review-cli \
  --with codex \
  --base <sha> --head <sha>
```

`--base` must be an ancestor of `--head`. To review uncommitted work on top of `--base`, replace `--head <sha>` with `--patch <file>`.

The command copies the revision into a temporary folder outside the repository. It leaves out submodules. It starts the chosen CLI there in read-only or planning mode with the review rules from [`kit-review`](../skills/kit-review/SKILL.md). It waits up to the `--timeout` (900 seconds unless you set it), prints the review and removes the folder. Exit code 3 means the reviewer asked for changes.

Read the result from stdout by default. Pass `--criteria <file>` for additional acceptance criteria. The caller manages the input files and should clean up temporary patches and criteria after all rounds. Only use `--out` when you want a persistent report. `--out <file>` also saves the review to that file and replaces a file that is already there. The temporary folder is made under `TMPDIR` (or `/tmp`), which must lie outside the repository under review.

## What you control

- **Independence.** The command runs the tool and model you name. You choose a different model family. The `--author` and `--reviewer` flags only tell the reviewer who is who.
- **Trust.** The copy and the instructions to make no changes keep a well-behaved tool away from your working tree. They provide no sandbox. The reviewer runs with your account, environment and file permissions. It can write elsewhere, run code or load plugins from the repository. Review only repositories you trust.
- **Error output.** When the CLI fails, the kit prints the last 20 lines of its error output, each marked with the tool's name, including anything the tool chose to print. A tool stopped by the timeout may have printed nothing: then you see only the kit's own message. Keep secrets out of the criteria file and check the output before you paste it anywhere.
