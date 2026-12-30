# Sessions and money

The two places where a mistake costs someone their account or their money. The browser is never the authority for either: these rules are the client's half, and the server's half is the same rules seen from the other side.

## In short

- NEVER trust the client with a decision
- NEVER store a credential where a script can read it
- MUST protect a cookie session against forged requests
- MUST forget one user before showing another
- MUST handle a session that ended
- NEVER compute an amount the server will charge
- MUST represent money as a whole number of the smallest unit, with its currency
- MUST make a payment request safe to repeat
- NEVER grant what was bought on the client's word
- MUST show money states honestly

## NEVER trust the client with a decision

Everything shipped to a browser can be read and changed there.

Bad: `if (user.isAdmin)` in the client as the only guard of an action; a price computed in the browser and sent to be charged
Good: the server checks the session and the permission on every operation, for the object it concerns, and the client check only hides what would be refused

Broken when: a permission, a price, a limit or the ownership of an object is enforced only in client code, or an endpoint acts on an id from the request without checking that the caller may touch it.
Check context: pull request

## NEVER store a credential where a script can read it

A token in `localStorage` belongs to any script that runs on the page, including one from a dependency, and stays there after the tab is closed.

Bad: an access token in `localStorage`, in a cookie scripts can read, or in a URL
Good: a session cookie that is `HttpOnly` and `Secure`, with `SameSite` set to `Lax` or `Strict`, issued by the server; a token the client cannot avoid holding is kept in memory only and never written anywhere

Broken when: a session cookie lacks `HttpOnly`, `Secure` or an explicit `SameSite`, the server hands the client a credential it does not need, or client code writes a credential to storage, puts one in a URL, or logs one.
Check context: file

## MUST protect a cookie session against forged requests

A browser attaches the cookie to a request another site started.

Good: `SameSite` on the cookie, and for requests that change something a token the other site cannot know, or a check of the request's origin; no change of state on GET

Bad: a GET link that deletes something

Broken when: a request that changes state and is authenticated by a cookie is accepted without a validated token bound to the session, or an equivalent defence such as checking the request's origin against an exact list, or a GET request changes the application's state. The return from a sign-in provider may arrive as a GET and start a session: it must verify the `state` value issued for that browser.
Check context: pull request

## MUST forget one user before showing another

What the last user loaded is still in memory after they sign out.

Bad: sign-out that only removes the cookie and navigates
Good: the server ends the session at sign-out; on sign-out and on any change of user the client clears the query cache, the stores, persisted state that belongs to the user and anything of theirs cached for offline use, and ignores answers to requests the previous user started. Settings of the device, such as the theme and the consent choice, stay

Broken when: the session still works on the server after sign-out, data fetched for one user can be rendered, even for a moment, after another has signed in, or a late response can put the previous user's data back.
Check context: pull request

## MUST handle a session that ended

Sessions expire while a page is open.

Bad: every failed request showing its own error after the session has gone
Good: one place that recognises the unauthenticated answer, stops retrying, keeps what the user was typing where it can, and leads to sign-in and back; a kept draft is given back only when the same user signs in again

Broken when: an expired session produces a generic error, an endless retry, or the loss of unsaved input, or a draft kept across sign-in is shown to a different user.
Check context: pull request

## NEVER compute an amount the server will charge

The amount, the currency, the discount and the tax are the server's, from its own data.

Bad: sending `{ amount: 1999 }` from the client to the payment endpoint
Good: sending what the user chose, such as a plan and a quantity; the server prices it and returns the total it will charge for the client to show

Broken when: an amount or a currency that will be charged, refunded or credited comes from the request instead of from the server's own records. An amount the user is free to name, such as a donation, a top-up or a partial refund, may come from the request: the server checks its currency, its limits and the caller's right to it.
Check context: pull request

## MUST represent money as a whole number of the smallest unit, with its currency

A fraction such as 19.99 cannot be held exactly, and an amount without a currency is only a number.

Bad: `price: 19.99`, `total = price * quantity * 1.2`
Good: `{ amountMinor: 1999, currency: 'EUR' }`, arithmetic in whole numbers, one stated rounding rule applied in one place, formatting with `Intl.NumberFormat` after converting to the major unit by the currency's number of digits

Broken when: money is held as a fraction or as a whole number beyond the safe integer range, a fractional calculation decides what is charged, currencies are added together, rounding happens in more than one place, or a conversion assumes two minor digits: some currencies have none and some have three.
Check context: file

## MUST make a payment request safe to repeat

A timeout does not say whether the charge happened. A retry without protection charges twice.

Bad: retrying a failed "pay" call; a pay button that can be pressed twice
Good: the server records each attempt to pay as one operation with one idempotency key, created before the first request and reused for every identical retry while the provider still remembers it; after a timeout, ask what happened to that attempt before anything new is sent

Broken when: retries that run at the same time or arrive late can charge one attempt twice, a request that moves money is repeated without the attempt's key, or a client assumes failure from a timeout. A definite refusal ends the attempt: a new try, such as with another card, gets a new key.
Check context: pull request

## NEVER grant what was bought on the client's word

The redirect back from a payment page can be forged, repeated or never arrive.

Bad: unlocking a plan because the browser reached `/success`
Good: the server grants access when the payment provider tells the server, through a verified, signed notification, or when the server itself reads the status from the provider; either way the grant takes effect once; the success page asks the server what the state is

Broken when: access, credit or a paid state changes without the provider's confirmation, seen by the server, that the payment has the required status for the expected order, amount and currency; a notification's signature is not checked against the body exactly as received; or repeated or out-of-order notifications can grant twice or move a payment's state backwards.
Check context: pull request

## MUST show money states honestly

Good: pending shown as pending; the exact amount and currency before the user confirms; a receipt that can be found again; an error that says whether money moved

Bad: "Payment failed" when the outcome is not known

Broken when: the interface states that a payment succeeded or failed before the server has confirmed which.
Check context: pull request
