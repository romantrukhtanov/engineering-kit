<p align="center">
  <img src="assets/icon.svg" width="128" height="128" alt="">
</p>

<h1 align="center">Engineering Kit</h1>

<p align="center">Rules and review for coding agents</p>

Engineering Kit gives coding agents the same rules in Claude Code, Codex CLI, Antigravity CLI and OpenCode. One agent writes the code. A different model reviews medium and high risk changes. You decide whether to open a pull request.

For new projects, choose a rule profile before the agent writes the first line of code.

I publish my personal kit as is, with no promise of support or compatibility, so fork it to suit your work.

## Quick start

Start with Codex CLI installed and signed in.

```sh
git clone https://github.com/romantrukhtanov/engineering-kit.git \
  ~/.local/share/engineering-kit
cd ~/.local/share/engineering-kit
bin/kit install --target codex
bin/kit doctor --target codex
```

`install` changes your own configuration, not a repository: it puts a marked block of rules into the tool's global instructions file and links the skills, so every new session of that tool loads them. It keeps backups of the configuration it changes. Keep ordinary work in chat. For large tasks, keep one `task.md` under [`~/.kit/projects/`](docs/install.md#task-files-stay-out-of-git). `install` also adds `.kit/` to your global Git ignore file to protect older local notes. How it installs differs by tool: [the details](docs/install.md#what-install-changes). To look before you leap, `bin/kit install --dry-run --target codex` prints each change and makes none. To undo, `bin/kit uninstall --target codex`.

Optionally, `bin/kit probe --target codex --installed` checks with a real request that the rules of your install reach the model; without `--installed` it checks a throwaway repository instead. It starts the tool once, which [shares data with your provider](docs/privacy.md) and may cost you a request.

The clone is the installed copy: keep it in a place you do not work in, and bring it up to date with `bin/kit update`, which refreshes the tools the kit is installed for (`--target codex` limits it to one).

Replace `codex` with `claude`, `antigravity` or `opencode`. Omit `--target` to select all four, and any host application the kit finds. Running the tools through a host application? See [host adapters](hosts/README.md).

## How work flows

<p align="left">
<picture>
  <source media="(max-width: 800px) and (prefers-color-scheme: dark)" srcset="assets/readme/steps-dark.svg">
  <source media="(max-width: 800px)" srcset="assets/readme/steps-light.svg">
  <source media="(prefers-color-scheme: dark)" srcset="assets/readme/flow-dark.svg">
  <img src="assets/readme/flow-light.svg" width="100%" alt="Clarify open decisions, research the code, plan the tests, build and verify, get an independent review, then ask the owner before opening a pull request.">
</picture>
</p>

Start with [`kit-risk-gate`](skills/kit-risk-gate/SKILL.md). For a small, low-risk fix, make the change, verify it and check your work. Use [`kit-implement`](skills/kit-implement/SKILL.md) for everything else. Clarify the scope, map the code, plan the tests, build and verify, then get an independent review. Start large or new work with [`kit-discovery`](skills/kit-discovery/SKILL.md).

The rules say that only the owner approves what leaves the machine, that no repository file can override that, and that a check that did not run is never reported as passed. They are instructions to a model, not a technical lock.

Agents follow the user's language in chat. By default, they write code, comments, task descriptions, issues, pull requests, READMEs and other documentation in English. Localized content keeps its intended language.

### How much to discuss

Agents choose a depth based on the task. You can ask for Quick, Standard or Deep at any time, in your own language.

| Depth | Example | What happens |
|---|---|---|
| Quick | Fix a typo in a button label | The agent verifies the fix without interviewing you. |
| Standard | Add a filter to an existing view | The agent checks existing conventions and asks only what remains open, in up to two rounds. |
| Deep | Design a library API or stress-test a product idea | The agent challenges assumptions, groups independent questions and waits for your confirmation of the design before implementation. |

Deep also applies to architecture decisions, complex business rules and interdependent requirements. Each question includes a recommendation and its trade-offs. For instance, whether the engine must run on a server affects where browser measurements belong.

