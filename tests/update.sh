#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/install-common.bash" || exit 1
. "$root/tests/update-common.bash" || exit 1

# Reads HOME, claude and copies.
update_install() {
  local start='<!-- engineering-kit:start -->' end='<!-- engineering-kit:end -->'
  local installed="$HOME/installed" old_hash new_hash
  update_clone && kit 0 install && old_hash=$(git -C "$installed" rev-parse --short HEAD) &&
    advance_origin && new_hash=$(git -C "$HOME/origin" rev-parse --short HEAD) &&
    [ "$old_hash" != "$new_hash" ] && kit 0 update && reported "Fetching $HOME/origin" &&
    reported 'No release' && reported "$old_hash -> $new_hash" && reported "claude: new installer updated $claude" &&
    git -C "$installed" rev-parse --short HEAD | grep -Fx "$new_hash" > /dev/null &&
    { printf '%s\n' "$start" && cat "$HOME/source/rules/core.md" && printf '%s\n' "$end"; } | cmp - "$claude" &&
    diff -r "$HOME/source/skills/kit-review" "$copies/kit-review"
}

# Reads HOME.
update_current() {
  local link="$HOME/.agents/skills/kit-review"
  update_clone && kit 0 install --target codex && rm "$link" &&
    ln -s "$HOME/missing/skills/kit-review" "$link" && touch "$HOME/installed/untracked" &&
    git -C "$HOME/installed" symbolic-ref -d refs/remotes/origin/HEAD &&
    kit 0 update && reported 'already current' && [ "$link" -ef "$HOME/installed/skills/kit-review" ]
}

# Reads HOME, codex and claude.
update_recorded() {
  local adapter="$HOME/.agents/skills/kit-host-paseo"
  update_clone && mkdir "$HOME/.bb" && kit 0 install --target codex &&
    kit 0 install --target paseo && rm "$adapter" && advance_origin &&
    kit 0 update --dry-run && reported "$adapter" && ! reported 'claude:' && ! reported 'bb:' &&
    [ ! -L "$adapter" ] && kit 0 update && [ -L "$adapter" ] && grep -Fxq 'Updated rule' "$codex" &&
    [ ! -e "$claude" ] && [ ! -e "$HOME/.bb/skills" ] && ! reported 'antigravity:' && ! reported 'opencode:' &&
    kit 0 update --target all && [ -e "$claude" ] && [ -L "$HOME/.bb/skills/kit-host-bb" ]
}

update_empty() {
  local advice='No target is installed. Run kit install --target codex to install one.'
  update_clone && advance_origin && kit 0 update --dry-run && reported "$advice" &&
    installed_at HEAD^ && kit 0 update && reported "$advice" && installed_at HEAD &&
    [ ! -e "$state/owned.tsv" ] && [ ! -e "$codex" ] && [ ! -e "$claude" ]
}

# Reads HOME and claude.
update_dirty() {
  local installed="$HOME/installed" dirty_checksum
  update_clone && advance_origin && printf dirty >> "$installed/rules/core.md" || return 1
  dirty_checksum=$(checksum "$installed") && kit 1 update && reported 'uncommitted' && ! reported 'Fetching' &&
    checksum "$installed" | grep -Fx "$dirty_checksum" > /dev/null && git -C "$installed" add rules/core.md &&
    dirty_checksum=$(checksum "$installed") && kit 1 update && reported 'uncommitted' && ! reported 'Fetching' &&
    checksum "$installed" | grep -Fx "$dirty_checksum" > /dev/null && [ ! -e "$claude" ]
}

# Reads HOME and claude.
update_local() {
  local installed="$HOME/installed" local_revision
  update_clone && local_revision=$(git -C "$installed" commit-tree 'HEAD^{tree}' -p HEAD -m local) &&
    git -C "$installed" update-ref HEAD "$local_revision" &&
    kit 1 update && reported 'cannot fast-forward' && advance_origin &&
    kit 1 update && reported 'cannot fast-forward' &&
    git -C "$installed" rev-parse HEAD | grep -Fx "$local_revision" > /dev/null && [ ! -e "$claude" ]
}

# Reads HOME.
update_branch() {
  local installed="$HOME/installed"
  update_clone && git -C "$installed" update-ref refs/remotes/origin/stable HEAD &&
    git -C "$installed" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/stable &&
    kit 1 update && reported 'default branch' && reported 'git switch stable' && ! reported 'Fetching'
}

