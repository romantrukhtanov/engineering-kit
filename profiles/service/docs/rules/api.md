# The API of a service

What comes in, what goes out, and how a failure is told. The schemas are the same ones the clients use: they live in the contracts package.

## In short

- MUST validate every input with a schema before it is used
- NEVER return a database record as a response
- MUST answer every failure in one documented shape
- NEVER leak the inside of the service in an error
- MUST make a change to the API that old clients survive
- MUST bound every list, payload and upload

## MUST validate every input with a schema before it is used

Types describe what the code expects. Only a parser proves what arrived, and anyone can call the API without the client.

Bad: a body parameter whose type is declared and never checked; a path or query parameter trusted to be a number; a header read raw
Good: each part of the request that a handler or a guard reads is parsed by a schema bound to it explicitly: the body, the query and the path parameters through the service's one validation pipe; a header through a parameter decorator of the service's own that parses it, or in the guard that first uses it, since the framework does not run pipes for its plain header decorator. One policy for unknown fields, and one shape of validation error

Broken when: a handler or a guard reads a part of the request that no schema parsed, or new code validates in a second way.
Check context: file

## NEVER return a database record as a response

A record has columns the client must not see, and a shape that changes with every migration.

Bad: a controller that returns what the repository returned
Good: a response schema in the contracts package, and a mapper from the record to it, so that a new column is private until someone adds it on purpose

Broken when: a handler returns an ORM record, or a response contains a field the response schema does not name.
Check context: file

## MUST answer every failure in one documented shape

A client can only handle errors it can tell apart.

Bad: sometimes a string, sometimes `{ message }`, sometimes the framework's default; a 500 for a missing record
Good: wherever a body is allowed, one error body with a stable machine-readable `code`, a human message and, for validation, the fields at fault: the problem details format is the default shape. The status that matches: 400 for input that is malformed or fails its schema, unless the project recorded that it uses 422 for the latter; 401 with its authentication challenge header when there is no valid identity; 403 when the identity may not do this; 404 for what is absent or must look absent; 409 for a conflict with the current state; 429 when limited; 503 when something the service needs is unavailable. One exception filter produces it

Broken when: an endpoint can answer a failure in another shape, or with a status that misstates what happened.
Check context: pull request

## NEVER leak the inside of the service in an error

A stack trace, a query or a provider's message tells an attacker how the service is built, and may carry someone's data.

Bad: the ORM's error text in the response; the message of an unexpected exception passed through
Good: an unexpected failure answers with a generic message and a request id, and the detail goes to the log under that id

Broken when: a response can contain a stack trace, a query, a file path, or the message of an exception the service did not create for the client.
Check context: file

## MUST make a change to the API that old clients survive

Clients are deployed on their own schedule, and a mobile app or a third party may never update.

Bad: a field renamed, a field made required, an enum value removed or added to a response that strict clients parse, the meaning of a status changed, in place
Good: add, do not change: a new optional request field, a new endpoint or a new version; the old one kept until its users are known to be gone; a removal announced and dated; the published contract compared with the previous one in CI

Broken when: a pull request changes a published request or response so that a client written for the previous contract fails, or nothing compares the two.
Check context: pull request

## MUST bound every list, payload and upload

An endpoint that returns everything works until the table grows, and then takes the database with it.

Bad: a list query with no limit; a body of any size accepted; an upload buffered whole in memory and trusted by its file name
Good: pagination with a maximum page size enforced by the server, over a stable order that ends in a unique column, with a cursor where the list is large or changes often; a limit on body size and on every string and array in the input schema; an upload limited before it is buffered and again after unpacking, its type decided from its content, stored and served apart from the application

Broken when: an endpoint can return or accept an unbounded number of items or bytes, pages over an order that is not unique, or stores an upload under a name or a type the caller chose.
Check context: file
