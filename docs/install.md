# Install and uninstall

You need Bash, Git and at least one of the four tools on `PATH`, installed and signed in. The kit does not install the tools. You also need `shasum` or `sha256sum` for [`kit vendor`](vendor.md). Only OpenCode uses `jq`, which is optional.

## Choose a tool

```sh
bin/kit install --target codex
bin/kit doctor --target codex
```

Run these from the [clone](../README.md). The kit does not add itself to `PATH`. Call it as `bin/kit` or add the clone's `bin` folder to `PATH` yourself.

Use `claude`, `codex`, `antigravity` or `opencode` with `--target`. Without it, `install`, `uninstall`, `doctor` and `probe` target all four tools. The kit looks for each tool's CLI on `PATH` or its configuration folder. It skips tools when it finds neither.

Keep the clone in place. The installed links and the OpenCode entry point into it. Before you move it, run `kit uninstall`, then install from the new location.

Clone it somewhere you do not work in, for example `.local/share/engineering-kit` under your home folder. The tools read the skills straight from this clone, so a branch you switch to there is what every session sees. To change the kit, use a second clone and send the change through the repository.

## Update

```sh
bin/kit update
```

This fetches from `origin` and moves the clone forward to the newest release, then runs `install` with the updated script for the tools and hosts the kit is already installed for. `--target` picks one, and `--target all` adds every tool and host it finds. A release is a tag of the form `v1.2.3` on the default branch; the newest one is chosen by its numbers, not by date. While the repository has no release yet, the command follows the tip of the default branch and says so.

- `kit update --to v1.2.3` moves to that release.
- `kit update --head` follows the tip of the default branch instead of a release. It is meant for working on the kit itself.

It only fast-forwards along the history: no merge commit, no rebase, no reset, and never back to an earlier commit. A clone that is already past the newest release, after `--head` or a fresh clone, stays where it is and install still runs; `--to` refuses a release that is not ahead of the installed commit. For an older release, make a fresh clone and put its default branch on that tag: `git clone <url> engineering-kit && git -C engineering-kit reset --hard v1.2.3`, then run `bin/kit install`. It refuses when the clone has uncommitted changes to tracked files, is not on the default branch, or has local commits. It is the third command, with `probe` and `review-cli`, that uses the network, and it prints the remote address. `--target` limits the install step, as for `install`.

The default branch is the one the clone recorded for `origin` when it was made, else `main` or `master`. If the branch was renamed on the server, run `git remote set-head origin --auto` in the clone.

`kit version` (or `kit --version`) prints the installed version without using the network; `kit doctor` starts with the same line. It is the release tag when the clone sits exactly on one, the last release with the number of commits since and the commit id when it is past one, `unreleased` with the commit id when there is no release yet, and `unknown` when the kit is not in a git clone.

## See the changes first

```sh
bin/kit install --dry-run
bin/kit update --dry-run
```

Use `kit init --dry-run <path>` to preview the private profile selection. Add `--guides` to preview missing drafts and any legacy block removal without confirmation. It uses the same change count and exit codes described below.

With `--dry-run`, `install`, `uninstall`, `update` and `vendor` print every change they would make, each line starting with `would`, and change nothing. For a rules file they show the kit's own block as a diff, without your text around it. For OpenCode's `opencode.json` they show only the `instructions` entries added or removed, never the rest of the file. The exit code is 0 when the real run would succeed and 1 when it would fail. The last line says how many changes there would be.

`update --dry-run` fetches, shows the version it would move to and the commits in between (the first twenty, then how many more), and previews the install with the files of the new version. It uses the installer you have now, so it cannot show a change in how a newer installer behaves. It fetches into a temporary repository that reuses the clone's own git settings; settings that git applies to the clone only through a conditional include in your global configuration are not seen there, and the preview says so when it notices.

## What install changes

Every agent keeps the [core rules](../rules/core.md) loaded throughout the task. They cover one writer per checkout, risk gates, when to decide or ask, evidence, independent review and how to handle untrusted text.

These default paths start in your home folder. The kit honours `CLAUDE_CONFIG_DIR`, `CODEX_HOME`, `XDG_CONFIG_HOME` and `XDG_STATE_HOME` the way the tools do.

- **Claude Code** gets a rules block in `.claude/CLAUDE.md` and skill links in `.claude/skills/`.
- **Codex CLI** gets a rules block in `.codex/AGENTS.md` and skill links in `.agents/skills/`. If `.codex/AGENTS.override.md` exists and has content, the kit puts the block there instead.
- **Antigravity CLI** gets a rules block in `.gemini/GEMINI.md` and skill copies in `.gemini/config/skills/`.
- **OpenCode** gets skill links in `.config/opencode/skills/`. Its rules come one of two ways, and the kit keeps it to one: through the Claude rules file in its default place, which OpenCode reads when it has no `AGENTS.md` of its own, the kit is installed for Claude Code, and neither `OPENCODE_DISABLE_CLAUDE_CODE` nor `OPENCODE_DISABLE_CLAUDE_CODE_PROMPT` is set to `1` or `true`; otherwise through the path to `rules/core.md` in the `instructions` array of its `opencode.json`. The choice is made when you install for OpenCode. If you install for Claude Code afterwards, `kit doctor` reports rules from both; run `kit install --target opencode` again to settle it.

**The kit owns the block between its two marker comments.** Install puts a new block at the top of the file and refreshes an existing block in place. The next install replaces anything you write inside the block. Uninstall removes it. Both leave text outside the block alone.

