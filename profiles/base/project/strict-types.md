# TypeScript

> Draft. Verify against the project and remove this notice before adoption.

Check the effective compiler settings. Preserve existing strict checks and plan any migration to stricter settings explicitly. Represent mutually exclusive states with discriminated unions and handle every variant. Check indexed lookups for missing values before using them.

Treat external values as `unknown` until validated. Narrow them with guards instead of bypassing checks with `any`, non-null assertions or unchecked casts. Convert unknown thrown values into errors at the boundary.

Use type-only imports for erased types. Preserve runtime imports for constructors that are needed at runtime. Await promises or explicitly handle rejection. Run the compiler for each affected package.
