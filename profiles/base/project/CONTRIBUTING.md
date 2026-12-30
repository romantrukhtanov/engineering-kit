# Contributing

> Draft. Verify against the project and remove this notice before adoption.

Start with the [architecture](docs/architecture.md) and any instructions in the part of the project you are changing. Use the package manager and runtime specified by the repository. Check the lockfile and CI workflow before installing dependencies.

## Make a change

1. Describe the behavior you want and find an example of a similar change.
2. Add a test that exposes the bug or defines the new behavior. Keep unrelated refactors separate.
3. Run the affected tests, then the formatting, lint, type and build checks used by CI. If a check is unavailable, say which one and why.
4. Explain the behavior change, compatibility impact and verification in the pull request. Update public examples when the contract changes.

## Engineering guides

- [Naming](docs/rules/naming.md) and [module boundaries](docs/rules/module-boundaries.md) for new code and refactors.
- [Error handling](docs/rules/errors.md) for failure paths and input validation.
- [Verification](docs/rules/verification.md) for tests and regression coverage.

Read the additional [topic guides](docs/rules/) relevant to your change. Keep the guides current when project conventions change.
