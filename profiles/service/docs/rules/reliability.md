# Reliability

What the service does when something outside it is slow, down, or says the same thing twice.

## In short

- MUST give every outside call a deadline, and every operation a total one
- MUST retry only what is safe to repeat, and not for ever
- MUST make every handler of a message safe to run twice
- MUST verify a webhook, accept it durably, then answer
- MUST move money only through an attempt that is recorded first
- MUST take deferrable work out of the request, and never lose a failed job
- MUST carry one id through everything a request causes

## MUST give every outside call a deadline, and every operation a total one

A call with no timeout waits as long as the other side likes, holding a connection and a request with it. Three attempts with a ten-second timeout are a thirty-second request.

Bad: an HTTP call, a query or a queue operation with the client's default of no limit; timeouts that add up to more than the caller will wait
Good: a timeout on each call; a deadline for the whole operation, shorter than that of whoever is waiting for this service, that every attempt and every pause counts against; a cancellation that reaches the call when the caller has gone

Broken when: a call to another system can wait without limit, or the attempts and pauses of one operation can exceed its deadline.
Check context: file

## MUST retry only what is safe to repeat, and not for ever

A retry of a request that did happen, but whose answer was lost, does it twice. A retry without a pause joins an outage.

Bad: every failure retried three times at once; a payment or an e-mail sent again because the call timed out
Good: retry reads, and writes that carry an idempotency key; a growing pause with some randomness; a small cap; no retry for a failure that will not change, such as bad input or a refusal; calls to a dependency that keeps failing stopped for a while

Broken when: an operation that is not safe to repeat can be retried, a failure that cannot change is retried, or a retry has no pause or no limit.
Check context: file

## MUST make every handler of a message safe to run twice

Assume every queue, webhook and platform can deliver a message twice, late, out of order, or not at all.

Bad: a handler that credits an account each time it runs; ignoring every message older than the last one seen, and so dropping changes that were independent
Good: each message has an id; an effect in the database is recorded together with that id in one transaction, so that a second delivery does nothing; an effect outside the database carries the same idempotency key on every attempt, for as long as the receiver honours it, and where it does not, the uncertain outcome is settled before another attempt. A message that replaces a whole state may be ignored when a newer one has been applied; messages that each add something are never dropped for being late, and a gap is noticed and reconciled

Broken when: a second delivery repeats an effect in the database, or repeats an outside call that the receiver will not deduplicate and whose earlier outcome was not settled first.
Check context: file

## MUST verify a webhook, accept it durably, then answer

The address of a webhook is public: anyone can post to it. And the sender repeats what was not acknowledged.

Bad: acting on the body; checking a signature against JSON that was parsed and serialised again; answering a repeated event with an error, so that the sender keeps repeating it; doing the work before answering
Good: the request authenticated the way its provider documents: a signature checked over exactly the bytes it covers, which needs the raw body kept by the framework, with the delivery time where the provider signs one, to refuse a replay; or, where the provider uses a secret header instead, that secret compared in constant time. Authentic events are deduplicated durably by their id. Then the event is stored, answered with a success status, and processed by a worker. An authentic repeat is acknowledged and causes nothing. Where money or access follows, the event's content is a claim to confirm

Broken when: a webhook handler acts on a request that was not authenticated in the way its provider documents, applies an event twice, answers an authentic duplicate with an error, or acknowledges an event before it is stored.
Check context: file

## MUST move money only through an attempt that is recorded first

A charge that the database does not know about cannot be reconciled, repeated safely, or explained to the customer.

Bad: call the provider, then save the result; a new idempotency key because the first call timed out
Good: save an attempt, with at most one unsettled or successful attempt for each thing the customer is trying to buy, with its idempotency key and its amount from the server's own prices; call the provider with that key; save the outcome. When the outcome is unknown, repeat the identical request with the same key while the provider still remembers it, or find the operation by your own reference or the provider's object, and never start another attempt before that is settled. A definite refusal ends the attempt: a new try gets a new key. Grant what was bought when the provider's verified notification, or the server's own query, confirms the payment for the expected order, amount and currency, and apply each confirmed step once

Broken when: money can move without a prior record of the attempt; a retry of one attempt changes its key or its parameters, or is sent after the provider has forgotten the key; a new attempt can start while the previous outcome is unknown; or a signal that is unconfirmed, repeated or older than what was applied can change the payment's state or what the customer is entitled to.
Check context: pull request

## MUST take deferrable work out of the request, and never lose a failed job

A request that sends e-mail, resizes images and calls three services answers slowly and fails whole when any of them does.

Bad: work the user does not wait for, done inside the request; a job that fails and is never looked at again
Good: the request records what is to be done and answers; a worker does it; each job has a limit on attempts with a growing pause; a job that exhausted its attempts is kept, raises an alert, and can be run again safely

Broken when: work the response does not depend on delays it without a stated need, or a job that exhausted its attempts is not kept, not alerted on, or cannot be replayed.
Check context: pull request

## MUST carry one id through everything a request causes

A failure in a job is explained by the request that queued it, an hour earlier, in another process.

Bad: a request id that stops at the edge of the queue
Good: the request's id set once at the edge, attached to every log record, every job, outbox row and outgoing call it causes, and continued by the worker; timings and failure counts for each outside call, the age of the oldest job and outbox row, and how full the connection pool is; no secret or personal data in any of it

Broken when: a log record of a job or an outgoing call cannot be tied to the request or the scheduled run that caused it, or the service cannot say how old its oldest unprocessed job is.
Check context: pull request
