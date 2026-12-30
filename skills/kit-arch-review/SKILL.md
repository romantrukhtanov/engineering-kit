---
name: kit-arch-review
description: "Architecture review with deterministic projections (dependency graph, public exports, runtime dependencies, size metrics) compared between base and head. Use when a change touches module boundaries, public API, packaging or dependencies, or when asked about GitHub Next Projections."
---

# Architecture review and projections

To the owner, in a question or a report, say what you will do and why in plain words; never write the name of this skill or of any other.

A projection is a deterministic, machine-generated view of the code (not an LLM summary). Compare projections at base and head; review the differences against approved decisions.

## Projections to generate (repository scripts, same command at base and head)

- module or package dependency graph and import boundaries (including transitive and local imports)
- public exports and types snapshot
- runtime dependencies from manifests
- optional metrics: bundle size (minified + gzip), build output list, browser API usage

Prefer existing tools of the stack (`tsc --listFiles`, `madge`, `dependency-cruiser`, `api-extractor`, `npm pack --dry-run`); add a tool only with owner approval when it is a new dependency.

## How

1. Pin base and head SHAs. For uncommitted work the head is the base snapshot with the temporary review patch (`kit-review`) applied in the temporary folder. A snapshot must hold exactly the files of its revision: `git archive` leaves out files marked `export-ignore`, so check the repository's attributes first. Export read-only snapshots with `git archive <sha> | tar -x -C <tmp>` (no extra worktrees) and generate projections into a temporary folder, not into the repository, unless the repository already tracks snapshots.
2. Diff them. Every unexpected edge, export or dependency is a finding.
3. Check against ADRs, the invariants in the project's agent rule files (`AGENTS.md` and similar) and the approved architecture.
4. Gate only on well-defined policy violations (for example "core imports a DOM API"); everything else is a question for the owner.

A projection is evidence of structure, never proof of correctness.

## GitHub Next Projections

Experimental. Before adopting it: read the current SETUP in its repository, try it on one real PR, and keep the deterministic scripts as the source of truth. Do not install it as a prerequisite.
