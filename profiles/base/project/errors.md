# Error handling

> Draft. Verify against the project and remove this notice before adoption.

Validate external input at the boundary. Distinguish invalid input from an unavailable dependency so callers can decide whether to retry. Document which failures are expected and how callers identify them.

Handle an exception only where recovery or useful context is possible. Preserve its cause when wrapping it. Avoid empty catches and silent fallback values that look like successful results.

Report a failure once, at the boundary responsible for it. Never include credentials, personal information or raw request bodies in diagnostics. Test the failure and the state left behind.
