# Client state and forms

Each kind of state has one home. Most bugs here come from keeping something in a second place, or in a wider place than it needs.

| Kind of state | Lives in |
|---|---|
| Data that belongs to the server | the query cache, see [state-and-data.md](state-and-data.md) |
| What a link should restore: filters, page, tab, the selected item | the URL |
| A form in progress | the form library, or the form element itself for a simple one |
| The state of one component | `useState` or `useReducer` in it |
| State a small subtree shares | lifted to the common parent, or a context for that subtree |
| Client state that distant parts of the app share | a store |

## In short

- NEVER reach for a store first
- MUST keep one store to one subject
- MUST read a store through a narrow selector
- NEVER store what can be computed
- MUST change a store through named actions
- MUST version and parse state kept across sessions
- NEVER share a store between users on a server
- MUST describe a form by one schema
- MUST let the server decide again
- NEVER lose what the user typed

## NEVER reach for a store first

A store lives as long as its owner. One created at module level lives for the whole session: what sits in it can be changed from anywhere, survives navigation, and has to be reset by hand.

Bad: a store for the open state of one dialog; a store that mirrors a form
Good: local state; a store once two parts of the app that share no near parent need the same client state

Broken when: a new store, or a new field in one, is read by one component or one subtree only.
Check context: pull request

## MUST keep one store to one subject

A store that knows about everything is re-rendered by everything.

Bad: `useAppStore` with the theme, the cart, the editor's selection and three modals
Good: `useEditorSelectionStore`, `useCartStore`, each in the slice that owns the subject, exported through its public API

Broken when: a store holds fields of unrelated subjects, or is imported from inside another slice instead of through its index.
Check context: file

## MUST read a store through a narrow selector

A component that takes the whole store re-renders on every change of it.

Bad: `const store = useCartStore()`; a selector that builds a new object or array on each call
Good: `useCartStore((state) => state.itemCount)`; for several fields, a selector with shallow comparison

Broken when: a component subscribes to a whole store, or a selector gives a new reference while the state it reads has not changed. A shallow comparison looks one level deep, so it does not help a selector that creates new objects inside its result.
Check context: file

## NEVER store what can be computed

A stored total is a second source of truth for the items.

Bad: `items` and `total` both set by every action
Good: `items` in the store, `selectCartTotal(state)` as a function

Broken when: a store holds a value that is a function of other values in it or of the query cache.
Check context: file

## MUST change a store through named actions

`setState` from anywhere makes every component a place where the rule about that state might live.

Bad: `useCartStore.setState({ items: [] })` in a component
Good: `clearCart()` defined with the store, holding the rule

Broken when: code outside the store's own module sets its state directly.
Check context: file

## MUST version and parse state kept across sessions

The saved state was written by an older build. Reading it as today's type is reading untrusted data.

Bad: persisting the whole store and trusting what comes back
Good: persist only the fields that must survive, with a version, a migration from each older one, a schema on read, and a clear of the user's own fields on sign-out

Broken when: persisted state has no version, is read without parsing, includes a credential, or holds a user's data that survives a change of user. Settings of the device, such as the theme and the consent choice, may stay.
Check context: file

## NEVER share a store between users on a server

A store created at module level on a server is one object for every request.

Bad: `export const useCartStore = create(...)` imported by code that renders on the server with per-user state
Good: a store created per request and given to the tree through a provider, where the app renders on a server

Broken when: a store that holds per-user state can be reached by two requests on a server, wherever it was created.
Check context: pull request

## MUST describe a form by one schema

Rules written once in the inputs and once in the submit handler drift apart.

Bad: a regex in the change handler, another check in the submit handler, a third before the request
Good: one schema that gives the form its types, its validation and its messages

Broken when: a field's rule exists in more than one place on the client, or the form's type is declared apart from its schema. An attribute that tells the browser or a screen reader about a rule, such as `required` or `aria-required`, is not a second copy when it agrees with the schema.
Check context: file

## MUST let the server decide again

Client validation is a courtesy to the user. Anyone can send the request without the form.

Bad: a server that trusts a body because the form would not have allowed it
Good: the server validates with its own schema, a shared one where the contract is shared, and the form puts each returned error beside its field

Broken when: an endpoint a form posts to does not validate its input, or a server error for a field is shown only as a general failure.
Check context: pull request

## NEVER lose what the user typed

Bad: a form cleared by a failed submit, a re-render or a refetch
Good: the input stays through an error and a retry; a second submit while one is running is prevented; leaving with unsaved changes asks first where the loss would matter

Broken when: a failed submit or a background refetch resets fields the user filled, or a form can be submitted twice at once.
Check context: file
