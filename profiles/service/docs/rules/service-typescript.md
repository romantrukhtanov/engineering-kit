# TypeScript in a service

What differs on a server with dependency injection. The general TypeScript rules still hold.

## In short

- MUST import a class that is injected as a value, never as a type
- MUST take the types of a request and a response from their schemas
- MUST type what crosses a process boundary as unknown until parsed

## MUST import a class that is injected as a value, never as a type

Dependency injection reads the class of each constructor parameter at run time. A type-only import is erased, and the container then fails to resolve the dependency. When the class appears only in a constructor parameter's type annotation, neither the compiler nor the linter reports the type-only import: the service's lint preset switches off the check that would suggest such imports, and nothing replaces it. Passing a type-only import to a decorator is a compiler error.

Bad: `import type { BillingService } from './billing.service.js'` for a constructor parameter
Good: a plain import for every class that is injected by its class or decorated; a parameter injected through an explicit token or a factory may be annotated with a type; type-only imports for types

Broken when: a class that the container resolves by its class, as a constructor parameter or in a decorator, is imported with `import type`, or the service has no test that starts the real application and uses its injected dependencies.
Check context: file

## MUST take the types of a request and a response from their schemas

A hand-written type next to a schema is a second definition that drifts from the first.

Bad: `type CreateInvoiceBody` written beside `createInvoiceSchema`
Good: the handler's parameter typed as the schema's inferred output, with the schema itself bound to that parameter for validation, and kept in the contracts package where a client can import it

Broken when: the type of a request part or a response is declared apart from the schema that validates it, or a parameter has the schema's type while no schema is bound to it.
Check context: file

## MUST type what crosses a process boundary as unknown until parsed

A queue payload, a cache entry, a row of JSON and another service's reply were all written by some other version of some other code.

Bad: a job handler that trusts its payload's declared type; a JSON column read straight into a domain type
Good: `unknown` in, a schema, then the typed value; for stored data, a version in the payload and a parser that accepts the older ones

Broken when: data read from a queue, a cache, a JSON column or another service is used without being parsed, or a stored payload has no way to tell its version.
Check context: file
