# Server data

Data that belongs to the server has one owner on the client, and every screen reads it from there. That owner is either the framework's own loading and revalidation or a query cache, chosen once per app in `docs/architecture.md`. The rules about keys are for a query cache; the others hold for either. Where each other kind of state lives is in [client-state.md](client-state.md).

## In short

- NEVER keep a second copy of server data as a source of truth
- MUST define each query once, with a complete key
- MUST check the status and parse the body at the API layer
- MUST leave the cache right after a mutation
- MUST make an optimistic update safe against a second one
- MUST tell the user when a change did not save
- NEVER let one request see another's cache on the server
- MUST put what a link should restore into the URL

## NEVER keep a second copy of server data as a source of truth

A copy goes stale, and now two places claim to be right.

Bad: `useEffect(() => setUsers(query.data), [query.data])`
Good: read `query.data` where it is needed, and derive from it with a selector

Broken when: fetched data is written into component state or a client store in order to be displayed. A draft the user edits may start from a snapshot: it is then the user's, a refetch does not overwrite it, and the screen says what happens on save, on cancel and when the server's version has changed meanwhile.
Check context: file

## MUST define each query once, with a complete key

A key typed by hand in two files will differ by one character, and the invalidation will miss. A key that leaves out an input serves one filter's result to another.

Bad: `['invoices', id]` written in the hook and again in the mutation; a key without the filter the request sends
Good: a key factory or shared query options beside the entity's API, with every parameter that changes the result in the key

Broken when: a query bypasses its entity's shared key or options, two requests with different results can produce the same key, or a key holds a credential. What scopes the data, such as the account or the workspace, is in the key as a non-secret id, or the cache is kept separate per scope and cleared when the scope changes.
Check context: file

## MUST check the status and parse the body at the API layer

`fetch` resolves on an error status such as 404 or 500. It rejects only when no answer arrives: a network failure, a cancellation, a blocked or invalid request. And the server can change its answer without telling the client.

Bad: `const invoice: Invoice = await response.json()`
Good: in the api segment, a failed status becomes a typed error, a successful body goes through `invoiceSchema.parse`, and components never see `fetch`

Broken when: a component or a hook calls the network directly, a response's status is not checked, or a body is used without being parsed against the schema for that outcome.
Check context: file

## MUST leave the cache right after a mutation

A screen that still shows the old value after a save looks like a failed save.

Bad: a mutation that changes the server and touches nothing in the cache
Good: write the server's response into every query it affects, each in its own shape, since a list and a single record are stored differently, or invalidate those queries, by their shared keys

Broken when: a mutation settles without either writing its result into each affected query or invalidating it. When mutations of the same data overlap, the last one to settle does it for all.
Check context: file

## MUST make an optimistic update safe against a second one

Showing the result before the server confirms is a promise. Two of them in flight can break each other: the refetch after the first lands on top of the second, or a rollback restores a value from before both.

Bad: on failure, set the cache back to the snapshot taken before the request, whatever happened since
Good: cancel running fetches for the key before the optimistic write; on failure roll back only what this mutation changed; refetch once no other mutation for that key is still running

Broken when: an optimistic write does not cancel running fetches for its key first; an older response, a rollback or a refetch can overwrite a newer edit; or a mutation starts its own refetch while another mutation of the same data is in flight.
Check context: file

## MUST tell the user when a change did not save

A failure that only a console sees is data loss the user learns about later.

Bad: a failed save that silently restores the old value
Good: a message that says what did not save, with the user's input kept and a retry

Broken when: a mutation can fail without the user being told, or a failure discards what the user entered.
Check context: file

## NEVER let one request see another's cache on the server

A cache that outlives a request on a server hands one user's data to the next.

Bad: `const queryClient = new QueryClient()` at the top of a file the server renders
Good: a new client per request on the server, one per session in the browser, and only fields the browser is meant to see in what is passed to it

Broken when: two server requests can read the same cache of per-user data, or the state sent to the browser holds a field outside the schema meant for the client.
Check context: pull request

## MUST put what a link should restore into the URL

A page that forgets its filters on reload cannot be shared or bookmarked.

Bad: the current tab in `useState`; a search for a person's name left in the address bar and in every log that records it
Good: the current tab in a search parameter, parsed with a schema; anything sensitive kept out of the URL

Broken when: a filter, a sort, a page number, a tab or a selected item of a route that is not sensitive lives only in memory and `docs/architecture.md` does not list the exception, or a sensitive value is put into a URL.
Check context: pull request
