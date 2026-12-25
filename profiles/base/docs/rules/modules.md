# Modules

A module is a file, or a folder with an `index.ts`. Modules nest. The linter rejects import cycles, and the unused-code tool reports exports nobody imports: see [enforced.md](enforced.md). A cycle means two modules are one module, or share a third: merge them or move what both need below them, and never hide one behind a dynamic import.

## In short

- MUST import a module through its index.ts
- MUST export only what outside code uses, by name
- NEVER create a folder for a one-file module
- NEVER name a folder by kind
- MUST export whole operations, not steps
- MUST keep dependencies pointing one way

## MUST import a module through its index.ts

Reaching into another module's files couples you to its insides.

Bad: `import { parseRow } from '../table/lib/parseRow'`
Good: `import { parseTable } from '../table'`, written as the project's module resolution requires: `'../table'` under a bundler, `'../table/index.js'` under Node's own resolution of ES modules

Broken when: a file imports a path inside another module's folder other than that module's index. Files of the same module import each other directly. A one-file module is its own public API. An architecture's documented extra entry point, such as a cross-import file, counts as an index.
Check context: pull request

## MUST export only what outside code uses, by name

Every export is a promise to keep it working.

Bad: `export * from './parseRow'` in index.ts
Good: `export { parseTable } from './parseTable'`

Broken when: an index.ts uses `export *`, or exports a member that nothing imports. The entry points of a published package and what a framework or the app's shell loads are used from outside the repository's code and are exempt.
Check context: pull request

## NEVER create a folder for a one-file module

A folder appears with the module's second file.

Bad: `formatDate/index.ts` holding the only function
Good: `formatDate.ts`

Broken when: a folder's whole tree holds one source file besides its index.ts. The root of a package, and a slice or a segment of an architecture the project has adopted, are exempt.
Check context: folder

## NEVER name a folder by kind

A folder named by subject tells you what is in it. A folder named by kind grows until nobody knows.

Bad: `src/utils/formatPrice.ts`, `src/hooks/usePrice.ts`, `src/types/price.ts`
Good: `src/price/formatPrice.ts`, `src/price/usePrice.ts`

Broken when: a new folder is named utils, helpers, hooks, types, common or misc. Two exceptions: the fixed segment names of an architecture the project has adopted, and a package whose whole purpose is shared helpers, which is then split by subject inside.
Check context: folder

## MUST export whole operations, not steps

Callers should not have to chain a module's internal steps in the right order.

Bad: `validate(input); const row = normalize(input); save(row)` in every caller
Good: `saveRow(input)`

Broken when: three or more callers repeat the same sequence of calls into one module, in an order that must not change.
Check context: pull request

## MUST keep dependencies pointing one way

Lower layers know nothing of higher ones: domain code does not import the framework, the transport or the user interface that call it.

Bad: a pricing function importing a React hook or an HTTP client
Good: the pricing function takes plain values, and the caller wires it to the hook or the client

Broken when: a module that holds rules of the domain imports a framework, a database client, a network client or a user interface module. A hook or an adapter that only connects such a function to state or to a transport is not a domain module, and sits beside it.
Check context: file
