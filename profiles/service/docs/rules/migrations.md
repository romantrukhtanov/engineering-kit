# Migrations

A migration runs once, on data you cannot see, while the old code is still serving requests.

## In short

- NEVER change a migration that others have applied
- MUST use the development command only in development
- MUST read the SQL of every migration before committing it
- MUST change the schema in steps the running code survives
- MUST keep slow and locking work out of the schema step
- MUST be able to say how a migration is undone

## NEVER change a migration that others have applied

The tool records what it ran. A file that no longer matches that record makes environments differ, and the tool may only warn about it.

Bad: fixing a typo in a migration that is on the main branch; deleting one to "clean up"
Good: a new migration that corrects the old one. A draft that exists only on your branch and your own disposable database may be recreated freely

Broken when: a pull request edits, renames or deletes a migration file that exists on the main branch or was applied to a shared environment.
Check context: pull request

## MUST use the development command only in development

The command that creates migrations may offer to reset the database when it finds a difference. The command that applies them never does.

Bad: the development migrate command in a deploy script or against a shared database
Good: create with the development command on a local database; apply with the deploy command in CI and in every shared environment, as a step of its own before the new code starts

Broken when: a script that can run against a shared or production database calls the command meant for creating migrations, or resets or pushes the schema directly.
Check context: pull request

## MUST read the SQL of every migration before committing it

The tool writes what the schema difference implies, not what you meant. A rename becomes a drop and an add, and the data is gone.

Bad: committing the generated file unread
Good: create the migration without applying it, read it, and rewrite what loses data or cannot succeed: a rename as a rename; a new required column added as nullable or with a constant default, filled, then made required

Broken when: a migration drops a column or a table without the pull request saying that this is intended, or adds a constraint that rows already in the table cannot satisfy.
Check context: pull request

## MUST change the schema in steps the running code survives

During a deploy the old code and the new schema run together, or the new code and the old schema. A change both cannot survive is an outage.

Bad: renaming a column and the code that reads it in one release; a backfill that overwrites what the new code has just written
Good: expand, then contract. Add the new column or table; write to both; copy the old data across without overwriting newer values; switch the reads; stop writing the old; remove it in a later release, when no supported version reads or writes it

Broken when: a version of the application that is still running cannot work with the schema as it stands between steps, a backfill can overwrite a newer write, reads are switched while a writer that knows only the old column is still running or before the two are shown to agree, or the old column is removed while something still uses it.
Check context: pull request

## MUST keep slow and locking work out of the schema step

A statement that scans or rewrites a large table holds its lock until it finishes, and every query behind it waits.

Bad: an update over a whole large table inside the schema migration; a plain index build on a large table; a foreign key or a check added in one statement to a table with millions of rows
Good: the schema step alone, with a lock timeout set on the connection that runs the migrations, so that a statement that cannot get its lock gives up instead of blocking the queue behind it. Data copied afterwards by a job that works in batches, can be stopped and resumed, and is safe to run twice. In PostgreSQL: an index on a large table built concurrently, as the only statement of its migration and outside a transaction, and an invalid index dropped and rebuilt if the build fails; a foreign key or a check on a large table added without validation, the existing violations repaired, then validated in a later migration; a unique constraint, which cannot be added that way, made from a unique index built concurrently and then attached

Broken when: a migration can wait for a lock without limit, adds a constraint whose validation cannot succeed, or holds a lock that blocks ordinary writes while it scans or rewrites a table that can be large.
Check context: pull request

## MUST be able to say how a migration is undone

During an incident is the wrong time to find out that the dropped column was the only copy.

Bad: a destructive migration with no word on going back
Good: for each migration, one line in the pull request: how to go back, or that going back means restoring from a backup, and when that backup was last proven to restore

Broken when: a migration that removes or rewrites data has no stated way back.
Check context: pull request
