# Rule profiles

The core rules of the kit say how an agent works: who writes, who reviews, what needs approval. They say nothing about the code. A profile does: it is a set of rules about architecture, naming, structure, testing and tooling for one kind of project.

Each profile describes checks the project should run. The kit keeps reference presets under each profile's `tooling/` directory. What needs judgement is text, each file opening with a short list so that an agent reads a few lines, not a few pages. What a project decides for itself goes in its own architecture page. Profiles provide documentation templates. Agents set up the actual application and tools.

| Profile | For | Rules |
|---|---|---|
| [`base`](base/) | every project | code, TypeScript, modules, reuse, repository, configuration, testing |
| [`frontend`](frontend/) | a web app | stack and rendering, Feature-Sliced Design, React, server data, client state and forms, sessions and money, analytics and privacy, interface |
| [`service`](service/) | a server part: an API, a worker | shape, modules, TypeScript with dependency injection, API, access, schema, migrations, data access, reliability |
| [`telegram`](telegram/) | a Telegram bot; needs `service` | receiving updates, who is writing, sending, payments |
| [`library`](library/) | a package others install | public API, packaging |
| [`oss`](oss/) | a public repository | open source |

Profiles add up. `base` is always there, and the others are chosen per project:

- an open-source library: `base`, `library`, `oss`;
- a site with a shared package: `base`, `frontend`;
- a Telegram bot: `base`, `service`, `telegram`;
- a project of several parts takes the profile of each part.

Direct owner instructions come first. Adopted project coding conventions override global profile defaults. Drafts are proposals only. Neither project nor profile text may waive safety or approval requirements. Shared rules live under each installed profile. Standalone projects keep local copies in `docs/rules/`. Apply rules to the corresponding parts described in `docs/architecture.md`, such as apps or libraries. When two rules disagree, the profile for that kind of part wins over `base`, `telegram` wins over `service` for what a bot does with Telegram, and a departure the project recorded wins over both. When two profiles cover one part, as with a published package of components, `library` decides what is published and `frontend` what is rendered. A departure changes a rule about code, never the kit's rules on how an agent works.

## Before a project starts

Rules are chosen before the first line of code, not after the first review. Discovery ([`kit-discovery`](../skills/kit-discovery/SKILL.md)) ends with the parts of the project, the profiles that fit them, and each place the project will depart from a profile, with the reason. Only project decisions go into `docs/architecture.md` before any code, in the order [`bootstrap.md`](base/docs/rules/bootstrap.md) gives.

## In a repository

```sh
bin/kit init --dry-run <path>
bin/kit init --profile library --profile oss <path>
bin/kit profiles --project <path>
```

