# Web app: stack, routing and speed

What a web app is built on, how its pages reach a user, and what "fast" means.

## In short

- MUST decide how each kind of page is rendered, before building it
- MUST give an indexable page what a crawler and a share need
- MUST split code by route
- MUST measure before claiming something is fast or small

## Defaults

Each default has the condition for choosing otherwise. What a project chose goes in the stack table of `docs/architecture.md`. Apply the base and frontend checks in the web app's lint config. In a mixed workspace, scope the frontend rules to the web app. Adapt default export exceptions to the framework's route and entry files.

| Area | Default | Choose otherwise when |
|---|---|---|
| Build | Vite | the framework you chose brings its own |
| Routing and rendering | React Router in framework mode: pages built ahead of time or rendered on the server where they must be found, a single-page app behind sign-in | the hosting or a feature you need is built around another framework: record which and why |
| Server data | TanStack Query | the framework's own data loading already caches and revalidates what the app needs |
| Client store | Zustand, after [client-state.md](client-state.md) says a store is needed at all | never a second store library in one app |
| Forms | React Hook Form with a schema resolver | a form of one or two fields: a plain form element and the schema |
| Schemas | `zod` | the bundle budget is unusually tight: its smaller variant |
| Styling | Tailwind CSS, with design tokens in the theme | the design is built on a UI kit that ships its own styling |
| Components | unstyled accessible primitives, with the styled components kept as code in the repository | a complete UI kit is the design's foundation |
| Dates | `Intl` for formatting; `date-fns` for arithmetic, with its time zone companion package where named zones are needed | every supported browser and runtime has `Temporal` without a flag |
| Tests | Vitest for modules and components; Playwright for flows in a real browser | the framework ships its own runner |
| Architecture linter | Steiger with its recommended rules for Feature-Sliced Design, and the rule against wildcard exports switched on, run by `check` on each app's source | never without a replacement that checks layers and public APIs |

## MUST decide how each kind of page is rendered, before building it

Where the HTML is made affects how reliably a search engine finds a page's content, how fast the page appears and what it costs to run. It is hard to change afterwards.

Bad: a marketing page rendered only in the browser; a dashboard behind sign-in rendered on a server for no reason
Good: for each kind of page, one line in `docs/architecture.md`: rendered at build time, on the server per request, or in the browser, and why

| Page | Default |
|---|---|
| Public and should be found: landing, pricing, docs, articles | HTML made at build time or on the server |
| Public and personal to a request | on the server, marked so that no shared cache stores it |
| Behind sign-in | in the browser |

Broken when: the HTML the server sends for a page that should be indexed lacks the page's main text and links, the rendering of a new kind of page is not recorded, or HTML or data made for one user can be stored by a shared cache and served to another.
Check context: pull request

## MUST give an indexable page what a crawler and a share need

Good: a unique title and description, a canonical address, a real status code (a missing page answers 404, a moved one redirects), headings in order, and a preview image

Bad: one title for every page; a "not found" screen served with status 200

Broken when: an indexable route has no title and description of its own or no canonical address, or a missing page answers with a success status.
Check context: pull request

## MUST split code by route

Nobody should download the settings page to read the landing page.

Bad: every page imported at the top of the router
Good: each route loaded on demand, with a fallback while it loads, and what a first screen needs kept out of lazy chunks

Broken when: a new route is imported eagerly into the entry bundle without a reason, or a lazily loaded route has no loading state.
Check context: pull request

## MUST measure before claiming something is fast or small

Speed is a number from a tool, on a mid-range phone, not a feeling on a laptop.

Bad: "this should be faster"
Good: a budget for the size of each entry point checked in CI, images with dimensions and lazy loading below the fold, fonts that do not block text

Broken when: a pull request adds a dependency to the first load without the size it adds, exceeds the project's budget, or claims a gain with no number.
Check context: pull request
