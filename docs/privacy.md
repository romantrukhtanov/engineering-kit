# What leaves your machine

`install`, `uninstall`, `doctor`, `version` and `vendor` work on local files only.

[`kit update`](install.md#update) talks to the kit's own repository: it fetches from the clone's `origin` with your git settings and credentials, with `--dry-run` as well, and `--to` also lists the remote tags. It sends nothing about your files. After a real update it runs the installer that came with the new revision.

**The two commands below start a tool that talks to a model. Both print a short notice before the first call and proceed without asking for confirmation.** The notice omits details. Here is what each command shares.

- [`kit probe`](checking.md) starts each selected tool once with one short, fixed prompt. The tool adds whatever it normally sends, including your installed rules, and decides how many requests it makes.
- [`kit review-cli`](review.md) gives the tool you choose the whole snapshot of the revision, the diff, the review rules and your criteria file. The tool decides what to send to its provider.