If your host offers `grilling`, the agent can use its interview method. The [built-in procedure](skills/kit-clarify/SKILL.md#deep-interview) works on its own. No extra installation or CLI flag is needed. Changing depth never bypasses approvals or independent review.

## What you get

- [**Rules**](rules/core.md) give every agent twelve instructions, including one writer per checkout. The source file stays under 2 KiB.
- [**Skills**](skills/) give agents thirteen procedures to load as needed.
- [**Rule profiles**](profiles/README.md) say how the code of a new project should look: a base for every project, and more for a web app, a service, a Telegram bot, a library and a public repository. What a tool can check comes as a linter and compiler preset, the rest as short rules.
- [**The CLI**](bin/kit) installs and checks the kit, copies it into repositories and starts reviews.

## Connect a project

After installing the kit, point `init` at an existing project folder. Omit the profiles for an interactive suggestion. The command creates no repository and installs no dependencies.

```sh
bin/kit init --dry-run <path>
bin/kit init --profile service --profile telegram <path>
```

| Profile | For | Rules on |
| :--- | :--- | :--- |
| [`base`](profiles/base/) | every project; comes with any other | code, TypeScript, modules, reuse, repository, configuration, testing |
| [`frontend`](profiles/frontend/) | a web app | stack and rendering, Feature-Sliced Design, React, server data, client state and forms, sessions and money, analytics and privacy, interface |
| [`service`](profiles/service/) | an API or a worker | shape, modules, dependency injection, API, access, schema, migrations, data access, reliability |
| [`telegram`](profiles/telegram/) | a Telegram bot; builds on `service`, select both | receiving updates, who is writing, sending, payments |
| [`library`](profiles/library/) | a package others install | public API, packaging |
| [`oss`](profiles/oss/) | a public repository | open source |

[Project setup](profiles/README.md#in-a-repository) keeps profile names in a private `config.json` under `~/.kit/projects/`. By default it leaves the checkout untouched. Add `--guides` for optional documentation drafts. Only the `oss` selection creates a missing `CONTRIBUTING.md`. Adapt drafts to the codebase before adopting them. Personal workflows and skills stay in the installed kit. Keep lint and compiler settings in project configs. For agents without a global installation, use [standalone copies](docs/vendor.md).

## Commands

| `kit` command | What it does |
| :--- | :--- |
| [`install`](docs/install.md) | Add or refresh global rules and skills. |
| [`uninstall`](docs/install.md#undo-an-install) | Remove what install recorded. |
| [`update`](docs/install.md#update) | Move the clone forward to the newest release and refresh what is installed. |
| [`doctor`](docs/checking.md) | Check files and CLI flags without calling a model. |
| [`probe`](docs/checking.md#check-what-reaches-the-model) | Probe a sample repository or the global install with a real request. |
| [`task-dir <task-id> [<project-root>]`](docs/install.md#task-files-stay-out-of-git) | Create a private task folder and print its absolute path. |
| [`init`](profiles/README.md#in-a-repository) | Connect a folder privately. Add `--guides` to draft project documentation. |
| [`vendor`](docs/vendor.md) | Copy the kit and chosen rule profiles into a repository, check for drift or remove them. |
| [`profiles`](profiles/README.md) | List profiles, locate them with `--path` or show active instruction files with `--project`. |
| [`review-cli`](docs/review.md) | Ask another model to review a revision or patch. |
| [`version`](docs/install.md#update) | Show the installed version. |
| [`help`](bin/kit) | Show commands and options. |

Add `--dry-run` to `install`, `uninstall`, `update`, `init` or `vendor` to [preview planned changes](docs/install.md#see-the-changes-first).

The CLI returns `0` on success, `1` on failure and `2` for incorrect usage. A request for changes returns `3`. A command stopped by a signal returns 128 plus the signal's number, such as `130` after Ctrl+C.

## Skills

The kit names no models. Choose roles by capability and look up model names in the tool's own catalog when you assign work.

### Before the work

- [`kit-risk-gate`](skills/kit-risk-gate/SKILL.md) classifies risk as low, medium or high and identifies what needs the owner's approval.
- [`kit-discovery`](skills/kit-discovery/SKILL.md) turns a concept into a decision brief before any code exists.
- [`kit-clarify`](skills/kit-clarify/SKILL.md) selects the depth of the conversation and resolves open decisions.
- [`kit-research`](skills/kit-research/SKILL.md) maps the code a change touches before planning.
- [`kit-roles`](skills/kit-roles/SKILL.md) assigns the writer and reviewer and starts another model.

### During the work

- [`kit-implement`](skills/kit-implement/SKILL.md) takes a task through review and opens the pull request last, only with approval.
- [`kit-stack`](skills/kit-stack/SKILL.md) splits a large change into small pull requests.
- [`kit-evals`](skills/kit-evals/SKILL.md) helps you choose tests and evaluations to match the risk.
- [`kit-experiment`](skills/kit-experiment/SKILL.md) sets bounds on repeated changes and measurements with frozen fixtures.

### At review

- [`kit-review`](skills/kit-review/SKILL.md) guides a model from another family through review with a fixed format for findings.
- [`kit-arch-review`](skills/kit-arch-review/SKILL.md) compares the structure of two revisions using deterministic projections.

### Afterwards

- [`kit-pr-steward`](skills/kit-pr-steward/SKILL.md) helps resolve review findings and failing checks until the pull request is ready.
- [`kit-improve`](skills/kit-improve/SKILL.md) turns an incident or repeated review comment into a lasting fix.

## What it does not do

- `review-cli` provides no sandbox. The tool runs with your permissions.
- It cannot guarantee independence. You choose a reviewer from another model family.
- `probe` cannot prove the model did not read the marker files directly.
- `probe` and `review-cli` share data with the provider of the tool you run. Neither asks for confirmation.
- The presets of the rule profiles are tested with the real linter and compiler. The profiles have not yet been used on a project in production.

## Reference

[Install and uninstall](docs/install.md) · [Check the setup](docs/checking.md) · [Use the kit in a repository](docs/vendor.md) · [Review by another model](docs/review.md) · [What leaves your machine](docs/privacy.md)

## Development

```sh
./scripts/check.sh
./scripts/lint.sh
./scripts/test.sh
```

The first script checks the size of the core rules, skill metadata, skill references in rules and skills, and home folder paths. The second runs ShellCheck and shfmt over the shell code. The third tests the CLI with stubs and calls no model; it runs as many test files at once as the machine has processors, `--jobs N` sets that number and `--serial` runs them one after another. `./scripts/test.sh --quick` runs a smaller selection of cases, for use while editing; `KIT_TEST_TIMING=1` prints how long each case took. The second script needs ShellCheck and shfmt installed. All three run on Linux for every branch push and for pull requests from forks. The tests also run on macOS, with the Bash that ships with the system, on every push to `main`, for pull requests from forks and when started by hand; a branch of this repository is tested on macOS by its author before a push. `tests/presets/run.sh` runs the real linter and compiler over a file for each check the presets promise; it needs the network to install them and runs as a job of its own.

## Licence

[MIT](LICENSE)
