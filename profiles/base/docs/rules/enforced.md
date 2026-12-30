# What the tools enforce

Use these tables to configure the project and review changes to its checks. Apply the base checks everywhere and the web and service checks only to the corresponding parts. See [setup](bootstrap.md) for verification. Use these tables when only the project checkout is available. If you have the kit, consult `profiles/<name>/tooling/` for the reference presets. With standalone `kit vendor --with-tooling`, the project also has copies under `tooling/`.

## NEVER switch a check off to get past it

A disabled check is a rule deleted for everyone, by the one person least placed to judge it.

Bad: `// oxlint-disable-next-line`, `@ts-expect-error` or `@ts-ignore` added to make a change pass
Good: fix the code; when the rule is wrong for the project, change the project's config in a commit of its own, with the reason, and record it as a departure

Broken when: a pull request adds a comment that disables a lint rule or a type error, or loosens a preset, without a recorded departure.
Check context: pull request

## The compiler

| Setting | What it stops |
|---|---|
| `strict` | values that may be absent used as if present; implicit `any` |
| `noUncheckedIndexedAccess` | `list[0]` and `map[key]` used without checking that something is there |
| `noImplicitOverride`, `noFallthroughCasesInSwitch` | a method that overrides by accident; a `case` that runs into the next |
| `isolatedModules`, `verbatimModuleSyntax` | code that only works with one bundler; a type import that survives as a real import |

## The linter, everywhere

Enable type-aware checks. In Oxlint, load the `typescript`, `import`, `promise` and `vitest` plugins and set the `correctness` category to `error`. Apply the explicit rules below as errors unless an exception is listed. Check that package overrides retain these plugins.

For ESLint, start with the recommended JavaScript and type-checked TypeScript rules. Apply the explicit checks below through the matching plugins. Compare the effective rules for imports, promises and tests as well. Report any gaps in coverage, even if the recommended sets pass.

<!-- preset: profiles/base/tooling/oxlint/base.json -->

| Check | What it stops | Why |
|---|---|---|
| `typescript/no-explicit-any` | `any` | it turns the compiler off for everything it touches |
| `typescript/no-non-null-assertion` | `value!` | a claim that something exists, checked by nobody |
| `typescript/consistent-type-assertions` | `value as Type`; `as const` and `satisfies` stay allowed | a claim about a shape, checked by nobody: parse the value, or narrow it with a type predicate or an assertion function, which need no cast |
| `typescript/consistent-type-definitions` | `interface`, except in a `.d.ts` file | one way to declare a shape. Merging into an existing declaration needs an interface: that goes in a declaration file |
| `typescript/consistent-type-imports` | a type imported as a value | so that types vanish from the output |
| `typescript/switch-exhaustiveness-check` | a `switch` over a union with a known member missing | a new member must fail the build, not fall through. For a union defined elsewhere, such as the events of a service, also add a default that reports a value the types did not expect |
| `typescript/no-floating-promises`, `typescript/no-misused-promises` | a promise nobody awaits or catches, including an async function handed to a callback that ignores it; `void` does not excuse one | a rejection with no owner fails in silence: await it, return it, or end it with a `.catch` that reports |
| `typescript/no-unnecessary-condition` | a check that can never be true or never be false | a defensive branch for a case the types already rule out is dead code that looks like care |
| `typescript/only-throw-error`, `typescript/use-unknown-in-catch-callback-variable` | throwing a string; a caught value treated as an `Error` | anything can be thrown: convert it first |
| `eslint/no-empty` | `catch {}` | a silent error path |
| `eslint/no-console` | `console` outside scripts | logs go through the logger |
| `eslint/curly` | an `if`, `else`, `for` or `while` without braces | a body on the same line is skipped by the eye and by the diff |
| `eslint/no-nested-ternary` | a ternary inside a ternary | a decision table hidden in punctuation: use a `switch` or early returns |
| `eslint/eqeqeq`, `eslint/prefer-const` | `==`; `let` that never changes | no coercion by surprise; a name that cannot change says so |
| `import/no-cycle` | modules that import each other | two modules that are one, or share a third. A cycle hidden behind a dynamic import is still a cycle |
| `import/no-default-export` | `export default`, except in config files and where a tool loads a file by its default export | a default export has no name where it is imported |
| `import/no-duplicates` | two imports of one module | one line per module |
| `vitest/no-focused-tests`, `vitest/no-disabled-tests` | `.only` and `.skip` left in | a suite that silently runs one test, or one fewer |

Test files may use `any`, `!` and `as`: a test builds odd inputs on purpose.

## The linter, in a web app

<!-- preset: profiles/frontend/tooling/oxlint/frontend.json -->

| Check | What it stops | Why |
|---|---|---|
| `react/rules-of-hooks` | a hook in a condition, a loop or after a return, in a component or in a hook of your own. The linter reports this and the next check under the name `react-hooks` | hooks are matched by order |
| `react/exhaustive-deps` | an effect that reads a value missing from its dependencies | a stale value from an old render |
| `react/set-state-in-effect` | an effect that only sets state | derive the value while rendering |
| `react/jsx-key`, `react/no-array-index-key` | a list without keys, or keyed by position | state that jumps to the wrong row |
| `react/only-export-components` | a component file that also exports something else; in a route file the exports a framework reads by name are allowed | fast refresh, and one thing per file |
| `jsx-a11y/alt-text`, `jsx-a11y/anchor-is-valid`, `jsx-a11y/label-has-associated-control` | an image without a text alternative; a link without a real `href`; a `label` tied to no control. A field with no label at all is not caught: that stays a matter for review | a control nobody can find |
| `jsx-a11y/click-events-have-key-events`, `jsx-a11y/no-static-element-interactions` | a click handler on a `div` | use a button or a link |
| `jsx-a11y/no-autofocus` | `autoFocus` | focus that moves without the user |
| `jsx-a11y/prefer-tag-over-role` | switched off | a `role` on a live region is correct markup |
| `import/no-default-export` | switched off for the route files and server entry file of the default framework layout | a framework loads these by their default export |

## The linter, in a service

<!-- preset: profiles/service/tooling/oxlint/service.json -->

| Check | What it does | Why |
|---|---|---|
| `typescript/consistent-type-imports` | switched off in the service's folder | dependency injection needs an injected class imported as a value: this check can suggest an unsafe type-only import for one. Nothing replaces it: a test that starts the real application catches the mistake |

## Other tools

| Tool | What it stops |
|---|---|
| The formatter | any argument about layout: it runs on every staged file |
| The unused-code tool | files, exports and dependencies nothing uses |
| The architecture linter, in a web app (Steiger) | an import from a higher layer, into a slice past its public API, or a wildcard export from one |
| The end-to-end runner's own switch, in CI | a focused test left in an end-to-end file. The linter does not see these |
| The size check, where one is set | an entry point over its budget |
