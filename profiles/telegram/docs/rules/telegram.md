# Telegram bot: receiving updates

A bot is a service whose callers arrive through Telegram. Everything in the service rules applies to it. These files cover what is different: how updates arrive, who the caller is, and what sending costs. Where a rule here and a service rule disagree about Telegram, the rule here wins. On facts about the platform the Bot API reference wins over this text, because it changes several times a year; it never lowers a security requirement stated here.

## Defaults

Each default has the condition for choosing otherwise. What a project chose goes in the stack table of `docs/architecture.md`.

| Area | Default | Choose otherwise when |
|---|---|---|
| Shape | a module of the service, with the rest of the service unaware of Telegram | the bot is the whole product and has no other entry point: still keep the decisions outside the handlers |
| Bot library | a maintained, typed library for the Bot API, wired through one provider | the bot sends a handful of fixed messages: plain HTTP calls to the Bot API behind one client |
| Receiving updates | a webhook with a secret token | there is no public HTTPS address: long polling, with one process fetching updates and any number processing them |
| Conversation state | the service's database, keyed by bot, chat and user, and by topic where the chat has topics, with a version of its shape and an expiry | the bot has no dialogue of more than one step: no state; Redis only when each step is guarded by the update identifier, since it cannot share a transaction with the database; never the memory of the process or a library's default session |
| Broadcasts | a queue with one job per recipient | the bot only ever answers the person who wrote: no broadcast machinery, the shared send limit still applies |
| Files sent to the bot | size checked from the update before download and again while streaming, type decided from the content | never read into memory unbounded; the cloud Bot API serves downloads of up to 20 MB |

## In short

- MUST choose one way of receiving updates
- MUST verify that a webhook request comes from Telegram
- MUST store an update before saying it was received, and process it once
- MUST change one conversation at a time and expect updates out of order
- MUST put updates through the same checks as requests
- MUST limit what one sender can make the bot do
- MUST notice when updates stop arriving

## MUST choose one way of receiving updates

A webhook and long polling are mutually exclusive: while a webhook is set, polling does not work. With polling, a second process asking for updates conflicts with the first, and an update counts as confirmed the moment a request asks for a higher offset.

Bad: polling in development and a webhook in production through the same token; two copies of the service both polling, also for the minute of a deployment; the offset moved past a batch before every update in it is stored
Good: one way per bot token and per environment, with a separate token for each environment; with polling, exactly one process fetches, holding a lease that the next copy waits for during a deployment; updates are stored in the order of the batch, and the offset sent is one more than the identifier of the last update stored before the first one that failed to store; gaps between identifiers are normal and are not waited for; the list of update types the bot wants is set explicitly, because some types are not sent unless asked for; the webhook's limit on simultaneous connections matches what the service can take; a deployment never asks Telegram to drop pending updates

Broken when: one bot token is used with both ways, or polled by more than one process at a time, or an offset is sent that confirms an update not yet stored, or a deployment discards pending updates.
Check context: pull request

## MUST verify that a webhook request comes from Telegram

The webhook address is public. Without a check, anyone who learns it can send the bot an update that says it comes from any user.

Bad: a webhook path that is hard to guess, and nothing else; the bot token used as the path or as the secret
Good: the webhook registered with a secret token; every request compared against it in the `X-Telegram-Bot-Api-Secret-Token` header, in constant time, before the body is parsed; the secret generated per environment and kept with the other secrets. The bot token appears only inside the service's own HTTPS requests to Telegram, never in an address the service publishes, a log, a trace or an error

Broken when: a webhook request is processed without a matching secret token, or the bot token can be read in a published address, a log, a trace or an error message.
Check context: pull request

## MUST store an update before saying it was received, and process it once

Telegram repeats a webhook request that did not get a successful answer, and gives up after a number of attempts it does not publish. A success answer is a promise that the update is now the service's to keep. Repeats are normal: a timeout, a restart, a retried job, an operator replaying a queue. The update identifier tells a repeat from a new update; identifiers grow in sequence, but after a week without updates the next one is chosen at random, so "greater than the last" is not a test.

Bad: the whole conversation step done before the webhook answers; success answered before the update is stored, or while the store is down; the update stored and then handed to a queue in a second step, so that a crash between the two leaves a stored update nobody works on and its repeat is taken for a duplicate; a repeat detected by comparing the identifier with the last one seen
Good:

