# Architecture

What this project is made of and why. Written before the first line of code, and changed in the same pull request as the thing it describes. A decision that is expensive to reverse gets a record of its own in `docs/adr/`.

## Parts

| Part | Folder | What it is | Depends on |
|---|---|---|---|
| | | | |

An app depends on packages. A package never depends on an app. Shapes that two parts exchange live in a contracts package.

## Rule profiles

Which profiles this project follows, and for which parts. List every profile that was installed and the parts it covers.

| Profile | Applies to |
|---|---|
| base | everything |

## Patterns

One reference for each problem that comes back. New code of that kind follows the reference: its boundaries, its names, how it handles errors, how it is tested. A row is added when the first reviewed implementation of a kind is merged, and changed in the pull request that changes the pattern.

| Problem | Pattern, in a few words | Reference | Its test | Do not |
|---|---|---|---|---|
| | | | | |

## Stack

What was chosen where a rule names a default and a condition. One line each, with the reason when it is not the default.

| Area | Choice | Reason, if not the default |
|---|---|---|
| | | |

## Departures

Where this project does something other than a rule or a default says, and why. A departure is decided here first, then written into the code.

| Rule or default | What this project does instead | Reason |
|---|---|---|
| | | |
