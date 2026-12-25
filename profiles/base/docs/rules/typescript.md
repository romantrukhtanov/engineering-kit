# TypeScript

The compiler and the linter enforce the mechanical part: strict mode, no `any`, no `!`, no `as` except `as const`, named exports only, every promise handled. That list is in [enforced.md](enforced.md), and you do not need to read it to follow it: the tools tell you. What is left here needs judgement.

## In short

- MUST parse data that crosses a boundary
- MUST model states so that an impossible one cannot be written
- PREFER a union of literals to an enum
- MUST give every rejection an owner
- PREFER inference inside and explicit types at the edge

## MUST parse data that crosses a boundary

Types describe what the code expects. Only a parser proves what arrived.

Bad: `const config: Config = JSON.parse(text)`
Good: `const config = configSchema.parse(JSON.parse(text))`

Broken when: a value from the network, a file, storage, an environment variable, a URL, a message or user input is used without a run-time check, whatever type it was annotated or inferred with.
Check context: file

## MUST model states so that an impossible one cannot be written

Two booleans make four states. Usually three are real.

Bad: `{ isSubmitting: boolean; isSubmitted: boolean; receipt?: Receipt }`
Good: a union of `{ status: 'editing' }`, `{ status: 'submitting' }` and `{ status: 'submitted'; receipt: Receipt }`

Broken when: a type can hold a combination of fields that the code treats as impossible.
Check context: file

## PREFER a union of literals to an enum

A union of string literals needs no import, narrows in a `switch` and adds no code at run time.

Bad: `enum Status { Ready, Failed }`
Good: `type Status = 'ready' | 'failed'`

Broken when: new code declares an enum.
Check context: file

## MUST give every rejection an owner

The linter catches a promise nobody awaits and an async function handed to a callback typed to return nothing. It cannot follow a promise into a callback whose result is merely discarded, or tell whether the handler at the top does anything.

Bad: `queue.push(async () => { await send(message); })` where the queue ignores what the callback returns; `.catch(() => {})`
Good: the failure is handled inside the callback, or by whoever runs it; at the top of every chain something reports the error and tells the user or the caller

Broken when: a rejection can reach a place where nothing awaits, catches or reports it, including an async callback whose caller discards its result.
Check context: file

## PREFER inference inside and explicit types at the edge

A function's exported signature is a contract. Its locals are not.

Bad: `const total: number = sum(prices)` and an exported function with no return type
Good: `const total = sum(prices)` and `export const getTotal = (prices: Price[]): Money => ...`

Broken when: an exported function has no declared return type, or a local repeats a type the compiler already infers. A component, and a function whose value is its inferred type, such as a factory of schemas or of query options, are exempt.
Check context: file
