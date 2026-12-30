# Public API

A library is its public API. Everything a user can import, call, pass or catch is a promise, and breaking one breaks someone you will never hear from.

## In short

- MUST treat every export as a contract
- MUST follow semantic versioning against the documented contract
- MUST deprecate before removing
- MUST design the smallest API that does the job
- NEVER let the library act on its own
- MUST make failures something a caller can handle
- MUST keep the core free of the environment
- MUST document what is exported, with a runnable example

## MUST treat every export as a contract

Whatever is reachable from an entry point will be used, including what you thought was internal.

Bad: an export added in passing, noticed by nobody
Good: a report of the public API, or a snapshot test of the exports, kept in the repository and reviewed like code, so that a release can be compared with the one before it

Broken when: the repository has no report or snapshot of the public API, or a pull request changes it without the owner's approval, or exports something that no documented use needs.
Check context: pull request

## MUST follow semantic versioning against the documented contract

The contract is what the documentation and the types promise. A patch restores it: it fixes behaviour that contradicted the documentation. A minor adds to it. A major changes or removes part of it: a removed export, a narrower input, a wider output, a changed documented default, a new required option, a raised minimum runtime.

Bad: a documented default changed in a patch release
Good: the old behaviour kept, the new one behind an option, the default changed in the next major with a migration note

Broken when: a stable release breaks code that relied on documented behaviour without a major bump, or adds or deprecates public functionality in a patch. Before the first stable release, say in the README which part of the version signals a breaking change, and keep to it.
Check context: pull request

## MUST deprecate before removing

A removal with no warning turns an upgrade into an investigation.

Bad: an export deleted in the release that replaces it
Good: mark it deprecated with what to use instead, keep it working for at least one minor release, remove it in a major, list it in the migration notes

Broken when: an export of a stable release disappears without having been marked deprecated in an earlier release.
Check context: pull request

## MUST design the smallest API that does the job

What is not exported can be changed freely. An option added is an option supported forever.

Bad: an options object with twelve flags added "in case"
Good: one function with the two options real users asked for, and an escape hatch only when a real case needs it

Broken when: a new export or option has no use in the documentation, the examples or the tests.
Check context: pull request

## NEVER let the library act on its own

A library is a guest in someone's program. It does no input or output the caller did not ask for, changes no global state, and starts no work at import time.

Bad: `console.warn` inside the core, a reporter client in a package, a listener attached on import, a patched prototype
Good: throw a typed error, return a result, or call an `onError`, a logger or a clock that the caller passes in

Broken when: library code writes to the console, sends data anywhere, reads configuration from the environment, changes a global, or has an effect when imported. Calling the language's built-ins is fine, and an adapter does the input and output that is its stated job.
Check context: file

## MUST make failures something a caller can handle

A string in a thrown `Error` is an API nobody can depend on.

Bad: `throw new Error('bad input')`
Good: an error class or a result with a stable `code`, where the problem is, and a message that says what to change; the caller's data is not copied into the message

Broken when: a public function can fail in a way its documentation does not name, or callers must match a message to tell failures apart.
Check context: file

## MUST keep the core free of the environment

The same core should run in a browser, on a server, in a worker and in a test with no setup.

Bad: `window`, `document`, `process` or `fs` in the core package
Good: the core takes what it needs as arguments, and a thin adapter package binds it to an environment or a framework

Broken when: the core imports or references an API that only a browser, only Node or only a framework has, and that is not its stated purpose. The core is type-checked with only the libraries and ambient types of its stated targets, and its tests run in each runtime it claims.
Check context: file

## MUST document what is exported, with a runnable example

An export nobody can find out how to use does not exist.

Bad: an export whose only documentation is its name
Good: a doc comment on each export saying what it does, what it throws and one example, and examples that the checks compile. This is documentation, as long as it needs to be, not a code comment.

Broken when: an exported function, class or component has no description or no example, an exported type has no description, or an example is not type-checked and, where the test environment allows, run.
Check context: pull request
