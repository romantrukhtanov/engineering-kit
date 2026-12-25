# Rules

Rules for the code in this repository, in order of strength:

1. What the compiler and the linter enforce. Nobody reads these in advance: the `check` script reports them. They are listed with their reasons in [enforced.md](enforced.md).
2. What needs judgement. These are the other files here, each opening with a short list of its rules.
3. What this project decided for itself, in `docs/architecture.md`.

A rule moves up this list whenever a tool learns to check it: then the check is switched on and the text shrinks to a line in `enforced.md`.

## Where a rule lives

- Rules that came from a kit profile sit in `docs/rules/` at the root and stay as shipped, so they can be updated. Which parts of the project each profile covers is the table in `docs/architecture.md`.
- A rule of your own goes in a file of your own: in `docs/rules/` of the lowest folder that holds all the code it describes, the root, an app or a package. It says which files it covers in its first line.
- `AGENTS.md` links each rule file with a one-line "read when" trigger. It never copies a rule.

## Format

One subject per file. Each `##` section is one rule:

```markdown
## NEVER <do the thing>

<One line: why.>

Bad: <short example>
Good: <short example>

Broken when: <one checkable sentence, exceptions written in words>
Check context: file | folder | pull request
```

A rule that is a sequence of steps or states may give `Good:` as a numbered list or a small table.

`MUST` and `NEVER` are rules. `PREFER` is a default: one exception needs its reason in the pull request, and an exception for the whole project goes in the departures table.

## Departures

A project may decide against a rule or a default of a profile. That decision is written once, in the departures table of `docs/architecture.md`, with the reason, before the code that depends on it. A rule a tool now checks is recorded there too, with the name of the check. The rule files from a profile are not edited for it.

A departure changes a rule about code. It never changes how an agent works: what needs the owner's approval, who reviews, how secrets are handled. Those rules are not in these files and cannot be recorded away.

## Writing a rule

- Each line passes the test "would an agent make a mistake without it?". Delete what a model already does on its own.
- Link the code instead of retelling it. Split a file past 300 lines.
- A rule changes in the same pull request as the behaviour it describes.
- When two rules disagree, the rule of the profile for that kind of part wins over `base`, a rule for a Telegram bot wins over a service rule for what the bot does with Telegram, and a departure recorded by the project wins over all of them. When two such profiles cover one part, as with a published package of components, `library` decides what is published and `frontend` what is rendered; anything else is settled as a departure before the code.
