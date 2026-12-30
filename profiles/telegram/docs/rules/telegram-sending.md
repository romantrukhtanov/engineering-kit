# Telegram bot: sending

Sending is a call to another system, with limits the bot does not control and no way to ask whether a message arrived. The service rules on calls, retries and jobs apply, with one exception stated below: a send that may have arrived is not repeated, whatever the retry rule of an outbox or a queue says.

## In short

- MUST send within the limits and wait when told to
- NEVER send again when the first attempt may have arrived
- MUST handle a recipient who cannot be reached
- MUST escape what is not markup
- NEVER put a secret or private data where the chat can see it

## MUST send within the limits and wait when told to

The published guidance for a bot that does not pay for broadcasts: about one message a second to one chat, twenty a minute to a group, about thirty a second in total. Short bursts may pass, so the first sign of trouble can come late. When a call is refused for flooding, the answer usually says how many seconds to wait.

Bad: a loop over all subscribers; a failed call repeated at once; ten workers each keeping the limit on their own; limits applied to broadcasts and not to answers; one busy group slowing down every other chat
Good: every message goes through one client with rate limits shared by all workers, one per chat and one in total; a broadcast is one job per recipient, spread over time, and an answer to a person who just wrote goes ahead of it; on a flood error the client waits the seconds given in `retry_after`, for that chat first and for everyone only when several chats are refused, and when the answer names no time it backs off with a growing, bounded delay; answers to queries, a callback or a pre-checkout question, are not messages and never wait behind them

Broken when: a flood error is retried before the time it names, or sends from different workers are not counted against one limit, or an answer to a query can wait behind queued messages.
Check context: pull request

## NEVER send again when the first attempt may have arrived

A send has no idempotency key. When the connection drops after the request left, the message may be in the chat or may not, and nothing tells which. This is where a Telegram send differs from other calls: an outbox or a queue that repeats until it gets an answer would send twice.

Bad: a send retried after a timeout; a recipient marked as sent after the call, so that a crash in between sends twice on restart; a broadcast that can never finish because some records wait for an answer that will not come
Good: every message the bot must not repeat, a broadcast and a reply that follows a change, has a record that moves like this:

| From | To | When |
|---|---|---|
| pending | sending | before the call, in one conditional update |
| sending | sent | Telegram answered with success |
| sending | pending, with a time to try again | Telegram refused for flood control |
| sending | failed, final | Telegram answered with any other refusal; the rule on recipients below decides what it means for the recipient |
| sending | unknown, final | the record stayed in sending longer than the call can take: a timeout, a server error, a crash. A sweep marks it; it is not sent again |
| unknown | sent, failed, or pending for a flood refusal | a definite answer arrives late |

Failed and unknown are counted and shown, so that a broadcast finishes and a person, or a rule the product chose, decides about those.

Broken when: a restart or a retry can deliver the same message to a person twice, or a flood refusal is never tried again, or a refusal that will not change is retried, or a broadcast cannot reach an end state.
Check context: pull request

## MUST handle a recipient who cannot be reached

People block bots, delete accounts and leave groups, and a group can turn into a supergroup with a new identifier. There is no single field that says "gone for good".

Bad: every failed send retried the same way; a recipient removed for ever because of an error the code did not recognise; a faulty message that pauses everyone it was sent to
Good: the answer is read by its fields: `retry_after` means wait, `migrate_to_chat_id` means the stored identifier is replaced with the new one; the bot listens for the update that reports a block or an unblock in a private chat, and keeps a mark from it; an error it does not recognise stops that one send, not the recipient, and is logged with enough to diagnose it, because the fault may be in the message; a recipient is paused only after several different messages failed for them while the same messages reached others, and a message from that person resumes them; decisions do not rest on the numeric code or the wording of the description, which may change

Broken when: a send that can never succeed is retried without end, or a recipient is dropped or paused for good on an error the code does not understand, or a stored chat identifier is not replaced after the chat moved.
Check context: pull request

## MUST escape what is not markup

A message with a parse mode is a small program. Text from a person can break it, or turn into a link the bot now vouches for.

Bad: a person's name or a product title placed into a formatted message as it is; one escaping function for every place in MarkdownV2; the legacy Markdown mode; an address from a person used as a link target unchecked
Good: one function builds formatted text, and everything that came from a person, a database or another system is escaped for where it lands: in HTML the characters `<`, `>` and `&`, and the quote as well inside an attribute such as a link target; in MarkdownV2 the list the reference gives for plain text, and the shorter ones for code and for the inside of a link; or no parse mode, with the formatting sent as entities; link targets are validated on their own; the limits, 4096 characters for a text and 1024 for a caption, counted after the markup is parsed, are met by cutting or splitting on purpose

Broken when: text that did not come from the code reaches a formatted message without escaping for its parse mode and its place in the message.
Check context: pull request

## NEVER put a secret or private data where the chat can see it

A message stays in the history on every device of everyone who can see it. The address Telegram gives for downloading a file contains the bot token.

Bad: a one-time code, a password or another person's data sent to a group; a download address with the token in it shown to a person or written to a log; a person's message deleted because it looked like a secret; a secret sent in a message meant for one member of a group, on the assumption that it will be delivered and stay private
Good: private data only in a private chat with its owner, and as little of it as the task needs; files fetched by the service and handed on from its own storage; where the product asks a person for something secret, it says beforehand what will happen to the message, deletes it only in that flow and only where the bot has the right, reports whether the deletion worked, and advises changing a secret that was exposed; errors shown to a person never contain an internal message

Broken when: a message, a log line or an address the bot produces contains the bot token, a credential, or data of a person other than those who can read it.
Check context: pull request
