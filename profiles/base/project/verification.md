# Verification

> Draft. Verify against the project and remove this notice before adoption.

Exercise the public behavior of the smallest affected module. Give each test a name that states the action and observable result. A regression test must fail on the original defect and pass with the fix.

Cover ordinary input, boundaries and failure paths. For stateful changes, include repeated actions and recovery after failure. Replace external time, network and storage only where needed for deterministic results.

Keep assertions specific. Never weaken a fixture or skip a failing test to make a change pass. Remove focused tests before submitting. Record the commands run and any gaps in coverage.