# Reads HOME, sets cli.
update_copy() {
  cli="$HOME/plain/bin/kit"
  git init -q "$HOME" && copy_checkout "$HOME/plain" &&
    kit 1 update && reported 'not a Git working tree' && reported clone
}

# Reads HOME and codex.
update_remote() {
  local installed="$HOME/installed" diagnostic
  update_clone && git -C "$installed" remote set-url origin "$HOME/missing" || return 1
  diagnostic=$(git -C "$installed" fetch origin 2>&1) && return 1
  printf 'previous fetch\n' > "$installed/.git/FETCH_HEAD" || return 1
  kit 1 update && reported "Fetching $HOME/missing" && reported "${diagnostic##*$'\n'}" &&
    reported "${diagnostic%%$'\n'*}" && ! reported 'check the network' &&
    printf 'previous fetch\n' | cmp - "$installed/.git/FETCH_HEAD" &&
    [ ! -e "$codex" ] && git -C "$installed" remote remove origin &&
    kit 1 update && reported 'no origin' && ! reported 'Fetching'
}

# Reads HOME, codex, claude, gemini and state.
update_target() {
  update_clone && advance_origin && kit 0 update --target codex &&
    grep -Fxq 'Updated rule' "$codex" && [ ! -e "$claude" ] && [ ! -e "$gemini" ] &&
    touch "$state/lock" && kit 1 update --target codex && reported 'Cannot acquire lock'
}

# Reads log.
update_usage() {
  kit 0 help && reported update && kit 2 update --target && reported update &&
    kit 2 update --target wrong && kit 2 update extra && reported --head && reported --to &&
    kit 2 update --head --to v0.1.0 && kit 2 update --to v0.1.0 --head &&
    kit 2 update --to && kit 2 update --head --head && kit 2 version --target all
}

# Reads HOME, creates three releases, a newer untagged tip and a separate line of development.
release_history() {
  local origin="$HOME/origin" side_revision malformed
  update_clone && git -C "$origin" tag v0.2.0 &&
    origin_revision -p HEAD && git -C "$origin" tag v0.9.0 &&
    advance_origin && git -C "$origin" tag -a v0.10.0 -m release &&
    origin_revision -p HEAD || return 1
  for malformed in v1 v1.2 v1.2.3-rc1 1.2.3 v01.2.3 v1.02.3 v1.2.03; do
    git -C "$origin" tag "$malformed" || return 1
  done
  side_revision=$(git -C "$origin" commit-tree 'HEAD^{tree}' -p HEAD -m side) &&
    git -C "$origin" update-ref refs/heads/side "$side_revision" &&
    git -C "$origin" tag v9.0.0 "$side_revision"
}

# Reads claude, verifies both release selection and re-execution.
release_latest() {
  release_history && kit 0 install --target claude && kit 0 update && installed_at v0.10.0 &&
    reported 'Updated kit v0.2.0 -> v0.10.0' && reported "claude: new installer updated $claude" &&
    kit 0 update && reported 'already current' && reported v0.10.0
}

# Reads HOME, checks numeric ordering independently of commit order and integer width.
release_numbers() {
  local origin="$HOME/origin"
  update_clone && origin_revision -p HEAD && git -C "$origin" tag v10.0.10000000000000000000 &&
    origin_revision -p HEAD && git -C "$origin" tag v10.0.9999999999999999999 &&
    origin_revision -p HEAD && git -C "$origin" tag v9.99.99 &&
    kit 0 update && installed_at v10.0.10000000000000000000
}

# Reads HOME, claude and codex.
release_head() {
  release_history && kit 0 update --head --target codex && installed_at HEAD &&
    [ -e "$codex" ] && [ ! -e "$claude" ] && kit 0 update --target claude &&
    reported 'past v0.10.0' && installed_at HEAD && [ -e "$claude" ]
}

# Reads HOME, claude and codex.
release_to() {
  release_history && kit 0 update --target codex --to v0.9.0 && installed_at v0.9.0 &&
    [ -e "$codex" ] && [ ! -e "$claude" ] && kit 1 update --to v0.2.0 &&
    reported 'fresh clone' && installed_at v0.9.0 && [ ! -e "$claude" ] &&
    kit 1 update --to v9.0.0 && reported 'not on the default branch' && installed_at v0.9.0
}

# Reads HOME, verifies rejected inputs leave even remote-tracking refs untouched.
release_invalid() {
  local before after
  release_history && before=$(checksum) &&
    kit 2 update --to v01.2.3 && ! reported Fetching &&
    kit 2 update --to 'v1.2.3^{commit}' && ! reported Fetching &&
    kit 1 update --to v7.0.0 && reported 'unknown release' &&
    after=$(checksum) && [ "$before" = "$after" ]
}

