# Telegram bot: who is writing

Telegram tells the bot who caused an update. That is only as trustworthy as the channel the update came through, and it says nothing about what that person may do.

## In short

- MUST take the identity from a trusted update, never from its content
- MUST link a Telegram user to an account by a proof from both sides
- NEVER trust a button's data
- MUST verify the data of a Mini App on the server
- MUST treat a chat as a place, not as a person

## MUST take the identity from a trusted update, never from its content

The user who caused a trusted update is the one fact Telegram vouches for. Where that user is found depends on the kind of update: a message, a button press and an inline query each carry it in their own field. Everything else, text, captions, forwarded names, a contact card, was typed or chosen by that user.

Bad: an account found by a username or a phone number written in a message; an admin recognised by a command only admins are told about; the sender read from one field for every kind of update
Good: the update came through the verified webhook or through the service's own polling; the caller is read from the field that kind of update defines, and stored as a 64-bit number; a message sent on behalf of a chat, which outside channels carries a placeholder as its sender, and an update with no user, such as a channel post, have no caller: they are refused for anything personal and handled only where the product expects them

Broken when: who the caller is, or what they may do, is decided from anything other than the user field of a trusted update, or a message sent on behalf of a chat is accepted as a person.
Check context: pull request

## MUST link a Telegram user to an account by a proof from both sides

A link or a code that connects a Telegram user to an account of the service can be forwarded. Whoever opens it becomes the owner of the account, unless the account's owner confirms who they are linking.

Bad: a permanent link with the account identifier in it; a code that stays valid after use; the link completed by whoever sends the code to the bot first
Good: a one-time code that expires in minutes, bound to the operation; starting from the service, a signed-in session creates it and, after the bot receives it, shows which Telegram user is about to be linked and asks to confirm; starting from the bot, the bot offers a sign-in link, and after sign-in the page shows the Telegram user and asks to confirm; unlinking exists and ends what the link granted

Broken when: a forwarded or replayed link or code connects someone else's Telegram user to an account, or a link is made without a confirmation in a signed-in session.
Check context: pull request

## NEVER trust a button's data

The data of an inline button comes back in a callback query, and the reference warns that the message it arrives from may not contain a button with that data. It is input from the caller: it can be old, replayed or made up, it is at most 64 bytes, and for a message sent through inline mode the query carries no chat, only an identifier of the chat instance that is not a chat the bot can address.

Bad: `delete:4812` carried out because a button said so; the price or the role encoded in the button; the chat assumed when the query does not name one
Good: the data is a short reference to something the service stored: an action and an object identifier, or a token with an expiry; on every press the service checks who pressed, the chat where the query names one, whether they may do this to this object now, and whether the action was already done; an action that needs a particular chat is refused when the query does not carry that chat, and the chat instance identifier is not used in its place; every query is answered, at once, because the app shows a progress bar until it is

Broken when: an action from a callback query runs without checking the presser's permission for the object, or a press on an old message repeats an action that was already done, or a query is left unanswered.
Check context: pull request

## MUST verify the data of a Mini App on the server

A Mini App is a web page. What it sends about the user is a string anyone can write, unless the signature Telegram put on it is checked. An inline answer has a related trap: results are cached and shown to other people unless the bot says they are personal.

Bad: the user identifier read from the unsigned object the page exposes and sent to the API; the signed string checked in the browser; an inline result with a person's own data left cacheable for everyone
Good: the page sends the signed `initData` string as it received it; the server verifies its `hash` with the bot token as the reference describes, rejects a string whose `auth_date` is older than a short limit, and only then starts a session of the service's own, to which the service rules on access apply; inline results that depend on who asked are marked personal and carry nothing the chat they are sent to should not see

Broken when: the server acts on Mini App data whose signature and age it did not verify itself, or a personalised inline result can be served to another user.
Check context: pull request

## MUST treat a chat as a place, not as a person

In a group the chat identifier is the same for everyone in it. With privacy mode on, which is the default, a bot in a group receives only part of the messages: commands meant for it, replies to its own messages, service messages and a few other cases the FAQ lists, and more when it is an administrator. A group flow that works in a private chat can see nothing.

Bad: settings and permissions keyed by chat identifier in a bot that is added to groups; a private answer posted to the group it was asked in; a group feature tested only in a private chat; a member treated as an administrator because the check of their role failed
Good: what belongs to a person is keyed by user, what belongs to a group by chat, and a group action checks the sender's role in that group at the time of the action; the bot can be sure of another member's role only where it is an administrator itself, and when the role cannot be established the action is refused; private data is sent only to a private chat with that person; group flows are designed and tested for the privacy mode the bot runs with

Broken when: one member of a group can read or change what belongs to another member, or an action for administrators runs when the sender's role could not be established, or a group flow depends on messages the bot does not receive.
Check context: pull request
