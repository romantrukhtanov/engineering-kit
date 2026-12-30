# Rules and skills inside a repository

Use `kit init` for a project on a machine with the kit installed. Use `kit vendor` for agents that see only a repository, such as cloud agents or a teammate's agent without the kit. Only `vendor` requires the root of a Git working tree as `<path>`.

```sh
bin/kit vendor <path>
bin/kit vendor --check <path>
bin/kit vendor --remove <path>
```

The first command writes the files below. The second reports drift. The third removes the kit.

- The kit adds its rules block at the top of `AGENTS.md` and refreshes an existing block in place. It also adds the block to `CLAUDE.md` or `.claude/CLAUDE.md` if one already exists. It never creates either Claude file.
- If the repository has a non-empty `AGENTS.override.md`, Codex reads that file instead of `AGENTS.md`, so the block goes into it too. The kit never creates it.
- It copies every skill into both `.agents/skills/` and `.claude/skills/` because the tools read different folders.
- It writes the kit's licence to `.agents/engineering-kit-LICENSE`. The licence must travel with the copies.
- It records what it wrote, with checksums, in `.agents/engineering-kit.tsv`. The kit trusts this record: a file listed there with a matching checksum is treated as the kit's own and may be replaced or removed. Do not edit the record by hand.

Give the real path of the repository root, as an absolute path, a plain relative one such as `repos/app`, or `.`. A path through a symlink, or one with a `.` or `..` part in it such as `./app`, is refused. New files and folders get the permissions your shell would give them.

A repository that has `CLAUDE.local.md` and no `CLAUDE.md` gets a notice: Claude Code will not read `AGENTS.md` there until a `CLAUDE.md` exists. The kit does not touch `CLAUDE.local.md`.

The command changes files only. It stages and commits nothing. **Commit the record with the other files** so a later update can tell the kit's files from yours.

If you edit a vendored file, the kit keeps it and reports it. In that case `--remove` leaves the record in place so a second run can finish.

`kit vendor --dry-run <path>` and `kit vendor --dry-run --remove <path>` show what would be written or removed without touching the repository.

## Switch to global profiles

Before removal, check for a non-empty `AGENTS.override.md`. It takes precedence over `AGENTS.md` in Codex and prevents global initialization. Stay in standalone mode until you can consolidate custom instructions into `AGENTS.md` and retire the override safely. Keep the managed blocks intact until removal. Check parent directories for other standalone installations.

Back up the project first. Read the `profile` rows of `.agents/engineering-kit.tsv` and note each name after `profiles/`. Run `kit vendor --dry-run --remove <path>`. Review every removal. Transfer any managed compiler and lint settings into your own configs before removal. Preserve existing overrides and compare effective settings. Keep the licence for any retained copies that require it.

Run `kit vendor --remove <path>` and resolve any reported conflicts before running `kit init --profile <name> <path>` with the same profiles. Verify project checks and paths in your documentation. Both commands check the target and its ancestors up to but excluding the home directory or filesystem root for the opposite mode. An unreadable ancestor instruction file can prevent the check. They do not scan descendants, so check nested projects before changing a parent. Project-owned guides remain in place. Resolve any path collisions before switching modes. To switch back, move the private project `config.json` out of its directory first. Preserve the sibling task folder. Plain init imports a legacy selection without removing the block. Before detaching, remove the old block manually or review the additional drafts and migration with `init --guides --dry-run`.

## Rules about the code

The files above say how an agent works. [Rule profiles](../profiles/README.md) say how the code should look: architecture, naming, structure, testing, tooling, for one kind of project each.

```sh
bin/kit profiles
bin/kit vendor --profile library --profile oss <path>
```

The first command lists the profiles. The second adds the chosen ones to what `kit vendor` writes. `base` comes with any profile.

- The rule files go to `docs/rules/`. The kit records checksums and refreshes them on a later `kit vendor`. It creates `docs/architecture.md` only when missing and leaves it on removal.
- By default the project owns its tool configs. Follow [the setup guide](../profiles/base/docs/rules/bootstrap.md) to compare effective settings with the profile on setup and refresh. `vendor --check` checks managed files only. It never runs project code or evaluates local configs.
- To opt into managed presets, run `kit vendor --with-tooling --profile base <path>` (or choose any other profile). This applies to all selected profiles. The kit maintains `tooling/`. On first opt-in, compare an existing `.oxlintrc.json` with the suggested starter. If you use `.oxlintrc.jsonc`, `oxlint.config.mts` or `oxlint.config.ts`, apply the presets there. Only projects without any of those four root configs get a new `.oxlintrc.json`. The generated file belongs to the project and survives removal. After removing a profile, check references in TypeScript, JSONC and nested configs manually. The kit scans only starter files for references to removed presets.
- Later runs remember the choice, including for earlier installs with recorded presets. A directory named `tooling/` alone does not opt in. Before removing managed profiles, move any settings you rely on into project configs. Removing all profiles clears the choice.
- A second marked block, after the kit's rules, lists which rule file to read when. It goes into each file that gets the kit's rules block.
- Profiles are remembered. A later `kit vendor <path>` refreshes them, `--profile` adds to them, and `kit vendor --remove --profile <name> <path>` takes one away. `base` goes last.
- A file already at a rule's path that the kit did not write stops the command before anything is written.

Leave the profile's rule files as shipped so they can be updated. Write your project's own decisions in `docs/architecture.md`, and rules of your own in files of your own.

## Keep the copies current in CI

`kit vendor --check` exits 1 when the vendored files are missing or differ from the kit, so a project can make drift fail a build. For GitHub Actions, after the checkout step:

```yaml
- name: Kit files are current
  run: |
    git clone --depth 1 --branch <release> https://github.com/romantrukhtanov/engineering-kit.git "$RUNNER_TEMP/kit"
    "$RUNNER_TEMP/kit/bin/kit" vendor --check .
```

Replace `<release>` with the release tag the project vendored from, and raise it in the same change that runs `kit vendor` again. Pinning a release keeps a new kit release from failing an unrelated build.

A tag can be moved by whoever owns the repository. For a build that cannot change under you, check out a full commit id instead: clone without `--branch`, then `git -C "$RUNNER_TEMP/kit" checkout <commit>`.
