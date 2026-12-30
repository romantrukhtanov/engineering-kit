# Repository

A project is a workspace from its first commit, even with one package in it. The second part, a site, a bot, a shared library, arrives sooner than expected, and moving code into a workspace later costs more than starting in one.

## In short

- MUST declare a dependency where it is imported
- MUST keep one version of a library in the repository
- MUST import a package through its entry points
- MUST keep contracts between parts in a package of their own
- MUST have one fast `check` script, and run it after each batch of edits
- MUST gate a merge with checks that also run on a laptop
- MUST keep secrets out of the repository and out of the client

## Layout

```text
apps/        things that are deployed or run: a site, a bot, a worker, a docs site
packages/    things that are imported: domain logic, contracts, UI, shared helpers, tool configs
docs/        architecture, decisions, rules
```

An app depends on packages. A package never depends on an app, and an app never imports another app. Starting a new repository, and the default tools, are in [bootstrap.md](bootstrap.md).

## MUST declare a dependency where it is imported

A package that works only because a sibling installed something breaks when published or moved.

Bad: `packages/price` importing `zod` that only the root lists
Good: `zod` in `packages/price/package.json`, its version from the catalog

Broken when: a package imports an external package, or another package of the workspace, that its own package.json does not list. Relative imports and the runtime's built-in modules need no entry.
Check context: file

## MUST keep one version of a library in the repository

Two majors of one library mean two sets of types that do not fit each other.

Bad: two majors of one library in two apps, a version typed into each package.json
Good: one caret range in the catalog, `catalog:` in each package that uses it, `workspace:` for packages of the repository, and the lockfile committed

Broken when: a direct external dependency is not `catalog:` backed by a caret range, a dependency on a package of the repository is not `workspace:`, or the lockfile is missing or out of date. A published package's peer dependency states the range it was tested with. A named catalog may hold a second major for a migration recorded in `docs/architecture.md`, or to test a supported peer range.
Check context: pull request

## MUST import a package through its entry points

A deep import reaches past the contract, and breaks when the package rearranges itself.

Bad: `import { parse } from '@scope/core/src/parse'`
Good: `import { parse } from '@scope/core'`, with the entry points declared in `exports`

Broken when: code imports a path inside another package that its `exports` does not declare.
Check context: pull request

## MUST keep contracts between parts in a package of their own

When a site, a bot and an API speak to each other, the shapes they exchange belong to none of them.

Bad: the bot importing a type from the site's source
Good: `packages/contracts` with the schemas, and the types derived from them, imported by both

Broken when: a package depends on an app, an app imports from another app, or the same request or event shape is declared in two places.
Check context: pull request

## MUST have one fast `check` script, and run it after each batch of edits

Most rules about code are enforced by a tool. A check that takes seconds turns a rule into one line of feedback at the moment it is broken, instead of a file to read beforehand or a comment in review.

Bad: writing a whole feature and running the linter at the end; a `check` that takes a minute, so nobody runs it
Good: `check` runs the formatter, the linter with its type-aware rules and the compiler in a second or two; it is run after each coherent batch of edits, and what it reports is fixed before going on

Broken when: the repository has no `check` script, the script takes long enough that it is skipped, or work is reported as done while `check` fails.
Check context: pull request

## MUST gate a merge with checks that also run on a laptop

A check that exists only in CI is discovered after the push.

Bad: a lint step written only in the CI file, with flags nobody can run locally
Good: `lint`, `typecheck`, `test` and `build` are scripts of the repository, and CI calls those scripts

Broken when: a check that can fail a pull request cannot be run locally with one script of the repository.
Check context: pull request

## MUST keep secrets out of the repository and out of the client

A secret in git is public forever. A secret in a browser bundle is public now.

Bad: a token in a test fixture; a server key imported by a component
Good: an environment module that parses and validates variables once at start, as in [configuration.md](configuration.md), and a rule that client code cannot import the server's part of it

Broken when: a credential appears in code, a fixture, a commit or a log, or server-only configuration is importable from code that ships to a browser.
Check context: pull request
