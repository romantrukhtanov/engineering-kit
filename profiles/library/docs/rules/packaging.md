# Packaging

What a user installs is the tarball, not the repository. It is checked as a product of its own.

## In short

- MUST have no runtime dependencies by default
- MUST publish ES modules with types and an exports map
- MUST declare side effects truthfully
- MUST ship a second module format only as a tested product
- MUST test the packed tarball the way a user installs it
- MUST state what environments are supported and test them
- MUST measure size and speed before claiming them
- MUST keep what is tested equal to what is shipped
- PREFER property tests and a reference for algorithms

## Defaults

| Area | Default | Choose otherwise when |
|---|---|---|
| Build | `tsdown`: ES modules and declaration files from the source | the package needs no bundling: the compiler alone |
| Versions and changelog | Changesets: a change file with each pull request, a release pull request, a generated changelog | a single package released rarely: a hand-written changelog and a tag |
| Publishing | from the release workflow, with the registry's trusted publishing and no long-lived token | the registry does not offer it: a token scoped to that one package, held only by the workflow |
| Public API report | a generated report of the exports, or a snapshot test of them, kept in the repository | never without one of the two |
| Size | a size check for each entry point in CI | never for a package that ships to browsers |

## MUST have no runtime dependencies by default

Each dependency of a library becomes a dependency of every user, with its size, its licence and its vulnerabilities. This outranks the reuse map of the base rules: here a small helper written in the package beats a new dependency.

Bad: a helper library pulled in for two functions
Good: the two functions written in the package, and a framework declared as a peer dependency of an adapter package

Broken when: a published package gains a runtime dependency that the owner has not approved, or a core whose stated purpose is not a framework depends on one.
Check context: pull request

## MUST publish ES modules with types and an exports map

The `exports` field is the list of entry points: a path it does not name cannot be imported by the package's name. The `files` field is what goes into the tarball.

Bad: a package with only a `main` field, sources and tests in the tarball
Good: `"type": "module"`; an `exports` map with `types` first in each condition; declaration files built from the source; a `files` list; relative imports written with their file extension

Broken when: a published package has no ES module entry point, no exports map or no types, or its tarball holds sources, tests or configs that neither an entry point, a declared binary nor a source map uses. The README, the licence, required notices and the changelog belong in it.
Check context: pull request

## MUST declare side effects truthfully

`"sideEffects": false` tells a bundler it may drop any file whose exports are unused. A file that registers something or ships styles is then dropped in silence.

Bad: `"sideEffects": false` copied from a template into a package that imports a stylesheet
Good: `false` only when no module does work on import; otherwise the list of files that do; a production build of a small consumer in CI to prove it

Broken when: the field is missing, or it leaves out a file that does work on import, or CI has no production build of a consumer that would notice.
Check context: pull request

## MUST ship a second module format only as a tested product

Two formats are two packages that can disagree, and two copies of the library in one program.

Bad: a CommonJS build added "for compatibility" and never loaded by a test
Good: CommonJS added only when a real user needs it; separate type declarations for `import` and for `require`; both ways of loading run in CI

Broken when: a package publishes a CommonJS build whose types or behaviour are not tested through `require`.
Check context: pull request

## MUST test the packed tarball the way a user installs it

Tests that import the source pass while the package is broken: a file missing from `files`, a wrong path in `exports`, types that do not resolve.

Bad: tests that import `../src` and a publish step that nobody has run
Good: in CI, pack with the workspace's own package manager, install the tarball into an empty project, import every entry point, type-check a small consumer, and assert that calls the types should reject are rejected

Broken when: CI does not install the packed tarball in a clean project, load and type-check every entry point from it and check that an invalid call is rejected by the types, or the packed package.json still contains `catalog:` or `workspace:`.
Check context: pull request

## MUST state what environments are supported and test them

"Works in modern environments" is not a promise anyone can check.

Bad: "supports modern browsers"
Good: the minimum runtime versions and browsers written in the README; the runtime range in `engines`; the browsers in the build target; CI running the tests on the oldest and the newest of each

Broken when: the supported range is not written down, or CI does not run the tests on the stated minimum, and on the oldest and newest version of each peer dependency the package claims to support.
Check context: pull request

## MUST measure size and speed before claiming them

A number in a README that no script produces will be wrong within a few releases.

Bad: "tiny and blazing fast" in the README
Good: a size check for each entry point in CI, and benchmarks in the repository that print the numbers the README quotes

Broken when: documentation states a size, a speed or a comparison that no script in the repository reproduces.
Check context: pull request

## MUST keep what is tested equal to what is shipped

A package rebuilt for publishing is a package nobody tested.

Bad: a build step that runs only at publish time
Good: the release workflow packs once, tests that tarball, and publishes that same file

Broken when: the release workflow publishes anything other than the tarball it packed and tested in the same run.
Check context: pull request

## PREFER property tests and a reference for algorithms

Examples cover the cases you thought of. An algorithm fails on the ones you did not.

Bad: five examples picked by the author of the algorithm
Good: properties that must hold for any input, generated inputs, and a slow, obviously correct implementation that the fast one is compared with

Broken when: code whose correctness depends on an algorithm has no test over generated inputs.
Check context: pull request
