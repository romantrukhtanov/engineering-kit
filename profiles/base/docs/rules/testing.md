# Testing

Choose the level first. Most behaviour is proved by a test of one module through its public API. A browser or end-to-end test is for a flow a user cannot live without. The linter rejects focused and skipped tests of the unit runner. The end-to-end runner needs its own switch against a focused test, turned on in CI, and a skipped end-to-end test needs its reason beside it.

## In short

- MUST test through the module's public API
- MUST fake only the outside world
- MUST see the test fail first
- NEVER weaken a test to make it pass
- NEVER write a test that decides nothing
- MUST write a test as an action and its result
- MUST cover the edges a reviewer would ask about
- NEVER leave a flaky test in the suite

## MUST test through the module's public API

A test that knows the insides breaks on every refactor and proves nothing about the contract.

Bad: a test importing `./internal/parseRow`
Good: `parseTable.test.ts` beside `index.ts`, calling `parseTable`

Broken when: a test imports a file of a module other than the one it sits in, except through that module's index.ts, or lives in a `__tests__` folder away from the code. A file with logic of its own is a one-file module: its test sits beside it and calls its exports.
Check context: file

## MUST fake only the outside world

Fake the network, third-party services, time, randomness and error reporting, once, in a shared harness. Your own logic runs for real. A thin adapter of your own that only wraps such an outside system may be replaced at that boundary.

Bad: `vi.mock('../price/formatPrice')`
Good: one shared fake of the payment service, used by every test

Broken when: a test replaces a module of this repository that holds logic, instead of an external dependency or the adapter around one.
Check context: file

## MUST see the test fail first

A test that has never failed has never been shown to check anything.

Bad: a test for a bug fix that also passes without the fix
Good: the failing run, then the change, then the passing run, both shown in the pull request

Broken when: a pull request that fixes a defect or adds behaviour does not show the same test failing without the change and passing with it. A test that pins down existing behaviour before a refactoring is the exception: it passes from the start.
Check context: pull request

## NEVER weaken a test to make it pass

The test was the specification. Changing it changes what is promised.

Bad: a loosened assertion, a deleted case, a wider tolerance, a skip
Good: fix the code, or change the specification first and say so

Broken when: a pull request loosens an assertion, deletes a case, widens a tolerance or skips a test so that it passes. When the owner has approved a change of the contract, the old cases are replaced by cases for the new contract, not removed. Make a slow test faster, never weaker.
Check context: pull request

## NEVER write a test that decides nothing

Each test must be able to fail for a reason someone cares about.

Bad: `expect(DEFAULT_LIMIT).toBe(10)`, a snapshot of markup, a test of a third-party library
Good: a `test.each` table over the cases of the limit rule

Broken when: a new test asserts a constant or config as written, a markup snapshot, a style or class name, or a pass-through helper. The same scenario may be checked once more at another level, such as in a browser, when that level can fail on its own.
Check context: file

## MUST write a test as an action and its result

The title is what a failing run prints. It should say what broke.

Bad: `it('works')`
Good: `test('submit with an empty email → shows an error')`, with arrange, act and assert separated by blank lines

Broken when: a title does not name both the action and the result, or a test asserts the results of several unrelated actions.
Check context: file

## MUST cover the edges a reviewer would ask about

The happy path rarely holds the bug.

Bad: one test with a valid input
Good: empty input, the boundary value on each side, a malformed input, and the failure of each dependency

Broken when: new behaviour with a limit, a parser or an external call has no test for its boundary, its rejected input or its failure.
Check context: pull request

## NEVER leave a flaky test in the suite

An intermittent failure is a defect in the test or in the code. Rerunning until green hides which.

Bad: a retry wrapper, a longer sleep
Good: wait for the condition, control time and randomness, and find the race

Broken when: a test depends on a fixed sleep, on the order of other tests, on the wall clock or on the network, or is retried to pass.
Check context: pull request
