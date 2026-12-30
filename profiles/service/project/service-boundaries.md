# Service boundaries

> Draft. Verify against the project and remove this notice before adoption.

Parse configuration at startup and validate incoming requests before invoking application logic. Check authorization for the requested resource and operation on the server.

Keep transport details outside domain operations. Define transaction boundaries explicitly. For retryable writes, document the idempotency key and test two concurrent deliveries.

Plan schema changes for overlapping application versions. Test startup, graceful shutdown, dependency failure and recovery. Keep logs free of credentials and request bodies.
