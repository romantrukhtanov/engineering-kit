# Service: stack and shape

A service is a part that runs on a server and answers requests, jobs or messages: an API, a bot, a worker. This file is its defaults, its shape, and how it starts and stops.

## Defaults

Each default has the condition for choosing otherwise. What a project chose goes in the stack table of `docs/architecture.md`.

| Area | Default | Choose otherwise when |
|---|---|---|
| Framework | NestJS, as an ES module package | the service is one small handler: a plain HTTP framework, with the same separation of responsibilities |
| Database | PostgreSQL | the data is not relational, or the platform dictates another |
| Data access | Prisma, its schema split by subject | a query pattern the ORM cannot express well dominates the service: a query builder or plain SQL, for the whole service, recorded as a departure |
| Input and output schemas | `zod`, shared with the clients through the contracts package | the service has no client in this repository and needs API documentation generated from decorated classes |
| Queues and background jobs | a Redis-backed queue through the framework's queue module | the platform provides a managed queue |
| Tests | Vitest; the same database engine as production, in an isolated local instance, for anything that touches data. A local database is test infrastructure, not an outside system to fake | an in-memory substitute for the database is never the answer |
| Lint | apply the base and service checks to the service | in a workspace, limit service exceptions to service files |

## Setting it up

The compiler: the service's `tsconfig.json` applies the base compiler settings and adds `experimentalDecorators` and `emitDecoratorMetadata`, which dependency injection needs. The package is an ES module, with the module settings for the runtime, so that the base preset's module syntax setting and the decorators work together. The metadata polyfill the framework needs is loaded before the application starts, and the test runner's transform emits the same decorator metadata as the build: without it the application can start with a dependency that is `undefined`.

Use the workspace's shared configs and apply service exceptions in the service package. Check that a web app in the same workspace still enforces its own type import rules.

The first steps of a new service, after the workspace exists: the contracts package; the service's build; the environment module, parsed once and handed to the framework's config module, so that nothing reads a variable by its name; the logger; the one error filter; the one validation pipe; authentication applied to everything; the health routes; the database module; then one endpoint through every layer it needs, with its schema, its migration and a test that starts the real application.

## In short

- MUST keep business decisions free of the framework and the database
- MUST separate responsibilities, and add a layer only when it has something to hold
- MUST stop in order
- MUST say truthfully whether the service is alive and whether it is ready
- NEVER keep state in the process that a second copy would not have
- MUST test a service at the level where the bug would be

## MUST keep business decisions free of the framework and the database

A rule that needs a request object or a database record to run can only be tested through them, and changes whenever they do.

Bad: a function that computes a refund from the request object; a domain function that takes the ORM's generated record and so depends on every column
Good: a domain function that takes and returns plain values of types the domain defines, and imports nothing of the framework; the adapter maps a record or a request to that narrow input. An application class that the framework must construct carries its injection decorators and nothing else of the framework

Broken when: a domain file imports the framework, the database client, an HTTP client, a queue client or a provider's SDK; an application file imports any of these other than the framework's dependency injection decorators; or a business decision takes one of their types in its signature.
Check context: file

## MUST separate responsibilities, and add a layer only when it has something to hold

Transport turns a request into a call. The application layer orders the steps of one operation. The domain decides. Infrastructure talks to the outside. These are responsibilities, not a required set of folders: an operation with no rule of its own needs no empty domain file and no wrapper that only forwards.

Bad: four files and three pass-through classes for an endpoint that reads one row; or one service class that parses the request, queries, decides and sends mail
Good: a controller and a repository for a plain read or write, with a service when another module calls the operation or there are steps to order; a use case and domain functions from the first real rule; as the service grows, `src/<subject>/` with `transport`, `application`, `domain` and `infrastructure` inside the subject

Broken when: an import points from a domain file to any other layer, from an application file to transport, or from a use case to a concrete infrastructure class, or a class that is not its module's exported API exists only to pass its arguments on to another.
Check context: pull request

## MUST stop in order

A platform restarts services all day. One that closes its database while a request is still being answered turns every deploy into a few failed requests.

Bad: `process.exit()` in a handler; connections closed in the first shutdown hook that runs; no shutdown hooks at all
Good: shutdown hooks switched on; on a stop signal, readiness fails first, the service stops taking new requests and jobs, finishes what is in flight or hands it back, and only then closes the database and the queue, in the hook that runs after the server has closed, all within the platform's grace period

Broken when: the service does not react to a stop signal, takes new work after one, closes a resource that work in flight still needs, or can outlast the grace period.
Check context: pull request

## MUST say truthfully whether the service is alive and whether it is ready

Two questions with two answers. A wrong "ready" sends traffic to a copy that cannot serve it. A readiness check that fails for an optional integration takes every copy out at once.

Bad: one health route that checks everything; readiness that calls the payment provider
Good: liveness says the process runs and checks no dependency; readiness checks only what the service cannot work without, each with a short timeout, and fails during shutdown; start-up fails loudly when configuration is wrong

Broken when: liveness depends on something outside the process, readiness passes without what the service needs or fails for something it can work without, or the service accepts work before it can serve it.
Check context: pull request

## NEVER keep state in the process that a second copy would not have

There will be two copies of the service, and each restart loses memory.

Bad: sessions, rate-limit counters, a queue, a schedule or a cache that must be consistent, held in a variable or a module-level map
Good: such state in the database or a shared store; a scheduled job that records a unique key for each scheduled occurrence before it acts, so that it takes effect once however many copies exist, since a lock alone is free again by the time the next copy looks; in-process memory only for what is safe to lose and safe to differ between copies

Broken when: correctness depends on a value that lives in one process's memory, or a scheduled operation can apply its effect twice for one scheduled occurrence.
Check context: pull request

## MUST test a service at the level where the bug would be

A fake of the database proves that the code agrees with the fake.

Bad: every test through mocked repositories; tests that share rows and pass only in one order
Good: a domain function tested directly; a use case tested with a fake of the interfaces it is given; a repository, a constraint, a transaction, a migration and a race tested against the real database engine, each test isolated from the others by its own transaction, schema or database; a test that starts the real application and calls through its injected dependencies, so that one that does not resolve, or resolves to nothing, fails there; responses checked against the shared schemas; for each protected resource, a test that one account cannot reach another's

Broken when: persistence, a constraint or concurrent behaviour is tested only against a substitute, tests depend on each other's data or order, no test starts the application's real module graph and uses what it injects, or a protected resource has no test with a foreign id.
Check context: pull request
