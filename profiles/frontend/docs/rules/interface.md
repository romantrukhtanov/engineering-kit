# Interface

Styling, accessibility and translated text. One styling approach and one component base for the whole app, recorded in `docs/architecture.md`; the defaults are in [web-app.md](web-app.md).

## In short

- MUST take colours, spacing and type from tokens
- MUST build from the shared components before making a new one
- MUST make every control work from the keyboard and for a screen reader
- MUST query the interface in tests the way a user finds it
- MUST respect the user's settings
- MUST keep text out of the code when the app is translated

## MUST take colours, spacing and type from tokens

A value typed by hand is a value that will not change with the theme.

Bad: `color: #1a73e8`, `margin: 13px`
Good: the token for the primary colour, a step of the spacing scale

Broken when: a new style uses a raw colour, a size off the scale or a font declared outside the theme.
Check context: file

## MUST build from the shared components before making a new one

A second button that looks almost the same is how an interface stops being one.

Bad: a styled `div` with a click handler
Good: `Button` from the shared UI, extended with a variant if the design needs one

Broken when: a pull request adds an element that repeats a shared component's job, or a `div` or `span` with a click handler where a button or a link belongs.
Check context: pull request

## MUST make every control work from the keyboard and for a screen reader

It is a requirement of the product, not a finish for later.

Bad: an icon button with no name; a dialog that leaves focus behind it; an error shown only in red
Good: a real `button`, `a`, `input` or `label`; a visible focus indicator; a name for every control; a text alternative for an image that carries meaning and `alt=""` for one that decorates; focus that moves into a dialog and returns on close; colour never the only signal

Broken when: the changed flow cannot be completed by keyboard, a control has no accessible name or no visible focus indicator, an image that carries meaning has no equivalent text or a decorative one is announced, focus is lost when a dialog opens or closes, or a state is told by colour alone.
Check context: pull request

## MUST query the interface in tests the way a user finds it

A test that finds a button by its role and name also proves it has one.

Bad: `container.querySelector('.submit')`
Good: `getByRole('button', { name: 'Save' })`

Broken when: a UI test finds an element by a class, a tag or a test id while a role, a label or a text would do.
Check context: file

## MUST respect the user's settings

The system already knows what this person needs.

Bad: a card with a fixed pixel height that cuts off longer text
Good: a layout that holds at 200% zoom and at 320 pixels wide, logical properties so it mirrors for right-to-left text, motion reduced when the system asks, both colour schemes if the app has themes

Broken when: text enlarged to 200%, or a width of 320 CSS pixels, loses content or function; new styles fix a width or a height in pixels around text, use left and right where start and end are meant, or animate without a reduced-motion alternative.
Check context: pull request

## MUST keep text out of the code when the app is translated

A message the translation tooling cannot find stays untranslated, and one built by joining pieces cannot be put into another language's word order.

Bad: `'You have ' + count + ' files'`
Good: one message with a plural form and the count as a variable, in the form the project's translation tooling extracts, and typed so a missing one fails the build

Broken when: user-facing text in an app that has translations is written where the translation tooling cannot find it, or a sentence is assembled from fragments.
Check context: file
