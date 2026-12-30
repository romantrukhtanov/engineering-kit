# Module boundaries

> Draft. Verify against the project and remove this notice before adoption.

Keep code that changes together in one module. A single file is enough until the implementation needs private collaborators. Name folders after a capability rather than a file type.

Expose only operations that callers need. Expose a small public entry point and keep internal dependencies private. Avoid importing another module’s internal files, even in tests.

Keep dependencies one-way. If two modules import each other, move their shared contract below both or merge them. Check the [architecture](../architecture.md) before introducing a dependency across packages.
