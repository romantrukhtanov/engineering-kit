# Public API

> Draft. Verify against the project and remove this notice before adoption.

Every exported name, type, documented failure and observable default is part of the contract. Keep internal helpers private. Prefer the smallest operation a consumer can use independently.

Document inputs, units, return values, invalid input and side effects with a working example. Test calls through the public entry point, including a consumer compiled against the published types.

Check existing examples when changing behavior. Deprecate an API before removal and provide a migration path. Treat incompatible changes to documented behavior or types as breaking changes.
