# Data access

Reading and writing through the database client, where two requests can touch the same row at the same time.

## In short

- MUST keep every query behind the module that owns the data
- MUST make related writes one transaction, and keep it short
- MUST hand an effect outside the database to an outbox
- MUST decide what happens when two requests change the same thing
- NEVER build SQL by joining strings
- MUST fetch what is needed, in a bounded number of queries
- MUST size the connections for every copy that runs

## MUST keep every query behind the module that owns the data

A table that five modules query has five sets of rules, and none of them complete.

Bad: the orders module reading the users table directly; the database client injected into a controller
Good: the tables of a subject are read and written by that subject's repositories, grouped by what is changed together and not one per table by reflex, returning that module's own types; other modules ask the module, not the table

Broken when: the database client is used outside a repository, the transaction runner, the outbox or the health check, or a module queries a table that another module owns.
Check context: pull request

## MUST make related writes one transaction, and keep it short

Two writes outside a transaction are two chances to stop in the middle. A transaction held open across a network call holds its locks for as long as that call takes.

Bad: create the order, then reserve the stock, as two calls; an HTTP request or a queue publish inside the transaction
Good: the writes that must succeed or fail together in one transaction, with nothing slow inside it. Where they belong to different modules, the use case runs them through a transaction runner it is given: infrastructure implements it and passes the transaction to each repository, including those behind another module's exported service

Broken when: writes that must succeed or fail together are not in one transaction, or a transaction contains a call to an outside system or waits for one.
Check context: file

## MUST hand an effect outside the database to an outbox

A database change and a message sent elsewhere cannot be made atomic by hoping both succeed.

Bad: commit, then publish the event, and lose it when the process stops in between; publish, then commit, and announce what never happened
Good: the message is written as a row in the same transaction as the change; a worker publishes it and retries until it is acknowledged, taking rows so that two workers do not send the same one; a failure after publishing and before marking the row sends it again, so an effect in our own database is deduplicated in its transaction, and an effect elsewhere needs the receiver's idempotency for as long as it offers it, or an uncertain outcome settled before the retry; sent rows are cleaned up

Broken when: a message, an e-mail or a call that must follow a database change is lost if the process stops right after the commit, or its receiver cannot tolerate receiving it twice. A payment attempt recorded first and reconciled afterwards meets this rule.
Check context: pull request

## MUST decide what happens when two requests change the same thing

"Read, decide, write" is correct only when nothing changes in between. Under the database's default isolation, something can.

Bad: read the balance, check it is enough, write the new balance; a row lock used to protect a rule about rows that do not exist yet, such as two bookings that overlap
Good: chosen on purpose, one of: a constraint in the database; a single statement that checks and changes the same existing row, with the number of rows it changed checked; a version column, the write conditional on the version read, and a retry or a conflict answer when it changed; locks that cover everything the rule depends on; or serialisable isolation with a bounded retry of the whole transaction, which that level requires

Broken when: two transactions running at once can leave the data in a state the rule forbids.
Check context: file

## NEVER build SQL by joining strings

Text that becomes part of a statement is code that the sender of that text wrote.

Bad: a query assembled with string concatenation or interpolation; the raw-query method that takes a plain string, given input from a request
Good: the client's query API; where raw SQL is needed, the parameterised form, with values passed as parameters and identifiers taken from a fixed list in the code

Broken when: text from outside the program becomes part of a SQL string other than through a parameter.
Check context: file

## MUST fetch what is needed, in a bounded number of queries

A query per row is invisible with ten rows and an outage with ten thousand.

Bad: loading whole records to use one field; a query inside a loop over the results of another, where one batch would do
Good: a selection of the fields the caller uses; one query for the list and one for the related rows, or a join; a count asked of the database, not of an array

Broken when: a query runs once per item of another query's result where a bounded batch could fetch the same data, or a handler loads columns it does not use from a table that holds large or sensitive ones.
Check context: file

## MUST size the connections for every copy that runs

Each client has its own pool. The database's limit is shared by every copy, every worker, and the old and new versions during a deploy.

Bad: a client constructed in a service or a handler; a pool of one size multiplied by thirty copies
Good: one client per process, provided by one module and closed on shutdown, after the work in flight; pools sized so that the peak number of copies and workers, with the overlap of a rollout and some room kept for administration, stays under the database's limit; a pooler in front of the database where copies come and go quickly

Broken when: a process creates more than one pool for the same database, or the total at peak can exceed the connections the database allows.
Check context: pull request
