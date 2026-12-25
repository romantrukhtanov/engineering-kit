# Configuration and observability

How a program learns its settings, and how you learn what it did.

## In short

- MUST read configuration in one place, once, and validate it
- MUST keep build-time and run-time settings apart
- MUST commit an example of the environment, never the environment
- MUST treat a leaked secret as leaked
- MUST report failures through one place
- MUST log events a machine can read, with an id that ties them together
- PREFER a number to an impression

## MUST read configuration in one place, once, and validate it

A missing variable should stop the start-up with its name, not surface an hour later as `undefined` in a request.

Bad: `process.env.API_URL` read in the middle of a module, with a fallback string
Good: one environment module per app, split into a server part and a public part where code ships to a browser; each parses its variables with a schema at start, exports typed values, and fails with the list of what is wrong

Broken when: code outside those modules reads the environment, or a variable is used without having been validated at start.
Check context: file

## MUST keep build-time and run-time settings apart

A value baked into a bundle at build time is public and fixed. Treating a secret or a per-environment address as one ships it to everyone or pins it for ever.

Bad: a private key in a variable the bundler inlines; one build per environment because the API address is compiled in
Good: public, build-time values named as the bundler requires and listed as public; everything else read at run time on the server

Broken when: a variable that the bundler exposes to client code holds a secret, or a setting that differs between environments is fixed at build time without a recorded reason.
Check context: pull request

## MUST commit an example of the environment, never the environment

A newcomer needs the list of variables. Nobody needs the values.

Bad: `.env` in git; a variable added in code and nowhere else
Good: `.env.example` with every variable, a comment on what it is, and a fake value; real files ignored by git

Broken when: a pull request adds a variable without its line in the example file, or a file with real values is tracked.
Check context: pull request

## MUST treat a leaked secret as leaked

Deleting it from the next commit does not take it out of history, forks or caches.

Good: revoke and replace the secret first, then remove it, then say what was exposed and for how long

Bad: a force-push that rewrites history and a hope that nobody cloned in between

Broken when: a credential that reached a commit, a log, a build output or a message is still valid.
Check context: pull request

## MUST report failures through one place

Twenty call sites that each talk to the reporting service are twenty places to forget redaction, context and sampling.

Bad: the reporting service's client imported across the code
Good: one `reportError` per runtime of the app, the browser and the server, that adds the release and a request or operation id and strips what must not leave; only it and that runtime's start-up file import the service's client

Broken when: a module other than a runtime's `reportError` and its start-up file imports the reporting client, or a package reports on its own instead of leaving that to the app.
Check context: pull request

## MUST log events a machine can read, with an id that ties them together

A line of prose cannot be filtered, counted or joined to the request that caused it.

Bad: `console.log('user saved ok')`
Good: a structured record with a level, an event name, the request or operation id and chosen fields; one logger for the app

Broken when: server code writes free text with `console`, or a log record written while handling a request or a job carries no id that connects it to that request or job.
Check context: file

## PREFER a number to an impression

"It feels slow" and "it works on my machine" cannot be acted on.

Bad: "it seems slower since last week"
Good: a timing for each outside call, a count of failures by kind, the release that produced each record, and source maps uploaded so a stack trace names a line of the source

Broken when: a production failure cannot be tied to a release, or the stack trace of a minified build cannot be read.
Check context: pull request
