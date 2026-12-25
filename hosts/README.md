# Host adapters

The kit itself is the rules, the skills and the `kit` command, and it knows four tools: Claude Code, Codex CLI, Antigravity CLI and OpenCode. A host is an application that starts those tools for you and adds its own way to run several agents: its own commands to start a helper, to wait for it and to close it.

A host needs no copy of the kit. A tool started by a host reads its own configuration, so the rules and skills installed for the tool are already there. Putting them into the host's folders as well would load them twice.

What a host does need is one short skill that tells an agent which commands to use there. That is an adapter: one folder here per host.

| Folder | Host |
|---|---|
| [`bb/`](bb/README.md) | bb |
| [`paseo/`](paseo/README.md) | Paseo |

```sh
bin/kit install --target <host>
bin/kit doctor --target <host>
bin/kit uninstall --target <host>
```

Without `--target`, `install`, `uninstall` and `doctor` also handle every host that is present on the machine. `probe` and `review-cli` take tools only: a host is not a model.

## Adding a host

Add a folder `hosts/<name>/` with:

- `kit-host-<name>/SKILL.md`: how to start a helper, follow it, read its answer and close it in that host, and nothing about the kit's rules, which do not change;
- `host.conf`: the name of the host's program and where its skill goes;
- `README.md`: what installing the adapter changes.

The `kit` command reads this folder; it holds no host names of its own.
