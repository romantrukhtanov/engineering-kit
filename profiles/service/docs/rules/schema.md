# The database schema

The schema outlives the code that was written against it. These rules are for the Prisma schema; their substance holds for any other tool.

## In short

- MUST split the schema by subject, with one main file
- MUST name models and fields for the code, and map them to names for the database
- MUST let the database enforce what it can express
- MUST know how each frequent query finds its rows
- MUST decide what happens to the children when a parent is deleted
- MUST store money, time and identifiers in types made for them

## MUST split the schema by subject, with one main file

One file with sixty models is where merge conflicts and forgotten relations live.

Bad: a single schema file that everyone edits; files split by kind, such as all enums together
Good: a schema folder with a main file that holds the datasource and the generator, and one file per subject, such as `billing.prisma` and `identity.prisma`, each holding the models and enums of that subject; the migrations folder beside the main file, where the tool requires it

Broken when: models of unrelated subjects share a file, or a new model is added to a file of another subject.
Check context: file

## MUST name models and fields for the code, and map them to names for the database

Code reads best with one convention and SQL with another. The mapping is declared once.

Bad: a model named `users`; a field named `created_at` in the client; a table whose name changes when a model is renamed
Good: models singular in PascalCase and fields in camelCase; each model mapped to a plural snake_case table, and each stored field whose database name differs from its code name mapped to its snake_case column, so that renaming in code never renames in the database by accident. An enum in the schema is fine: the domain keeps its own union of literals

Broken when: a model has no explicit table name, a stored field whose database name should differ has no mapping, or a rename in the schema produces a drop and an add in the migration.
Check context: file

## MUST let the database enforce what it can express

A rule checked only in code is broken by the next script, the next service and the next race.

Bad: uniqueness checked by a query before the insert; a required relation that is nullable "for now"; a status stored as free text
Good: `NOT NULL`, unique constraints, foreign keys, and enums or check constraints for closed sets, with the code's check kept only to give a friendly message first. With soft deletes, uniqueness among the rows that are not deleted, by a partial unique index. In a service with tenants, the tenant in every unique key that is unique per tenant. For an invariant no constraint can express, the protection against concurrent writers written down beside it

Broken when: an invariant that `NOT NULL`, a unique, foreign key or check constraint can express has none, or a uniqueness rule is enforced only by reading before writing.
Check context: pull request

## MUST know how each frequent query finds its rows

PostgreSQL does not create an index for the referencing side of a foreign key: a join or a cascade through it scans the table. And an index nobody uses slows every write.

Bad: a foreign key that is joined on, with no index; an index on every column "just in case"
Good: an index for each foreign key that is joined or cascaded through, and for the filter and the sort of each query that runs per request or per job on a table that grows, confirmed against the query plan when the table is large

Broken when: a query that runs per request or per job on a growing table, or a cascade, has no reviewed plan that suits the number of rows it is expected to touch. A scan is the right plan for a query that reads most of a table.
Check context: pull request

## MUST decide what happens to the children when a parent is deleted

The default is whatever the tool picks, and it is rarely what the product means.

Bad: a relation with no stated action; a cascade that silently removes invoices with their customer
Good: on the side that holds the foreign key, an explicit choice: cascade for what has no meaning alone, restrict for what must be dealt with first, set null for what may be orphaned; a join model of its own where a many-to-many relation needs a say in this; and a soft delete, a deleted-at time, where the record must survive for the books, with every read filtering it

Broken when: a foreign key is added without an explicit action on delete, or a cascade can remove records that money, law or history require to keep.
Check context: file

## MUST store money, time and identifiers in types made for them

A wrong type here is silent for months and then costs real money or a missed appointment.

Bad: a price in a floating-point column; a timestamp column without time zone; an auto-increment id exposed in addresses
Good: money as a whole number of the smallest unit in a wide integer column with its currency beside it, mapped at the edge to the contract's amount in minor units, refusing a value past the safe integer range; a decimal only for rates and for prices below the smallest unit. A moment in a timestamp-with-time-zone column, which the ORM uses only when the field says so. For a future local event, the name of its time zone stored as well, because the column keeps the instant and not the zone. Calendar dates as dates. Public identifiers that cannot be guessed or counted

Broken when: an amount is stored in a floating-point type or without its currency, an amount sent to a client can exceed the safe integer range, a conversion ignores the currency's number of minor digits or the one shared rounding rule, a moment is stored in a column type without time zone, a future local event is stored without the name of its zone, or a sequential internal id is the only identifier a client sees.
Check context: file
