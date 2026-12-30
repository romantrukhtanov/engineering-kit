# Starting a repository

Read this on setup, when adding a part and when refreshing profiles.

## Use the project's layout

Inspect package scripts, workspace definitions, CI and config inheritance before choosing paths. Keep existing ESLint, Oxlint, TypeScript and Prettier configs where the project loads them, including under `src/`. Avoid adding a second linter or a competing root config.

- For a single package, put settings directly in configs beside `package.json`. Keep reference presets in the global kit. Do not create `src/tooling/` or `tooling/`. For example, use `tsconfig.json`, `.oxlintrc.json` and `prettier.config.mjs`.
- For a workspace, reuse shared config packages such as `packages/typescript-config` and `packages/eslint-config`. Keep overrides in the consuming app or package. Share formatting settings where possible. Scope service exceptions to service files.
- Only for standalone projects using `kit vendor --with-tooling`, extend `tooling/typescript/base.json` and apply the Oxlint presets in the existing root config or use the generated starter. Existing managed installs keep this layout.

On setup and refresh, compare [the checks](enforced.md) with effective settings for a representative source file in each affected package. Use the project's installed tools, for example `tsc --showConfig -p <package>` and, for ESLint, `eslint --print-config <file>`. Check inherited rules, overrides, ignored files and the commands CI actually runs. With Oxlint, inspect the active presets and test the relevant rules with a failing example. Check formatting with the project's formatter.

For an existing project, report missing checks with the affected files and propose minimal edits. Keep recorded departures. Leave configs untouched during refresh. Report anything you could not verify. After approved edits, run the package checks and confirm the failing example is caught.

## The first steps

A new repository is built in this order. Each step is a commit of its own where the owner has asked for commits.

1. Run `kit init --profile <name> [--profile <name> ...] <path>` to record the selected profiles privately on this machine. Only request `--guides` when the owner wants repository drafts. For an existing standalone install, keep using `kit vendor`.
2. `docs/architecture.md`, filled in: parts, responsibilities, stack, the departures, and an empty patterns table.
3. The workspace, before any code: its manifest, the catalog, the pinned runtime, the lockfile.
4. The tools in the project's layout: the formatter, the linter with type-aware checks, each part's compiler config, the test runner, and the scripts `check`, `lint`, `typecheck`, `test` and `build`.
5. CI that calls those scripts.
6. The first part, with one real test.
7. The first pattern: when the first piece of real behaviour is reviewed and merged, name it in the patterns table as the reference for its kind.

## Write for a clean checkout

When asked to document the project, inspect manifests, CI jobs, tests and representative implementations first. Adapt the root instructions and relevant topic guides to actual packages and tools. Add a contributor guide only for open source or an explicit team need. Remove draft notices after verifying the content. Use project terminology, tested commands and real examples. Keep personal workflows, private paths, installation instructions for agent tools and internal profile names out of the project. Preserve existing project decisions. Explain any unresolved choice without presenting it as settled.

Link each topic from the contributor guide or root instructions. Add a short local AGENTS.md where a package has different boundaries, runtime constraints or checks. Keep shared rules at the root. Verify that a contributor without your global environment can find the checks and constraints.

## Defaults

Each default has a condition for choosing otherwise. A project records what it chose in the stack table of `docs/architecture.md`.

| Area | Default | Choose otherwise when |
|---|---|---|
| Package manager | pnpm workspaces, shared versions in its `catalog` | the platform you deploy to requires another |
| Task runner | Turborepo, once there are two packages | a single package: plain scripts are enough |
| Runtime | the current Node LTS, pinned in one place | the target is another runtime |
| Language | TypeScript, strict, as in [typescript.md](typescript.md) | never for new code |
| Formatter | Prettier, as in [code.md](code.md) | preserve existing formatting boundaries in a workspace |
| Linter | Oxlint with type-aware checks | keep the existing linter, or use ESLint with typescript-eslint when a required plugin needs it |
| Compiler settings | apply the [compiler checks](enforced.md) to each part | record any departure in the architecture page |
| Unused code | Knip, run in CI: unused files, exports and dependencies | never without a replacement that reports the same three |
| Tests | Vitest; Playwright for flows in a real browser | the framework ships its own runner |
| Git hooks | Lefthook: format and lint the staged files before a commit | the hook takes more than a few seconds: move the slow check to CI |
| Schemas | `zod`, one schema library for the whole repository | never two |

## The `check` script

`check` is the feedback an agent works by, so it must be fast and complete: the formatter in check mode, the linter with the type-aware rules, the compiler for each part, and the architecture linter where a part has one. With incremental compilation it runs in about a second on a small project. Keep the build, the unused-code tool and the tests out of it: they have scripts of their own.

## Things that are easy to miss

- The linter's type-aware rules need their backend package, `oxlint-tsgolint`, installed beside the linter. Without it the linter stops with a message that names the package.
- A package manager that blocks install scripts by default needs the git hooks tool allowed explicitly.
- The unused-code tool runs after the framework has generated its types, and needs the entry points of the framework and of your own tooling named in its config.
- The end-to-end runner has its own switch that fails a run when a focused test was left in: turn it on in CI.
- Generated output is ignored by the formatter and the linter. Types that a framework generates are generated before the compiler runs and are included in what it checks.
- The architecture linter runs with its recommended rules, and the rule against wildcard exports from a slice switched on explicitly.
- The compiler target of the tests is chosen for the APIs the tests use.
- In a mixed workspace, check that a service exception never reaches web or library files.
