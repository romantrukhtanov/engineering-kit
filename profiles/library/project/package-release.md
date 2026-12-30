# Package verification

> Draft. Verify against the project and remove this notice before adoption.

Justify any runtime dependency and check its license and effect on consumers. Document which framework dependencies consumers must provide.

Keep the declared entry points, module formats, type information and side effects consistent with what consumers actually receive. Test each supported entry point. Ship another module format only with a corresponding consumer test.

Pack the release candidate and install the archive in a clean consumer. Verify imports, type checking and runtime behavior without workspace aliases. Inspect the archive for secrets and unintended files. Publish only the tested contents and document compatibility and migration notes.
