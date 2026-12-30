# React components

> Draft. Verify against the project and remove this notice before adoption.

Keep rendering pure. Derive values from props and state during render. Reserve effects for synchronizing with external systems and clean up subscriptions and observers.

Call hooks unconditionally at the top level. Give list elements stable keys from their identity. Keep state near its owner and pass explicit inputs and callbacks across component boundaries.

Test observable behavior after rerenders, unmounts and changes to inputs. Use a real browser when correctness depends on layout or focus.
