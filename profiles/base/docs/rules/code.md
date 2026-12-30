# Code

Formatting is the formatter's job: Prettier with semicolons, single quotes, a print width of 100 and trailing commas everywhere, one config for the whole repository. Braces on every `if`, no nested ternary, an exhaustive `switch`, no empty `catch` and no `console` are the linter's job: see [enforced.md](enforced.md). What is left here needs judgement.

## In short

- MUST name things by what they hold or do
- NEVER leave a silent error path
- MUST turn an unknown thrown value into an Error at the boundary
- NEVER put personal or secret data into an error, a log or a report
- MUST spell words out and name a file after its export
- PREFER one job per function and early returns
- NEVER comment what the code says
- MUST put each property of an object on its own line

## MUST name things by what they hold or do

A reader should not open the body to learn what a name means.

Bad: `data`, `res`, `item`, `tmp`, `next`, `check()` that also writes
Good: `uploadedFiles`, `isExpired`, `mapRowToInvoice`, `checkQuota()` that only reads

Broken when: a new local is named data, res, val, tmp, item, obj, next or prev, a boolean does not start with is, are, has, can or should, a boolean is named by what is absent, or a function's verb does not match what its body does. A single letter is allowed only as the parameter of a map, filter or find callback, a loop index, a coordinate, a type parameter and the translation function `t`. A name fixed by the platform, a framework or a library is exempt.
Check context: file

## NEVER leave a silent error path

A failure is reported, rethrown or returned as a value. Nothing else.

Bad: `catch {}` or `catch (thrown) { return null }` with no report
Good: `catch (thrown) { reportError(toError(thrown)); return failedResult }`

Broken when: a catch block or a rejected promise handler neither rethrows, returns an error value nor reports the error.
Check context: file

## MUST turn an unknown thrown value into an Error at the boundary

Anything can be thrown. Code past the boundary deals with `Error` only.

Bad: `catch (thrown) { log(thrown.message) }`
Good: `catch (thrown) { const error = toError(thrown); ... }`

Broken when: code reads a property of a caught value before converting it to an Error, or passes the raw value to anything other than the converter or a rethrow.
Check context: file

## NEVER put personal or secret data into an error, a log or a report

Errors travel: to logs, to a reporting service, to a screenshot in an issue. An Error made from a failed request can carry the request.

Bad: `new Error('Cannot charge ' + cardNumber)`, logging a whole request or response
Good: an identifier that lets you find the record, and fields from a list known to be safe

Broken when: an error message, a log line or a report includes a credential, a token, or a person's data beyond an opaque id, or passes on an object whose fields were not chosen.
Check context: file

## MUST spell words out and name a file after its export

Abbreviations save typing once and cost every reader.

Bad: `usrCfg`, `uid`, `helpers.ts` exporting `formatPrice`
Good: `userConfig`, `userId`, `formatPrice.ts` exporting `formatPrice`

Broken when: a new name shortens a word, other than an abbreviation a dictionary or the field's own documentation uses (`id`, `url`, `html`), or a file with one export is named differently from it. An `index.ts` and a file a framework requires by name are exempt.
Check context: file

## PREFER one job per function and early returns

A function that needs "and" in its description is two functions. Guard clauses first, the main path unindented last.

Bad: a 90-line function that validates, maps, saves and notifies
Good: four named steps, composed by one short function

Broken when: a new function has more than 50 lines of logic, a file more than 300, or the main path sits inside two or more levels of `if`. Markup, tables of data and type declarations do not count.
Check context: file

## NEVER comment what the code says

No comment by default. A needed comment is one short line on why. It changes or goes in the same edit as its code.

Bad: `// increment the counter` above `counter++`
Good: `// The API counts pages from 1`

Broken when: a comment restates the next line, spans several lines to retell a function, or describes behaviour the code no longer has. Documentation of a public API, with its example, is not a comment in this sense.
Check context: file

## MUST put each property of an object on its own line

An object with two or more properties is a list. A list reads top to bottom, and a change to it touches one line.

Bad: `translate('progress', { current, total })`
Good: the same call with a line break after `{`, each property starting a line of its own, and `}` on its own line

Broken when: an object literal with two or more properties has two of them on one line, or a property on the line of a brace. Destructuring patterns and imports stay as the formatter prints them.
Check context: file
