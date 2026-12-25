# Changelog

Releases are tags of the form `v1.2.3`. `kit update` moves an installed kit to the newest one.

## v0.1.0

- Rules, thirteen skills and the `kit` command for Claude Code, Codex CLI, Antigravity CLI and OpenCode: `install`, `uninstall`, `doctor`, `probe`, `vendor`, `review-cli`.
- `kit update` and `kit version`; updates follow releases, `--head` follows the default branch, `--to` picks a release.
- `--dry-run` for `install`, `uninstall`, `update` and `vendor`.
- Host adapters in `hosts/`: the core names no host application.
- `kit task-dir` keeps task files under `~/.kit/projects/<name>-<path-hash>/tasks/`. Existing in-project files remain protected by the Git ignore entry.
- All shell code passes ShellCheck and shfmt; both run in CI.
- The lock is released when a command's output is cut off. A lock left by a process that no longer runs on this machine is removed by the next command when the kit can be sure of it.
- A tool that runs past its timeout is stopped reliably.
- `kit doctor` checks that git really ignores `.kit/`.
- The tests run in parallel; `scripts/test.sh --serial` runs them in order and `--quick` runs a short subset.
- Rule profiles for project code (`base`, `frontend`, `service`, `telegram`, `library`, `oss`). List them with `kit profiles` and install with `kit vendor --profile`. Project configs stay local by default. Add `--with-tooling` for managed presets.
- OpenCode: the kit works with a CLI that has no `--dir` flag.
- Profiles carry linter and compiler presets, tested against the real tools, and starter files that a project then owns.
- Two kit commands started at once on a machine where the kit never ran no longer fail one of them.
- Skills: before a merge only serious findings are fixed and small ones become tasks; a fix is compared with the revision before it; a helper's report is checked against the checkout; a test that failed once is investigated.
- CI: Linux checks on every push and on pull requests from forks; macOS tests on `main`, on pull requests from forks and by hand; a newer push to a branch replaces the run in progress.