# Reads HOME and log, checks exact output without an accessible remote.
release_version() {
  local short_hash first_line
  update_clone && short_hash=$(git -C "$HOME/installed" rev-parse --short HEAD) &&
    kit 0 version && printf 'engineering-kit unreleased (%s)\n' "$short_hash" | cmp - "$log" &&
    git -C "$HOME/origin" tag -a v0.1.0 -m release && kit 0 update --target codex &&
    kit 0 --version && printf 'engineering-kit v0.1.0\n' | cmp - "$log" &&
    origin_revision -p HEAD && origin_revision -p HEAD && kit 0 update --head &&
    short_hash=$(git -C "$HOME/installed" rev-parse --short HEAD) &&
    mv "$HOME/origin" "$HOME/offline" && kit 0 version &&
    printf 'engineering-kit v0.1.0+2 (%s)\n' "$short_hash" | cmp - "$log" &&
    kit 0 doctor --target codex && IFS= read -r first_line < "$log" &&
    [ "$first_line" = "engineering-kit v0.1.0+2 ($short_hash)" ] &&
    copy_checkout "$HOME/plain" && cli="$HOME/plain/bin/kit" && kit 0 version &&
    printf 'engineering-kit unknown\n' | cmp - "$log"
}

# Reads HOME, checks a fresh detached clone at an annotated release.
detached_release() {
  local line_count
  update_clone && git -C "$HOME/origin" tag -a v1.0.0 -m release &&
    origin_revision -p HEAD &&
    git -c advice.detachedHead=false clone -q -b v1.0.0 "$HOME/origin" "$HOME/detached" &&
    cli="$HOME/detached/bin/kit" && kit 1 update && reported 'git switch -C main' &&
    reported 'kit update --to is forward-only' && line_count=$(wc -l < "$log") && [ "$line_count" -eq 1 ] &&
    git -C "$HOME/detached" branch main HEAD && kit 1 update && reported 'git switch main' &&
    reported 'kit update --to is forward-only' && line_count=$(wc -l < "$log") && [ "$line_count" -eq 1 ]
}

# Reads HOME and checks both namespaces, including different commits with the same tag name.
version_union() {
  local installed="$HOME/installed"
  update_clone && git -C "$HOME/origin" tag v1.0.0 && kit 0 update &&
    origin_revision -p HEAD && git -C "$HOME/origin" tag -a v2.0.0 -m release &&
    git -C "$installed" pull -q --ff-only --tags && git -C "$installed" tag v03.0.0 &&
    git -C "$installed" tag nested/v9.0.0 && mv "$HOME/origin" "$HOME/offline" &&
    kit 0 version && grep -Fxq 'engineering-kit v2.0.0' "$log" &&
    git -C "$installed" update-ref refs/kit/tags/v2.0.0 HEAD^ &&
    kit 0 version && grep -Fxq 'engineering-kit v2.0.0' "$log" &&
    git -C "$installed" update-ref refs/kit/tags/v3.0.0 HEAD &&
    kit 0 version && grep -Fxq 'engineering-kit v3.0.0' "$log"
}

check version_union 'offline version considers private and ordinary release refs together'
check detached_release 'tag clone gets one-line branch and forward-only advice'
check release_latest 'highest numeric release skips malformed and side tags and runs its installer'
check release_numbers 'release order ignores commit order and shell integer limits'
check release_head '--head follows tip and default update past release still installs'
check release_to '--to moves forward and refuses older and off-branch releases'
check release_invalid 'unknown and malformed releases leave clone and home untouched'
check release_version 'offline version, alias, four states and doctor first line' quick

check update_install 'update fast-forwards and refreshes rules and copies with the new installer' quick
check update_current 'update already current repairs a broken link'
check update_recorded 'update refreshes only recorded tools and hosts unless all is explicit'
check update_empty 'update advances an empty install and explains how to install a target'
check update_dirty 'update refuses tracked edits before fetching'
check update_local 'update refuses local commits and diverged history'
check update_branch 'update respects the default branch recorded by origin/HEAD'
check update_copy 'update refuses a plain copy even inside another repository'
check update_remote 'update reports fetch failures and missing origin'
check update_target 'update limits install to codex and returns its lock failure'
check update_usage 'help lists update and wrong usage exits 2'

[ "$failures" -eq 0 ]
