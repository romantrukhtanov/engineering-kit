# Feature-Sliced Design

A web app follows Feature-Sliced Design: the layers `app`, `pages`, `widgets`, `features`, `entities`, `shared`, each importing only from the layers below it, each slice reached through its public API. The [official documentation](https://feature-sliced.design) is the reference, and its linter checks the layer and slice imports. These are this profile's decisions on top of it; where one is stricter than the methodology, it says so.

Start with `app`, `pages` and `shared`. The other layers appear when code has earned them. With a framework that owns routing, its route files are the `app` layer and stay thin: a route file imports a page through that page's public API and adds only what the framework reads from it. A segment is internal to its slice: only the slice's own index is a public API, unless a segment is given one deliberately.

## In short

- NEVER extract before the second user
- MUST keep domain logic in model
- MUST name a slice by its role
- MUST resolve a cross-slice need before reaching sideways
- MUST keep shared free of the product
- MUST keep the public API of a slice small

## NEVER extract before the second user

A slice with one user is indirection, not reuse. A page owns its composition and the logic only it needs: reading one folder should explain one screen.

Bad: a new `entities/invoice` used by one page; a page that is ten imports from ten slices made for it alone
Good: `pages/checkout/` with its own `ui`, `model` and `api`, importing only what other pages share

Broken when: a new slice in entities or features is used by one page or one widget only. Count the places that use it, not the files that import it. A large, self-contained block of one page may be a widget.
Check context: pull request

## MUST keep domain logic in model

`model` holds the rules and the state of the domain. `lib` holds helpers that know nothing of it. `ui` renders. `api` talks to the server.

Bad: `shared/lib/applyCoupon.ts`
Good: `features/apply-coupon/model/applyCoupon.ts`

Broken when: a business rule or the state of a user action sits in a `lib`, `ui` or `api` segment, or in the shared layer. Domain decisions live in `model`.
Check context: file

## MUST name a slice by its role

A name says what kind of thing it is, so nobody has to open it to place it.

Bad: `features/cart`, `entities/add-to-cart`, `widgets/cartAndCoupon`
Good: `entities/cart` (a noun), `features/apply-coupon` (a verb and a noun), `widgets/checkout-sidebar` (a place on the screen)

Broken when: a feature's name has no verb, an entity's name has one, or a widget joins two features without rendering a part of the screen of its own. Names are in kebab-case and unique within their layer.
Check context: folder

## MUST resolve a cross-slice need before reaching sideways

Two slices of one layer that need each other are telling you the boundary is wrong.

Bad: `features/a` importing from `features/b`
Good: merge them, move the shared part down a layer, or compose them in the layer above

Broken when: a slice imports another slice of its own layer. Between entities, a cross-import through the `@x` public API made for that one consumer is allowed as a last resort. For features this is stricter than the methodology.
Check context: file

## MUST keep shared free of the product

`shared` holds what has no business logic: the UI kit, helpers, and the app's connection to the outside, which is the API client and its endpoints, the route paths, configuration and translations. Those four name the product's things because they must. The rest of `shared` should be liftable into another project unchanged, which is stricter than the methodology.

Bad: `shared/ui/InvoiceBadge.tsx`, `shared/lib/applyCoupon.ts`
Good: `shared/ui/Badge.tsx`, `shared/api/invoices.ts`, and `entities/invoice/ui/InvoiceBadge.tsx` that uses the badge

Broken when: a file in shared holds a business rule, imports from a layer above, or, outside the `api`, `routes`, `config` and `i18n` segments, names a concept of the product.
Check context: file

## MUST keep the public API of a slice small

What a slice exports, the rest of the app will come to depend on.

Bad: `export * from './ui'; export * from './model'`
Good: `export { ApplyCouponForm } from './ui/ApplyCouponForm'` and the two types its callers need

Broken when: a slice's index.ts re-exports a whole segment, or exports something that neither another slice nor the app layer imports.
Check context: pull request
