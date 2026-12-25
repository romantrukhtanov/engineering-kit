# Analytics, privacy and feature flags

What the product learns about its users, and what it switches on for whom.

## In short

- MUST send analytics events through one typed list
- NEVER put a person's data into an event
- MUST wait for consent where it is required
- MUST know every third party a page talks to
- MUST be able to delete a user
- MUST give every feature flag an owner and an end
- NEVER let a flag guard a permission or a price

## MUST send analytics events through one typed list

Event names typed as strings across the code cannot be searched, renamed or audited.

Bad: `track('Clicked buy btn', { ...user })` in a component
Good: one module that defines each event with its name and the type of its properties, and is the only importer of the analytics client

Broken when: an event is sent with a name or a property that the shared list does not define, or a module other than that one imports the analytics client.
Check context: file

## NEVER put a person's data into an event

Analytics data is copied to another company, kept for years and read by many.

Bad: an e-mail, a name, a free-text field, a full URL with a token, or the content a user wrote as a property
Good: only identifiers approved for analytics, and properties chosen one by one with values from a fixed set. An id that can be linked back to a person is still personal data, and so is what the analytics library adds by itself

Broken when: an event can carry a name, a contact, a credential, free text a user typed or a URL that was not cleaned, an identifier that was not approved for analytics, or a property the library attaches that nobody chose.
Check context: file

## MUST wait for consent where it is required

Loading a tracker before the answer is the thing consent laws forbid.

Bad: the analytics script in the document head; a banner that only informs
Good: nothing that is not strictly necessary loads or stores anything until the user has agreed to that purpose, by an action of their own, knowing what it is for; refusing is as easy as accepting; the choice can be withdrawn later as easily as it was given, and that is honoured at once

Broken when: processing or storage that needs consent starts before the user has opted in to that purpose, continues after a refusal or a withdrawal, or withdrawing is harder than agreeing.
Check context: pull request

## MUST know every third party a page talks to

Each script from elsewhere runs with the page's power and sees the page's users.

Bad: a snippet pasted from a vendor's dashboard
Good: each third-party script recorded in `docs/architecture.md` with what it is for and what it receives; loaded after consent where needed; restricted by a content security policy

Broken when: a pull request adds a request to a new outside origin that is not recorded, or loads an outside script without the owner's approval.
Check context: pull request

## MUST be able to delete a user

Good: for every place a person's data is kept, including analytics and logs, a known way to export it and to remove it, and a stated time after which it goes by itself

Bad: data that outlives the account because nobody knows where it is

Broken when: a pull request starts keeping a new kind of personal data without saying where it lives, how long, and how it is removed.
Check context: pull request

## MUST give every feature flag an owner and an end

A flag is a branch in production. Forgotten flags multiply the states nobody tests.

Bad: `if (flags.newCheckout)` with no record of who decides or when it goes
Good: flags read through one typed module; each with an owner, a safe value for when the flag service cannot be reached, and a condition for its removal; once the decision is made, the flag and the path that lost go, and the chosen behaviour stays

Broken when: a flag is read by a string outside the flags module, has no owner, no safe fallback or no removal condition, or stays after the decision it served was made.
Check context: pull request

## NEVER let a flag guard a permission or a price

A flag evaluated in the browser is a suggestion.

Bad: a paid feature hidden only by a client flag
Good: the server decides entitlement, and a flag only chooses which interface to show to someone already entitled

Broken when: access to a paid or restricted capability depends on a flag evaluated in the client.
Check context: pull request
