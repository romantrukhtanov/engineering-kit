# React

The linter enforces the rules of hooks, effect dependencies, list keys, state set inside an effect, and component files that export only components: see the base profile’s `docs/rules/enforced.md`. What is left here needs judgement.

## In short

- MUST keep product rules out of components
- NEVER use an effect to derive state
- MUST show the user every state remote data can be in
- MUST contain a failure to the part that failed
- MUST export only components and types from a component file
- PREFER leaving memoisation to the React Compiler
- PREFER composition to configuration
- MUST name an event prop on* and its handler handle*

## MUST keep product rules out of components

Components compose. Models decide. A rule buried in JSX cannot be tested without rendering.

Bad: a component that computes a discount inline
Good: a pure `calculateCartTotals()` in `model`, a `useCartTotals()` hook that feeds it state, and a component that renders the result

Broken when: a component's body holds a business rule, such as pricing, permissions or validation, instead of calling a hook or a function of the model.
Check context: file

## NEVER use an effect to derive state

An effect that sets state from props or other state renders twice and can show a wrong frame between.

Bad: `useEffect(() => setFullName(first + ' ' + last), [first, last])`
Good: `const fullName = first + ' ' + last`

Broken when: an effect only computes a value from props or state and stores it, or an effect runs code that belongs in an event handler. Effects are for synchronising with something outside React.
Check context: file

## MUST show the user every state remote data can be in

Users see all of them, usually on a slow phone.

Bad: a list that renders nothing while loading and nothing on error
Good: a placeholder for the first load; an empty state with a next step; an error with a retry when there is nothing to show; and when a refresh fails, the data already on screen stays, with a notice

Broken when: a screen that shows remote data has no rendering for the first load, for no data, or for failure, either in the component or in a boundary above it, or throws away data it already had because a refresh failed.
Check context: pull request

## MUST contain a failure to the part that failed

One component that throws should not blank the page.

Bad: one boundary at the root, so any failure replaces the whole app
Good: an error boundary around each route and around each independent block, with a fallback that offers a way forward; a suspense boundary with a placeholder where code or data is loaded lazily. A boundary catches errors thrown while rendering. A failure in an event handler or in a promise is caught where it starts.

Broken when: a route has no error boundary between it and the root, a lazily loaded part has no fallback, or code relies on a boundary to catch a failure from an event handler or an unawaited promise.
Check context: pull request

## MUST export only components and types from a component file

It keeps fast refresh working where the tooling depends on it, and one thing per file. The linter's check for this is a heuristic and misses some cases.

Bad: `Button.tsx` that also exports `useButtonState` or a helper function
Good: `useButtonState.ts` beside `Button.tsx`

Broken when: a file that exports a component also exports a value that is not a component. Exports that a framework reads from a route file by name are exempt.
Check context: file

## PREFER leaving memoisation to the React Compiler

Where the compiler is on, it memoises what it can, and hand-written memoisation hides the places it could not. Memoisation is an optimisation in either case: code must stay correct if a cached value is recomputed.

Bad: `useCallback` around every handler out of habit
Good: plain functions; `useMemo`, `useCallback` or `memo` where a measurement, an effect's dependency or an outside API needs a stable identity, with a comment saying which

Broken when: new code in a project with the compiler on adds manual memoisation without a comment naming the reason.
Check context: file

## PREFER composition to configuration

A component with fifteen boolean props is five components.

Bad: `<Card hasHeader hasFooter isCompact withBorder />`
Good: `<Card><CardHeader /><CardBody /></Card>`

Broken when: a component grows a prop whose only job is to switch a part of its own markup on or off.
Check context: file

## MUST name an event prop on* and its handler handle*

The pair tells apart what a component is told and what it does about it.

Bad: `<Dialog close={closeDialog} />`
Good: `<Dialog onClose={handleClose} />`

Broken when: a prop that is called when something happens does not start with on, or a named function a component declares only to handle an event does not start with handle. Inline functions, state setters and callbacks passed straight through keep their names. Props that return what to render are not events.
Check context: file