Before the first change to a rules file or to `opencode.json`, the kit copies the original to `.local/state/engineering-kit/backups/` under your home folder. It makes no further backups of that file. The copies hold whatever the original held, including any keys in `opencode.json`; they are readable by you alone, and `kit uninstall` deletes them with the target they belong to.

A rules file that is a link to another file is followed, and the kit says which file it writes. When two tools share one rules file this way, the block stays until the last of them is uninstalled.

When the `instructions` entry is needed, the kit writes it only with `jq` installed and plain JSON that has an `instructions` array or no `instructions` key. Otherwise it leaves `opencode.json` alone and prints the line to add by hand. It still links the skills, and `kit doctor` keeps reporting the missing entry. `kit doctor` also says which of the two ways the rules reach OpenCode, and after `kit uninstall --target claude` it tells you to run `kit install --target opencode`.

Codex and Antigravity get copies of the rules text. Antigravity also gets copies of the skills. After the kit changes, [`kit doctor`](checking.md) flags stale copies and `kit install` refreshes them. You can safely repeat the install.

## Task files stay out of git

Small tasks stay in chat. Keep medium plans in context. For large tasks, maintain a single `task.md` with decisions, progress and remaining work. Store screenshots only when needed for visual evidence or requested. Full reports are opt-in. The agent should keep scratch logs, review patches and temporary indexes outside the checkout and clean them up after use.

Use `kit task-dir <task-id> [<project-root>]` when you need persistent files. It creates the folder under your home directory and prints its absolute path. Run it anywhere in a checkout or pass an existing project folder explicitly, including before Git initialization.

```sh
task_folder=$(kit task-dir gh-123) || exit 1
printf '%s\n' "$task_folder"
```

The path is `~/.kit/projects/<name>-<hash>/tasks/<task-id>/`. The name is the physical root folder's basename. The hash is the first 16 lowercase hex digits of SHA-256 of the physical absolute path without a trailing slash or newline. Symlink aliases share notes. Moving a checkout or using another worktree changes the path. Task IDs start with an ASCII letter or digit and can also contain dots, underscores and hyphens.

If `kit` is missing from PATH, use the absolute path to the installed `bin/kit`. Without the CLI, use the same path formula and `umask 077` in a subshell. Reject symbolic links below the home directory along this path. Give the agent access to that task directory if its sandbox needs it. Keep personal notes out of the project even if the home directory is read-only.

Installation and removal leave your notes alone. To migrate old tasks, stop writers, back up the old `.kit/tasks/` tree, and copy each task into its matching folder. Check for conflicts and verify the copies before retiring any originals. Leave tracked files in place.

### Legacy files

`kit install` adds `.kit/` to your own git ignore file, the one git uses for every repository on the machine (`core.excludesFile` when you set it, otherwise `git/ignore` in your configuration folder), as a marked block that `kit uninstall` removes with the last target. The kit writes the file git itself reads, following links as git does, and names the real file when it differs. No project's own `.gitignore` is touched. If your global ignore file lives in a repository of its own, such as one that holds your dotfiles, the change lands there and the kit says so. A problem with this file never stops the rest of an install: the rules and skills go in, the problem is reported at the end, and the command fails.

Legacy files are local by default. They do not show in `git status` and are not picked up by `git add`. A later `!.kit/` line in your own ignore file undoes that; `kit doctor` asks git itself whether `.kit/` is ignored and reports it when it is not. Files under `.kit/` that a repository already tracks stay tracked: an ignore rule never hides those. A project that wants them in its history opts in with one line in its own `.gitignore`:

```
!.kit/
```

If your ignore file already lists `.kit/`, the kit adds nothing.

## Host applications

An application that starts these tools for you, and has its own commands to run helper agents, needs no copy of the kit: the tool it starts reads its own configuration. It gets one short skill with its commands. See [host adapters](../hosts/README.md).

## Undo an install

```sh
bin/kit uninstall --target codex
```

Uninstall removes what install recorded in `.local/state/engineering-kit/owned.tsv` under your home folder, at the paths it recorded, even if you have since pointed a tool at another configuration folder. Anything recorded that it cannot remove is reported, and the command fails. Install also records exact matches it finds in place, such as a link into this clone or a block equal to the current rules. Uninstall removes those too. It keeps and reports any Antigravity copy you edited.

If you lose the state folder, uninstall reports that it has no record to work from. Run `kit install` again to rebuild the record, then `kit uninstall`. This works for what still matches the kit. If a block or copy has changed, remove it by hand.

`install`, `uninstall`, `doctor` and `probe` share a lock. A second command waits up to two minutes for the first. Neither `vendor` nor `review-cli` takes this lock.

The lock is a file in the state folder that names the process holding it and its machine. It is removed when the command ends, when it is interrupted, and when its output is cut off, as in `kit doctor | head`.

A lock can be left behind by a crash or a forced stop. The next command removes it, and says so, only when it is sure: the lock names this machine, by the same name and the same machine identifier when one is available, and no process with that number runs here. In every other case the kit does not remove it: it waits, or on a file system without hard links stops at once, and the message says what holds the lock and which file to delete once you know no kit command is running. That covers a lock from another machine or container, a machine renamed since, a damaged lock, and a leftover from an interrupted recovery. With `--dry-run` a leftover lock is reported and left in place.