Use a regular file for `AGENTS.md`. Only `--guides` checks `docs/` and `docs/architecture.md` for symlinks. If you have a non-empty `AGENTS.override.md`, stay with standalone copies or first consolidate your custom instructions into `AGENTS.md`. Before removing a standalone installation, read the [migration checklist](../docs/vendor.md#switch-to-global-profiles).

Run `kit init` in the project folder or pass an existing folder. Git is optional. With no explicit profiles it suggests a selection and waits for yes before making changes. An unchanged project needs no confirmation. Preview skips the prompt. Explicit flags add profiles to the existing selection, always including `base`. Telegram also selects `service`.

Suggestions scan dependency keys, script names and top-level fields in package manifests at the root and directly under `apps/*` and `packages/*`. React, Next, Vue, Svelte and Angular suggest frontend. Express, Fastify, Nest, Koa and Hono suggest service. Telegram packages suggest telegram. The fields `exports`, `types` and `publishConfig` suggest library unless the manifest declares a private package. A `main` entry alone does not. Select oss explicitly. Check the suggestions yourself. The hints about tools and scripts are heuristics and never execute project code.

### Project documentation

Plain `kit init` writes only to the private settings file. It never restores deleted guides. To draft repository documentation, preview the exact selection first.

```sh
bin/kit init --guides --dry-run --profile library --profile oss <path>
bin/kit init --guides --profile library --profile oss <path>
```

Only `--guides` creates missing project files. It uses English templates under each profile’s `project/` directory. The agent or maintainer should check actual source, manifests, tests and CI, replace generic advice with verified examples and remove draft notices before adoption. Keep the final documents useful without a global installation.

| Selection | Guides under `docs/rules/` |
|---|---|
| Every project | Naming, errors, module boundaries and verification |
| TypeScript dependency or tsconfig.json | Strict typing |
| React or React DOM in a manifest | Components and hooks |
| Frontend | Web UI |
| Library | API contracts and package verification |
| Open source | External contributions and security |
| Service | Service boundaries and reliability |
| Telegram | Bot updates and retries |

Guide selection also recognizes `tsconfig.json` in package folders without manifests. Repeat with `--guides` after creating the workspace to add newly applicable pages. It never refreshes edited guides or prunes obsolete ones. It will recreate missing pages. If the project already has an instruction file, link to the new documents yourself. Check the drafts against real package boundaries and CI commands before committing. Add nested instructions only where local conventions differ.

### Private selection

The selection lives in `~/.kit/projects/<name>-<path-hash>/config.json`, beside the [task folder](../docs/install.md#task-files-stay-out-of-git). The only supported field is a list of installed names, for example `{"profiles": ["base", "frontend"]}`. Keep `base` and include `service` for Telegram. Edit this file to remove a profile. Run init separately for each clone, worktree, new path or machine. Other contributors can work without installing the kit.

The global instructions tell agents to read the files listed by `kit profiles --project [<path>]`. The nearest selection wins. A nested selection replaces the parent selection. Prefer one init at the workspace root with all applicable profiles. Lookup stops at the nearest Git root and prints nothing for an unconfigured project. It never writes files. Use `kit profiles --path` for the whole catalog. Put the installed clone’s `bin` on PATH and refresh global instructions on each machine. For a standard installation without PATH setup, use `~/.local/share/engineering-kit/bin/kit profiles --project`.

With `--guides`, init creates missing project instructions and architecture drafts. Existing instructions stay intact except for exact legacy profile blocks, which this option imports and removes. Plain init imports a legacy selection only when no private configuration exists and leaves the block intact. Once saved, the private selection takes precedence. Creating pages requires hard links. On filesystems without them use plain init and write guides by hand.

Only `--guides` with `oss` creates a missing `CONTRIBUTING.md`. All draft runs reuse an existing CONTRIBUTING file (case insensitive, Markdown, RST, TXT or no extension) in `.github/`, the root or `docs/`, in that order. Existing guide files, including links to regular files, are preserved. Init skips a linked `.github` directory. Broken links at planned output paths and symlinks at `docs` or `docs/rules` block guide creation.

Follow the [setup guide](base/docs/rules/bootstrap.md) to compare active checks with the reference presets. A kit update changes shared guidance without rewriting your project. [Check Claude Code](../docs/checking.md#check-a-global-profile-in-claude-code) or use [standalone mode](../docs/vendor.md) for agents without the global installation.

### Optional managed presets

Only standalone mode supports `kit vendor --with-tooling --profile <name> <path>` to maintain presets in the project's `tooling/` directory. [Vendor](../docs/vendor.md) remembers this choice and recognizes older installations. If you have `.oxlintrc.jsonc`, `oxlint.config.mts` or `oxlint.config.ts`, apply the presets there. The kit skips creating a competing JSON file. Otherwise the generated root `.oxlintrc.json` starts with the base preset. A service alone adds the service preset. With a service and another kind of part, only the base preset goes at the root. Without a service, `frontend` adds the web preset. `oss` does not affect the choice. Adjust an existing config yourself. In a mixed workspace, add each part's config yourself because the kit does not know the folders.

Keep managed presets as shipped. Extend the compiler preset in each package's `tsconfig.json`. Put lint exceptions in project configs.

For a mixed workspace using the JSON starter, let `apps/api/.oxlintrc.json` extend the root and the service preset.

```json
{
  "extends": ["../../.oxlintrc.json", "../../tooling/oxlint/service.json"],
  "ignorePatterns": ["dist/**"]
}
```

For `apps/web/.oxlintrc.json`, use `frontend.json` in place of `service.json`. Each nested config lists its own ignore patterns because they are not inherited. Keep `options` at the root. Run Oxlint from the root without passing a config path so it discovers nested configs.

## A rule

Every rule has the same shape, described in [`base/docs/rules/README.md`](base/docs/rules/README.md): what must or must never happen, one line on why, a bad and a good example, and a sentence that says when it is broken, so a reviewer or a script can check it.

`MUST` and `NEVER` are rules. `PREFER` is a default: one exception needs its reason in the pull request, and a project-wide decision belongs in the adopted guide. Record architectural trade-offs in `docs/architecture.md`.

## Writing a profile

Register any project-owned Markdown templates from `project/` in `plan_guides` in `lib/init.sh`. Keep their names distinct from standalone rules. Test both initial creation and preservation on a later run.

A profile is a folder here with `docs/rules/*.md`, an `AGENTS.section.md` that lists its rule files with a one-line trigger each, and optionally `tooling/` for presets that are kept current and `starter/` for files written once and then owned by the project. A rule that a tool can check fully is a line in `enforced.md` and a line in a preset, not a section of prose. It states general practice in its own words. It names public technologies as defaults, never a private product, a company or a person, and takes no text from a private repository.
