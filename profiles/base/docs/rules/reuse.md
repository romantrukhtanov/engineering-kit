# Reuse before you write

Small helpers are where a codebase quietly duplicates itself: the same clamp, the same sleep, the same "is this a plain object" written again in each corner. Before writing one, look in this order.

1. **The platform.** The language and the runtime already do it.
2. **What the project already depends on.** The map below names the usual choices.
3. **The project's shared packages.** Someone here already wrote it.
4. **Write it**, small, in the place the table further down names.

A published library keeps its own rule first: no runtime dependency without approval. There a small helper written inside the package beats a new dependency, and the map is a list of what not to rewrite in the apps.

## In short

- MUST look before writing a helper
- NEVER bring in a second library for a need the first one covers
- MUST check a library before proposing it
- MUST put a helper of your own where the next person will look
- MUST keep a generic helper free of the domain

## MUST look before writing a helper

A helper that exists twice will drift apart, and the bug gets fixed in one copy.

Bad: a new `sleep`, `clamp`, `debounce`, `isPlainObject` or `useMediaQuery` in the file that needs it
Good: the import from the map or from the shared package

Broken when: a pull request adds a function or a hook that the platform, a dependency the package already has, or a shared package it may depend on already provides with the same behaviour. Only count what the importing package can use without a new dependency and within its own rules on dependencies.
Check context: pull request

## The map

Defaults, not a fence. A library enters the project only with the owner's approval, and only when the first real use arrives. What a project chose instead of a default goes in `docs/architecture.md`.

| Need | Default |
|---|---|
| Collections and objects: `chunk`, `groupBy`, `uniq`, `pick`, `omit`, `range`, `sum`, `isEqual` | `es-toolkit` |
| Function helpers: `debounce`, `throttle`, `memoize`, `once`, `retry` | `es-toolkit` |
| Numbers: `clamp` | `es-toolkit` |
| Guards: `isPlainObject`, `isNotNil`, `invariant`, `assert` | `es-toolkit` |
| Promises: `delay`, `timeout`, `withTimeout`, `Semaphore`, `Mutex` | `es-toolkit` |
| Cancelling work | `AbortController`, `AbortSignal.timeout()` and `AbortSignal.any()` from the platform |
| Ids | `crypto.randomUUID()` from the platform; in a browser it needs a secure context |
| Copying plain data deeply | `structuredClone()` from the platform; it throws on a function and drops the prototype of a class instance |
| Formatting dates, numbers, money, lists, plurals and relative time | `Intl` from the platform |
| Date arithmetic and time zones | `date-fns`, with its time zone companion package where named zones are needed: one date library for the whole repository. Keep a calendar date and a moment in time as different types, and name the zone |
| Parsing and validating data at a boundary | one schema library for the whole repository; `zod` by default |
| Class names | `clsx`, with `tailwind-merge` where Tailwind classes can conflict |
| Reading the latest props and state from inside an effect without re-running it (React) | `useEffectEvent` from React; call it only from effects, never pass it around |
| Server state: fetching, caching, retries, invalidation (React) | TanStack Query |
| Common DOM and browser hooks: media query, element size, intersection, outside click, storage | first the UI library the project uses; else one hooks package for the whole repository, checked as the rule below asks |
| Forms (React) | React Hook Form |
| Client store (React) | Zustand |

`es-toolkit` has no dependencies and is built for tree shaking. What an import really adds to a bundle is measured, not assumed.

## NEVER bring in a second library for a need the first one covers

Two libraries for one job mean two APIs to know and two copies in the bundle.

Bad: one library's debounce in one file and another library's in the next
Good: the one the repository already uses, everywhere

Broken when: a pull request adds a dependency for a job that a dependency of the repository already does.
Check context: pull request

## MUST check a library before proposing it

A package is code you now maintain without having written it.

Bad: a package added because a search returned it first
Good: its last release is recent, its issues are answered, its licence fits, it ships types, it can be tree-shaken, and its own dependencies are few

Broken when: a pull request proposes a dependency without stating its licence, when it was last released, what it depends on and what it adds in size.
Check context: pull request

## MUST put a helper of your own where the next person will look

Written at the first use, in the module that needs it. Moved when a second module needs it, not before.

Bad: `shared/formatDuration.ts` used by one screen; the same `formatDuration` in two apps
Good: the helper beside its only user, then moved up one row of this table when the next user appears

| Used by | Lives in |
|---|---|
| one module | a file in that module |
| several modules of one app or package | that app's or package's shared code, in a folder named by subject |
| several apps or packages | a shared package of the repository, split by subject, with an index.ts |
| several repositories | a library of its own, with its own tests and releases |

Broken when: a helper used in one place sits in shared code, or the same helper exists in two places.
Check context: pull request

## MUST keep a generic helper free of the domain

A helper that knows about prices, users or documents is a domain module in the wrong place.

Bad: `formatInvoiceDate.ts` in the package of generic helpers
Good: `date/formatDate.ts` there, and `invoice/formatInvoiceDate.ts` in the domain, calling it

Broken when: code in a package or a layer of generic helpers names a concept of the product. Packages that exist for the domain, such as contracts or the domain logic itself, are named after it and are not meant here.
Check context: file
