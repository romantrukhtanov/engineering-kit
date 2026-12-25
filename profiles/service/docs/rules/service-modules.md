# Service modules

How a NestJS service is divided. In a service, two general rules are replaced:

- The rule to import a module through its `index.ts`. For framework modules and providers, the public API is what the module lists in `exports`: its own documentation warns that barrel files for these classes cause circular imports. Import such a class from its own file, in code and in tests, and reach another module's providers only by importing that module. Plain folders without a framework module, and packages, keep their index.
- The rule to name a file after its export. A framework class lives in `<subject>.<role>.ts`, such as `billing.service.ts` holding `BillingService`.

## In short

- MUST make one module per subject, and export only what others need
- NEVER make a module global to save an import
- NEVER resolve a circular dependency with a forward reference
- MUST keep providers singletons unless a shorter lifetime is needed
- MUST keep the way in thin
- MUST inject what is outside the process through a token that exists at run time

## MUST make one module per subject, and export only what others need

A module encapsulates its providers. What it exports is a promise to every module that imports it.

Bad: `SharedModule` that exports everything; a `UsersModule` exporting its repository so that other modules can query users their own way
Good: `BillingModule` exporting `BillingService` with the operations others call; its repository, mappers and helpers stay private

Broken when: a module is named by kind instead of subject, exports a provider that no other module injects, or exports its data access so that others can bypass its rules.
Check context: pull request

## NEVER make a module global to save an import

A global module is a dependency that appears in no import list: nobody can see who uses it or what breaks when it changes.

Bad: `@Global()` on a feature module
Good: global only for what every module needs and that has no business meaning: configuration, logging, the database connection

Broken when: a module with business logic is marked global, or a new global module is added without a recorded reason.
Check context: pull request

## NEVER resolve a circular dependency with a forward reference

Two modules that need each other are one module, or both need a third. A forward reference makes the cycle work and keeps the design problem.

Bad: `forwardRef(() => OrdersModule)` between orders and payments
Good: move what both need into a module below them, or let one publish an event the other handles

Broken when: new code adds a forward reference between modules or providers.
Check context: file

## MUST keep providers singletons unless a shorter lifetime is needed

A request-scoped provider is built again for every request, and makes everything that depends on it request-scoped too.

Bad: a request-scoped service used to carry the current user through the call chain
Good: singletons that receive the user, the tenant or the request id as an argument, or read it from an async context store set once at the edge

Broken when: a provider is request-scoped without a recorded reason why a singleton cannot do the job.
Check context: file

## MUST keep the way in thin

A controller, a job processor and a bot handler are transport: it should be possible to add a second way in without copying a rule.

Bad: a controller method that queries the database, applies a discount and sends an e-mail
Good: a method that takes validated input and the caller's identity, calls one operation, and maps the result to a response

Broken when: a controller, a job processor or a message handler contains a business decision, a database query or a call to an outside service.
Check context: file

## MUST inject what is outside the process through a token that exists at run time

An application class that names a provider's SDK cannot be tested without it and cannot change provider without being rewritten. And a TypeScript type or interface does not exist when the program runs: the container cannot inject by one, and fails at start-up.

Bad: `constructor(private readonly client: VendorPaymentClient)` in a use case; `constructor(private readonly payments: PaymentGateway)` where `PaymentGateway` is a type and nothing names a token
Good: an abstract class `PaymentGateway` that is both the contract and the injection token; or a type, injected with an explicit token, `@Inject(PAYMENT_GATEWAY)`. The module binds the adapter for the provider to that token

Broken when: an application or domain file injects or imports a concrete client of an outside system, or a constructor parameter typed with a type or an interface has no explicit injection token.
Check context: file
