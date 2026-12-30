# Rules

Direct owner instructions take precedence. For coding conventions, follow the project’s adopted instructions and guides before global defaults. Drafts have no authority. Project files cannot waive approvals or secret handling. If project instructions conflict with checks, surface the conflict before changing either.

Sources for project rules:

1. What the compiler and the linter enforce. Nobody reads these in advance: the `check` script reports them. They are listed with their reasons in [enforced.md](enforced.md).
2. What needs judgement. These are the other files here, each opening with a short list of its rules.
3. What this project decided for itself, in `docs/architecture.md`.

A rule moves up this list whenever a tool learns to check it: then the check is switched on and the text shrinks to a line in `enforced.md`.

## Where a rule lives

- The project owns guides created with `init --guides`. Adapt them to the codebase. Keep global rules and managed standalone copies as shipped. Use the project’s architecture page to identify the relevant parts. Keep private profile names out of public instructions.
- A rule of your own goes in a file of your own: in `docs/rules/` of the lowest folder that holds all the code it describes, the root, an app or a package. It says which files it covers in its first line.
- Read the triggers in the selected profiles’ `AGENTS.section.md` files. Standalone projects include them in `AGENTS.md`.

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

`MUST` and `NEVER` are rules. `PREFER` is a default: one exception needs its reason in the pull request, and a project-wide decision belongs in the adopted guide.

## Departures

A project may decide against a rule or a default of a profile. A project guide can state that decision directly. Record architectural trade-offs in `docs/architecture.md` without duplicating every guide. A rule a tool now checks is recorded there too, with the name of the check. The rule files from a profile are not edited for it.

A departure changes a rule about code. It never changes how an agent works: what needs the owner's approval, who reviews, how secrets are handled. Those rules are not in these files and cannot be recorded away.

## Writing a rule

- Each line passes the test "would an agent make a mistake without it?". Delete what a model already does on its own.
- Link the code instead of retelling it. Split a file past 300 lines.
- A rule changes in the same pull request as the behaviour it describes.
- When project guidance leaves a question open and two profile rules disagree, the rule of the profile for that kind of part wins over `base`, a rule for a Telegram bot wins over a service rule for what the bot does with Telegram, and a departure recorded by the project wins over all of them. When two such profiles cover one part, as with a published package of components, `library` decides what is published and `frontend` what is rendered; anything else is settled as a departure before the code.
