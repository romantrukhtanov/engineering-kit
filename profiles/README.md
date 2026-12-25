# Rule profiles

The core rules of the kit say how an agent works: who writes, who reviews, what needs approval. They say nothing about the code. A profile does: it is a set of rules about architecture, naming, structure, testing and tooling for one kind of project.

Each profile describes checks the project should run. The kit keeps reference presets under each profile's `tooling/` directory. What needs judgement is text, each file opening with a short list so that an agent reads a few lines, not a few pages. What a project decides for itself goes in its own architecture page. A profile ships no scaffold: an agent sets the project up by following it, with the tools' current versions.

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

The rule files of every chosen profile sit together in `docs/rules/` at the root of the repository. Which parts of the project a profile covers is a table in `docs/architecture.md`: a web app's rules apply to the apps listed there, a library's rules to the packages listed there. When two rules disagree, the profile for that kind of part wins over `base`, `telegram` wins over `service` for what a bot does with Telegram, and a departure the project recorded wins over both. When two profiles cover one part, as with a published package of components, `library` decides what is published and `frontend` what is rendered. A departure changes a rule about code, never the kit's rules on how an agent works.

## Before a project starts

Rules are chosen before the first line of code, not after the first review. Discovery ([`kit-discovery`](../skills/kit-discovery/SKILL.md)) ends with the parts of the project, the profiles that fit them, and each place the project will depart from a profile, with the reason. Those go into `docs/architecture.md` and `docs/rules/` before any code, in the order [`bootstrap.md`](base/docs/rules/bootstrap.md) gives.

## In a repository

```sh
bin/kit vendor --profile library --profile oss <path>
```

Every selection includes `base`. The kit writes rules to `docs/rules/`, lists their triggers in `AGENTS.md` and creates `docs/architecture.md` if missing. Keep the rules as shipped and record departures in the architecture page.

Follow [the setup guide](base/docs/rules/bootstrap.md) to apply checks in the project's existing configs. Compare settings again after refreshing a profile. `kit vendor --check` detects drift in managed files only.

### Optional managed presets

Add `--with-tooling` to the command above to maintain presets in the project's `tooling/` directory. [Vendor](../docs/vendor.md) remembers this choice and recognizes older installations. If you have `.oxlintrc.jsonc`, `oxlint.config.mts` or `oxlint.config.ts`, apply the presets there. The kit skips creating a competing JSON file. Otherwise the generated root `.oxlintrc.json` starts with the base preset. A service alone adds the service preset. With a service and another kind of part, only the base preset goes at the root. Without a service, `frontend` adds the web preset. `oss` does not affect the choice. Adjust an existing config yourself. In a mixed workspace, add each part's config yourself because the kit does not know the folders.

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

`MUST` and `NEVER` are rules. `PREFER` is a default: one exception needs its reason in the pull request, and an exception for the whole project goes in the departures table of `docs/architecture.md`, as does any departure from a `MUST` or a `NEVER`.

## Writing a profile

A profile is a folder here with `docs/rules/*.md`, an `AGENTS.section.md` that lists its rule files with a one-line trigger each, and optionally `tooling/` for presets that are kept current and `starter/` for files written once and then owned by the project. A rule that a tool can check fully is a line in `enforced.md` and a line in a preset, not a section of prose. It states general practice in its own words. It names public technologies as defaults, never a private product, a company or a person, and takes no text from a private repository.
