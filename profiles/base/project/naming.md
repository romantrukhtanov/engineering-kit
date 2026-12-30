# Naming and readability

> Draft. Verify against the project and remove this notice before adoption.

Name a value by what it contains. Prefer `uploadedFiles` to `data` and `remainingWidth` to `tmp`. Include units when a number could be ambiguous, such as `timeoutMs`. Use a positive question for a boolean, such as `isReady` or `hasSelection`.

Use a verb that describes the whole operation. A function named `validateRequest` should not save the request. Split validation and persistence if callers need them separately.

Use braces around conditional bodies and early returns for exceptional cases. Replace nested conditional expressions with named decisions. Follow the project formatter for object layout. Explain surprising constraints in a short comment and leave routine mechanics to the code.
