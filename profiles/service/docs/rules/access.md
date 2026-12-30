# Access

Who is calling, and what they may do. The service is the only place where this can be decided: every client can be replaced by a script. The client's half of these rules is in the web app's rules on sessions and money, and the two must agree.

## In short

- MUST deny by default
- MUST check permission for the object and its scope, not only for the action
- MUST own the session on the server
- MUST refuse a forged request on a cookie session
- MUST store each credential in the form its use allows
- NEVER trust a value the caller controls to say who they are
- NEVER send a request to an address the caller chose without checking where it leads
- MUST limit what one caller can do in a period
- MUST keep a record of actions that matter

## MUST deny by default

A route someone forgot to protect is open. A route someone forgot to open is a bug report.

Bad: a guard added route by route; a new controller reachable by anyone until someone notices
Good: authentication applied to the whole service, with public routes marked as such one by one; HTTPS for every exchange that carries a credential; the allowed origins for browser requests as an exact list, never a wildcard with credentials

Broken when: a new route is reachable without a verified identity unless it is explicitly marked public, with the reason in the pull request.
Check context: pull request

## MUST check permission for the object and its scope, not only for the action

"May edit invoices" is not "may edit this invoice". Changing the id in the address is the first thing anyone tries, and a list, a bulk action or a nested object is the second.

Bad: a role check, then a load by the id from the request; a check followed by a separate update that no longer carries the condition
Good: every read and every write is scoped to what the caller may reach, the account or the workspace from the session, in the query itself, including lists, bulk operations, nested and related objects, cache keys and jobs; what the caller may not see answers as if it did not exist. An object that is public by a stated rule, or a named permission that covers all objects of a kind, is the exception

Broken when: a protected operation runs without a verified identity or permission for the action, or any read or write can reach an object outside the caller's scope.
Check context: pull request

## MUST own the session on the server

A session the server cannot end is a credential with no off switch.

Bad: a token that cannot be revoked and lives for a year; a session identifier that is the same before and after sign-in
Good: a session the server can end, with an idle limit and an absolute limit; a new identifier at sign-in and whenever privileges rise; sign-out that ends the session on the server; a session cookie that is `HttpOnly` and `Secure`, with `SameSite` set to `Lax` or `Strict`

Broken when: a session cannot be ended from the server, has no idle limit or no absolute limit, survives sign-out or its expiry, keeps its identifier across sign-in or a rise in privilege, or its cookie lacks one of the three attributes.
Check context: pull request

## MUST refuse a forged request on a cookie session

A browser attaches the cookie to a request another site started. `SameSite` narrows this and does not replace a defence.

Bad: a request that changes state accepted on the cookie alone; a GET that deletes something
Good: for requests that change state, a token bound to the session that the other site cannot know, or a check of the request's origin against an exact list; no change of the application's state on GET. The return from a sign-in provider may arrive as a GET and start a session: it verifies the `state` value issued for that browser

Broken when: a request that changes state and is authenticated by a cookie is accepted without a validated token bound to the session or an equivalent verified defence, or a GET request changes the application's state. A sign-in callback may start a session on GET only after verifying the `state` value issued for that browser.
Check context: pull request

## MUST store each credential in the form its use allows

What the service only has to recognise need not be readable. What it has to present to someone else must be, and then needs guarding.

Bad: a password hashed with a fast general-purpose hash; a reset link that works twice; an integration's API key in a plain column
Good: passwords hashed with a slow, salted function made for passwords, tuned to the hardware; tokens the service only verifies, such as reset links and API keys it issues, random, stored as a hash, and for reset links short-lived and single-use; secrets the service must present or compute with, such as another service's token, encrypted with a key kept apart from the data, or in a secrets store; secrets compared in constant time; a way to rotate every key

Broken when: a credential the service only has to recognise is stored other than as a suitable hash, with a password under a fast or unsalted one; a recovery token is predictable, reusable or without a short expiry; a secret the service must present or compute with, such as another service's token or the seed of a one-time code, is stored unencrypted or beside its key; or a key cannot be rotated without downtime.
Check context: pull request

## NEVER trust a value the caller controls to say who they are

The body, the query, a header and a client-supplied id are all the caller's to write.

Bad: a user id taken from the request body; a role read from a header; a signed token accepted on its signature alone
Good: identity comes from the verified session or token only. For a signed token, the algorithm is fixed by the service, and the signature, the issuer, the audience and the times are all checked. An opaque credential, such as an API key or a session id, is looked up in the service's own records or checked with whoever issued it. Every other id in the request, such as a workspace named in the address, is something to check against that identity

Broken when: the identity or role used for a decision comes from a part of the request the caller can set freely, an account or workspace named there is used without checking it against the verified identity, or a signed token is accepted without all of those checks.
Check context: file

## NEVER send a request to an address the caller chose without checking where it leads

The service can reach what the caller cannot: the internal network and the platform's metadata address.

Bad: fetching a picture or calling a webhook at any URL a user typed; checking the host name and then following a redirect
Good: a fixed list of hosts where the product allows one; otherwise only https, every resolved address checked to be public, the connection made to the address that was checked, redirects refused or checked again, and the response limited in time and size

Broken when: an address supplied by a caller can make the service connect to a private, loopback, link-local or metadata address, directly, through a name or through a redirect.
Check context: file

## MUST limit what one caller can do in a period

Without a limit, sign-in is a password guessing service and every expensive endpoint is an outage waiting for one script.

Bad: a limit kept in one process's memory; trusting a forwarding header from anyone
Good: limits on sign-in, sign-up, password reset, anything that sends a message or costs money, counted per account as well as per address, and a general limit per caller; counters in a shared store, so that they hold across copies; the client address taken only from the proxies the service is configured to trust

Broken when: an endpoint that authenticates, sends a message or spends money has no rate limit, or a limit can be passed by changing the source address, a forwarding header, or the copy of the service that answers.
Check context: pull request

## MUST keep a record of actions that matter

When money, access or someone's data changes, somebody will ask who did it.

Bad: only application logs that rotate away in a week
Good: an append-only record of who did what to what, when, with a reference to the session that is not the session's secret, for sign-ins, permission changes, payments, exports and deletions, without the secret values themselves

Broken when: a change of permissions, a payment action or an export or deletion of personal data leaves no durable record of the actor, or the record holds a credential.
Check context: pull request