1. Receive. Write the update with its identifier under a unique constraint, per bot, in the state received. Only then answer success, at once. If it cannot be written, answer a server error: Telegram sends it again.
2. Hand over. Storing is the hand-over: workers take their work from the stored rows, or an outbox does. There is no second step to lose.
3. Claim. A worker claims a row for a limited time and renews the claim while it works. A row whose worker died is picked up again; a row still being worked on is not.
4. Finish. The worker marks the row processed in the same transaction as the effect it causes, and only while the claim is still its own; otherwise the effect rolls back.
5. Give up. An update the code cannot process, or one that failed a stated number of attempts, is marked rejected, with an alert.
6. Keep. The record lives as long as a repeat is possible anywhere, the service's own queues and manual replays included. What must never happen twice, a payment or a grant, is also guarded by its own business key, kept for good.

Broken when: a success answer is sent for an update that is not stored, or a stored update can stay unprocessed after a crash, or two workers can work on the same update at once, or an update that always fails is retried without end, or delivering or replaying the same update changes anything the second time, or the answer to the webhook waits on work that can take more than three seconds.
Check context: pull request

## MUST change one conversation at a time and expect updates out of order

Two messages from one person can reach two workers at the same moment, and a webhook can deliver them in the wrong order. Update identifiers are shared by all chats, so there is no "next one" to wait for within a chat.

Bad: a pool of workers taking updates as they come; a step that reads the state, calls another system and writes the state back; a button press handled as if it belonged to the current step; an edited message run as the command again
Good: changes to one conversation are made one at a time, by a queue partitioned by chat or a lock taken for the step; the state carries the step it is on, a button and a question the bot asked carry that step too, and a press or a reply that belongs to an earlier step is recognised and answered as such; an edited message does not repeat what the original did; updates of different chats run in parallel

Broken when: two updates of the same conversation can change its state at the same time, or a button press or a reply sent for an earlier step is applied to the current one.
Check context: pull request

## MUST put updates through the same checks as requests

Guards, validation and the error filter that are set for HTTP do not run by themselves for an update that comes from a bot library or from a queue. A bot handler can end up as the one unprotected door of a protected service.

Bad: validation and permissions that exist for the API and are skipped in the bot handlers because the framework did not apply them there
Good: every update parsed against a schema before any field is read; a command and its arguments, including what follows `/start` in a deep link, treated as input like a form field; a command addressed to another bot ignored; the caller resolved and the permission checked by the same use cases the API calls; one place that turns an error into a message for the person and a log record for the team; tests that feed recorded updates to the handlers with no network: a malformed one, one from a stranger, and a group message with privacy mode on

Broken when: a bot handler reads a field of an update without validation, or reaches a use case without the permission check its HTTP route has.
Check context: pull request

## MUST limit what one sender can make the bot do

Writing to a bot is free. One person, or one group, can fill the queue that everyone else waits in.

Bad: every incoming message becomes a job that calls a paid service; no limit per sender; a limit that silently discards whatever arrives past it
Good: a stated limit on what a user and a chat can ask for in a period, applied before the work is queued, with a quiet refusal past it and the update marked processed; a separate, lower limit on what costs money or time; the limit applies to what people ask for, never to what the platform reports: payment, shipping and refund updates, a block or an unblock, a chat that moved are always accepted, and a callback query or a pre-checkout question is always answered; work that takes long shows a chat action where the chat supports one, and can be cancelled

Broken when: there is no stated limit per user and per chat, or an expensive operation can be started without one, or a limit discards a platform event or leaves a query unanswered.
Check context: pull request

## MUST notice when updates stop arriving

A bot that receives nothing looks exactly like a bot nobody writes to. Telegram keeps undelivered updates for a day and then drops them, and it stops retrying a webhook that keeps failing.

Bad: the webhook's state looked at only when someone complains; an outage of a day discovered from a customer who paid and got nothing
Good: a scheduled call to `getWebhookInfo` that checks that `url` is the service's own and alerts on a growing `pending_update_count` and on a recent `last_error_date`, with its `last_error_message`; with polling, an alert on the age of the last successful `getUpdates`; after an outage, payments are reconciled as the payment rules describe, since a payment update may have been dropped; the readiness of the service covers the store the webhook writes to

Broken when: pending updates can grow, or the webhook can fail, without an alert, or payments are not reconciled after updates were lost.
Check context: pull request
