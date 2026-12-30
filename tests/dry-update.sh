#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/dry-common.bash" || exit 1

# Reads clone and sandbox.
dry_update() {
  local link="$HOME/.agents/skills/kit-review" revisions=0
  compare_run 0 update --target all && compare_run 0 update && rm "$link" || return 1
  local tree revision
  tree=$(git -C "$sandbox/origin" rev-parse 'HEAD^{tree}') || return 1
  while [ "$revisions" -lt 20 ]; do
    revision=$(git -C "$sandbox/origin" commit-tree "$tree" -m 'preview fixture' -p HEAD) &&
      git -C "$sandbox/origin" update-ref HEAD "$revision" || return 1
    revisions=$((revisions + 1))
  done
  mv "$sandbox/source/skills/kit-stack" "$sandbox/source/skills/kit-added" &&
    printf '\nUpdated rule\n' >> "$sandbox/source/rules/core.md" &&
    printf '\nUpdated skill\n' >> "$sandbox/source/skills/kit-review/SKILL.md" &&
    fixture_revision 'preview fixture' -p HEAD && compare_run 0 update &&
    [ "$(grep -c 'preview fixture$' "$sandbox/preview")" = 20 ] &&
    grep -q '^1 commit not shown$' "$sandbox/preview" && grep -q '^21 commits$' "$sandbox/preview" &&
    grep -q '^+Updated rule' "$sandbox/preview" && grep -Fq " -> $clone/skills/kit-review" "$sandbox/preview" &&
    rm "$link" && touch "$link" && compare_run 1 update
}

# Reads sandbox and clone, compares the fetched release with the actual checkout.
dry_release() {
  local origin="$sandbox/origin" installed_revision release_revision
  git -C "$origin" tag v0.9.0 && printf 'released\n' >> "$sandbox/source/rules/core.md" &&
    fixture_revision 'preview fixture' -p HEAD && git -C "$origin" tag -a v0.10.0 -m release &&
    release_revision=$(git -C "$origin" rev-parse HEAD) &&
    printf 'unreleased\n' >> "$sandbox/source/rules/core.md" && fixture_revision 'preview fixture' -p HEAD &&
    compare_run 0 update --target codex --to v0.9.0 &&
    compare_run 0 update --target codex &&
    grep -Fq 'Current v0.9.0 -> available v0.10.0' "$sandbox/preview" &&
    grep -q '^1 commits$' "$sandbox/preview" && grep -q '^+released$' "$sandbox/preview" &&
    reported 'Updated kit v0.9.0 -> v0.10.0' &&
    installed_revision=$(git -C "$clone" rev-parse HEAD) && [ "$installed_revision" = "$release_revision" ] &&
    compare_run 0 update --head --target codex && grep -q '^+unreleased$' "$sandbox/preview"
}

check_update() {
  local template=$sandbox sandbox="$sandbox/$1"
  mkdir "$sandbox" && cp -R "$template/origin" "$template/source" "$template/tools" "$sandbox/" || exit 1
  check "$@"
}

check_update dry_update 'dry-run update preserves clone and refs and previews the fetched revision'
check_update dry_release 'dry-run preserves home, clone and refs and matches release, --to and --head'
[ "$failures" = 0 ]
