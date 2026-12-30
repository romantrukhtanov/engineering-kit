# Bot updates

> Draft. Verify against the project and remove this notice before adoption.

Validate webhook origin and payload before dispatch. Treat chat identity, sender identity and application permissions separately. Reject callbacks that are stale or belong to someone else.

Handle repeated updates without repeating effects. Persist the transition and its deduplication key together. Test concurrent updates for one conversation and recovery after a failed send.

Respect retry delays. Escape dynamic text for the chosen message format and handle users who block the bot without retrying indefinitely.
