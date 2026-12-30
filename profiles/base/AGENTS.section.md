## Project rules

**Before writing.** Read the project’s `docs/architecture.md`: the parts, the stack, the patterns and the departures, which win over any rule file. Find the module that owns the change, or decide where a new one belongs. Follow the reference the patterns table names for this kind of work, and its test; where it names none, follow the closest working example in the repository. Say why if you depart from it. Search the existing exports and dependencies before adding a helper.

**While writing.** Once the project has a `check` script, run it after each coherent batch of edits. Fix what your change broke before going on, and report a failure that was there before. Never switch a check off to get past it. Run the affected tests whenever behaviour changes.

**Before saying it is done.**

1. Each new abstraction has a caller today and a reason to exist.
2. Each function has one job, and each caller receives only what it uses.
3. The change keeps to the import boundaries, and to the reference where there is one.
4. Each fact has one owner, and input from outside is validated against the shared contract.
5. No redundant branch, wrapper, export or comment is left. Documented contracts and explanations that are needed stay.
6. For new behaviour or a fix, the same test was seen failing before the change and passing after.
7. Tests cover failure, retry, two actions overlapping, and fresh input after a failure, where those can happen.
8. You can name a plausible defect and the assertion that would catch it.
9. The configured checks and the affected tests pass on the final files. A check that is missing or failing is reported, not passed over.

**Rule files.** Read the short list at the top of each file whose trigger applies, and the full text of the rules your change touches.

- [docs/rules/code.md](docs/rules/code.md): any code: names, errors, logs.
- [docs/rules/typescript.md](docs/rules/typescript.md): data from outside the program; a type with several states; an exported function; a promise; a cast or a merged declaration.
- [docs/rules/modules.md](docs/rules/modules.md): a new module, export, folder, or an import across modules.
- [docs/rules/reuse.md](docs/rules/reuse.md): a new helper or hook; a new dependency.
- [docs/rules/repository.md](docs/rules/repository.md): a new package or app, a dependency, a script, a secret.
- [docs/rules/configuration.md](docs/rules/configuration.md): a setting, a secret, a log line, an error report.
- [docs/rules/testing.md](docs/rules/testing.md): a test; a defect to fix.
- [docs/rules/bootstrap.md](docs/rules/bootstrap.md): starting a repository, adding a part, or refreshing profiles. Compare effective tool settings for each affected package with enforced.md and report gaps.
- [docs/rules/enforced.md](docs/rules/enforced.md): a report from a tool that you do not understand.
