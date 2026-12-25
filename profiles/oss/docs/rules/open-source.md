# Open source

The repository is public. Everything in it, and everything ever committed to it, can be read by anyone, and everything sent to it comes from strangers.

## In short

- NEVER put private material into the repository
- MUST read what an outside contribution would run
- MUST keep secrets away from workflows that run untrusted code
- MUST keep the project's public papers current
- MUST know the licence of everything that ships
- NEVER claim what the repository cannot show
- MUST release by a written procedure
- MUST answer a vulnerability in private first

## NEVER put private material into the repository

History is public too. A file removed in the next commit is still there.

Bad: a real customer's file as a fixture, an internal address in an example, a screenshot with someone's data
Good: synthetic data made for the test, example domains, invented names

Broken when: code, a fixture, a document or a commit message holds a credential, a private address, a real person's data other than the public credit of authors and contributors, or material from an employer or a client.
Check context: pull request

## MUST read what an outside contribution would run

A pull request from a stranger can add code that runs on install, in CI or on a maintainer's machine, far from the lines the description talks about.

Bad: approving a typo fix that also touches a workflow file
Good: the review names every install script, workflow, build hook and binary the contribution adds or changes, and what each does

Broken when: a pull request from an outside contributor adds or changes an install script, a workflow, a build hook or a binary file that the review does not mention.
Check context: pull request

## MUST keep secrets away from workflows that run untrusted code

A workflow that runs a fork's code with a token or a secret in reach hands it to the fork.

Bad: a workflow with the default token permissions that checks out a fork's code and runs its tests
Good: every job declares the least `permissions` it needs; the checkout does not keep credentials on disk; a workflow triggered by `pull_request_target` or `workflow_run`, or one that holds secrets or publishes, never checks out or runs code from the pull request; every third-party action is pinned to a full commit id

Broken when: a job that runs code from a pull request can read a secret, has write access or keeps the checkout's credentials, a privileged job checks out or runs the pull request's code, or an action is not pinned to a full commit id that belongs to the action's own repository.
Check context: pull request

## MUST keep the project's public papers current

A stranger decides in a minute whether to trust the project, from the README.

Bad: a README that still describes the option removed two releases ago
Good: a README that says what it is, who it is for, how to start, what it does not do, and how it honestly compares; `CONTRIBUTING.md` with how to set up, test and send a change; `SECURITY.md` with a private way to report a vulnerability; a licence file; a changelog

Broken when: a change a user can see has no changelog entry or pending change file, or makes a statement in the README or the docs false, or one of these files is missing.
Check context: pull request

## MUST know the licence of everything that ships

Code copied in, a dependency and a bundled asset each come with terms. Some cannot be combined with the project's licence, and some require a notice.

Bad: a function pasted from an answer online, a font file with no source
Good: the origin and licence of any copied code noted where it sits; dependencies' licences checked against the project's own; required notices included in what is published

Broken when: a pull request adds copied code or a bundled asset without its origin and licence, a dependency whose licence the project's does not allow, or a published artefact lacks a notice its contents require.
Check context: pull request

## NEVER claim what the repository cannot show

A claim a reader cannot check costs the project its credibility the first time one turns out wrong.

Bad: "the fastest", "production ready", "used by thousands"
Good: a number with the benchmark that produces it, a limitation stated plainly

Broken when: the README, the docs or a release note makes a claim about speed, size, quality or adoption with no measurement in the repository behind it.
Check context: pull request

## MUST release by a written procedure

A release is the one action that cannot be taken back: a published version is cached by registries and mirrors for good.

Bad: `npm publish` from a laptop with uncommitted changes
Good: `docs/release.md` with the steps; versions from the changes merged since the last one; the tag, the package and the notes produced by one workflow run; publishing rights held by the workflow, not a laptop. The first version of a new package may be published by the owner by hand, where the registry links a workflow only to a package that exists; every later one comes from the workflow.

Broken when: the release procedure lets a version be published from a working copy, lets a published tag be moved or a version be replaced, or lets a release, a tag, a name reservation or a change of visibility happen without the owner's explicit approval.
Check context: pull request

## MUST answer a vulnerability in private first

A fix discussed in a public issue is an exploit guide until it ships.

Bad: "fix XSS in the preview" as a public commit message a week before the release
Good: the report arrives through the private channel in `SECURITY.md`, the fix is prepared privately, the advisory is published with the fixed release

Broken when: details of an unfixed vulnerability appear in a public issue, pull request or commit message.
Check context: pull request
