#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/install-common.bash" || exit 1
. "$root/tests/update-common.bash" || exit 1

# Reads HOME and log, checks both exit codes and all clone bytes including the index.
preview_then_update() {
  local expected=$1 preview_text=$2 before after
  shift 2
  local tool_path="$tool_path:$PATH"
  before=$(checksum) && kit "$expected" update --dry-run --target codex "$@" &&
    after=$(checksum) && [ "$before" = "$after" ] && reported "$preview_text" &&
    kit "$expected" update --target codex "$@"
}

# Reads HOME, moves an upstream alias without moving its local namesake.
moved_alias() {
  local installed="$HOME/installed" origin="$HOME/origin" original_revision latest_revision
  update_clone && original_revision=$(git -C "$installed" rev-parse HEAD) &&
    git -C "$installed" tag latest && git -C "$origin" tag latest &&
    origin_revision -p HEAD && git -C "$origin" tag -f latest > /dev/null &&
    preview_then_update 0 '1 commits' --head && installed_at HEAD &&
    git -C "$installed" rev-parse refs/tags/latest | grep -Fx "$original_revision" > /dev/null &&
    latest_revision=$(git -C "$installed" rev-parse refs/kit/tags/latest) &&
    git -C "$installed" rev-parse HEAD | grep -Fx "$latest_revision" > /dev/null
}

# Reads HOME, checks offline fallback before fetch and private tags after it.
moved_release() {
  local installed="$HOME/fresh" origin="$HOME/origin" original_revision release_revision
  update_clone && git -C "$origin" tag v1.0.0 &&
    git clone -q "$origin" "$installed" && cli="$installed/bin/kit" &&
    kit 0 version && reported 'engineering-kit v1.0.0' &&
    original_revision=$(git -C "$installed" rev-parse HEAD) &&
    kit 0 update && origin_revision -p HEAD &&
    git -C "$origin" tag -af v1.0.0 -m moved > /dev/null &&
    preview_then_update 0 ' -> available v1.0.0' --to v1.0.0 &&
    release_revision=$(git -C "$origin" rev-parse HEAD) &&
    git -C "$installed" rev-parse HEAD | grep -Fx "$release_revision" > /dev/null &&
    git -C "$installed" rev-parse refs/tags/v1.0.0 | grep -Fx "$original_revision" > /dev/null &&
    kit 0 version && printf 'engineering-kit v1.0.0\n' | cmp - "$log"
}

# Reads HOME, leaves the deleted tag in the clone's public namespace.
deleted_release() {
  local installed="$HOME/installed" origin="$HOME/origin" local_tags
  update_clone && git -C "$installed" tag v2.0.0 && git -C "$origin" tag v2.0.0 &&
    kit 0 update && git -C "$origin" tag -d v2.0.0 > /dev/null &&
    origin_revision -p HEAD && git -C "$origin" tag v1.0.0 &&
    preview_then_update 0 ' -> available v1.0.0' && installed_at HEAD &&
    local_tags=$(git -C "$installed" tag --list) && [ "$local_tags" = v2.0.0 ] &&
    kit 0 version && printf 'engineering-kit v1.0.0\n' | cmp - "$log"
}

# Reads HOME, blocks a new directory with an untracked file.
blocked_directory() {
  update_clone && mkdir "$HOME/source/added" && touch "$HOME/source/added/child" &&
    origin_revision -p HEAD && touch "$HOME/installed/added" &&
    preview_then_update 1 'added' && reported 'cannot fast-forward'
}

# Reads HOME, blocks a new file at the same path.
blocked_file() {
  update_clone && touch "$HOME/source/added" && origin_revision -p HEAD &&
    touch "$HOME/installed/added" && preview_then_update 1 'added' && reported 'cannot fast-forward'
}

# Reads HOME, changes only the timestamp of a file the update will replace.
clean_timestamp() {
  update_clone && advance_origin && touch -t 202001010101 "$HOME/installed/bin/kit" &&
    preview_then_update 0 '1 commits' && installed_at HEAD
}

# Reads HOME and git_path, records every argument passed to Git during preview.
preview_arguments() {
  local installed="$HOME/installed" tool_path="$HOME/tools:$tool_path:$PATH"
  update_clone && mkdir "$HOME/tools" || return 1
  export FIXTURE_GIT="$git_path"
  cat > "$HOME/tools/git" << 'GIT' || return 1
#!/usr/bin/env bash
set -uo pipefail
printf '%s\n' "$@" >> "$HOME/arguments" || exit 1
exec "$FIXTURE_GIT" "$@"
GIT
  chmod +x "$HOME/tools/git" &&
    git -C "$installed" config 'url.https://user:fixture-key@example.invalid/.insteadOf' 'unused:' &&
    git -C "$installed" config http.https://example.invalid/.extraHeader 'Authorization: Bearer fixture-header' &&
    git config --global core.sshCommand fixture-global &&
    kit 0 update --dry-run && grep -Fxq fetch "$HOME/arguments" || return 1
  local markers='fixture-key|fixture-header|fixture-global|fixture-local|core[.]sshcommand'
  grep -Ei "$markers|note: the preview" "$HOME/arguments" "$log" > /dev/null
  [ "$?" = 1 ] &&
    git config --file "$HOME/conditional" core.sshCommand fixture-local &&
    git config --global "includeIf.gitdir:$installed/.git.path" "$HOME/conditional" &&
    kit 0 update --dry-run && reported 'note: the preview' || return 1
  grep -Ei "$markers" "$HOME/arguments" "$log" > /dev/null
  [ "$?" = 1 ]
}

# Reads HOME and log, distinguishes clone-specific and unconditional includes.
preview_condition() {
  local installed="$HOME/installed" tool_path="$tool_path:$PATH"
  local note='note: the preview could not apply every git transport setting of this clone, a real update may reach a different address'
  update_clone && git config --file "$HOME/shared" http.extraHeader 'test: shared' &&
    git config --global include.path "$HOME/shared" &&
    git config --file "$HOME/conditional" color.ui false &&
    git config --global "includeIf.gitdir:$installed/.git.path" "$HOME/conditional" &&
    kit 0 update --dry-run && ! reported "$note" &&
    git config --file "$HOME/conditional" http.extraHeader 'test: shared' &&
    kit 0 update --dry-run && grep -Fxq "$note" "$log" &&
    git config --file "$HOME/conditional" --unset http.extraHeader &&
    git config --file "$HOME/conditional" credential.https://example.invalid.helper fixture-helper &&
    kit 0 update --dry-run && grep -Fxq "$note" "$log" && ! reported fixture-helper &&
    kit 0 update && ! reported "$note"
}

# Reads HOME and git_path, supplies a complete URL in a failed fetch diagnostic.
url_failure() {
  local tool_path="$HOME/tools:$tool_path:$PATH"
  update_clone && mkdir "$HOME/tools" || return 1
  export FIXTURE_GIT="$git_path"
  cat > "$HOME/tools/git" << 'GIT' || return 1
#!/usr/bin/env bash
set -uo pipefail
if [[ " $* " = *' fetch '* ]]; then
  origin_url=$("$FIXTURE_GIT" "$1" remote get-url origin) || exit 1
  if [[ "$origin_url" = http://alice:* ]]; then
    printf 'fatal: http://%s/\nordinary diagnostic: user@example.invalid\n' "${origin_url#*@}" >&2 || exit 1
  else
    printf '%s\n' "$origin_url" >&2 || exit 1
  fi
  exit 1
fi
exec "$FIXTURE_GIT" "$@"
GIT
  chmod +x "$HOME/tools/git" && git -C "$HOME/installed" remote set-url origin "$1" &&
    kit 1 update && printf 'Fetching %s\nupdate: fetch failed: %s\n' "$2" "${3:-$2}" | cmp - "$log" &&
    kit 1 update --dry-run && printf 'update: fetch failed: %s\nNothing would change.\n' "${3:-$2}" | cmp - "$log"
}

url_at() {
  local address='127.0.0.1:12345/kit.git'
  url_failure "http://alice:$1@$address" "http://$address" "fatal: http://$address/
ordinary diagnostic: user@example.invalid"
}

url_one_at() {
  url_at 'p@sQQ'
}

url_two_at() {
  url_at 'p@sQQ@tail'
}

url_ampersand() {
  url_failure 'https://u:password@h/a&b?private' 'https://h/a&b'
}

url_fragment() {
  url_failure 'https://u:pa#ss@h/x' 'https://h/x'
}

url_question() {
  url_failure 'https://u:pa?ss@h/x' 'https://h/x'
}

# Reads HOME, uses a gitfile with a quoted config path and an external hook.
preview_isolation() {
  local installed="$HOME/separate" tool_path="$tool_path:$PATH" installed_release
  local metadata="$HOME/"'git "folder" \config'
  update_clone && git clone -q --separate-git-dir="$metadata" "$HOME/origin" "$installed" &&
    cli="$installed/bin/kit" && advance_origin && git -C "$HOME/origin" tag v1.2.3 &&
    git -C "$installed" config core.worktree "$installed" &&
    git -C "$installed" config extensions.worktreeConfig true &&
    git -C "$installed" config remote.origin.fetch '+refs/heads/main:refs/heads/installed' &&
    git -C "$installed" config remote.origin.tagOpt --tags &&
    git -C "$installed" config fetch.prune false &&
    git -C "$installed" config fetch.pruneTags true &&
    git -C "$installed" config core.hooksPath "$HOME/hooks" &&
    mkdir "$HOME/hooks" &&
    printf '%s\n' '#!/bin/sh' "touch \"\$HOME/hook-ran\"" > "$HOME/hooks/reference-transaction" &&
    chmod +x "$HOME/hooks/reference-transaction" &&
    kit 0 update --dry-run && reported ' -> available v1.2.3' && [ ! -e "$HOME/hook-ran" ] &&
    kit 0 update && [ -e "$HOME/hook-ran" ] && installed_release=$(git -C "$installed" rev-parse HEAD) &&
    git -C "$HOME/origin" rev-parse v1.2.3 | grep -Fx "$installed_release" > /dev/null
}

# Reads HOME and git_path, verifies the transport configuration at fetch time.
preview_transport() {
  local installed="$HOME/installed" tool_path="$HOME/tools:$tool_path:$PATH"
  update_clone && mkdir "$HOME/tools" || return 1
  export FIXTURE_GIT="$git_path"
  cat > "$HOME/tools/git" << 'GIT' || return 1
#!/usr/bin/env bash
set -uo pipefail
case "$*" in
  *fixture-password*) exit 1 ;;
  *' fetch '*)
    [[ " $* " = *' origin '* ]] || exit 1
    if [[ "$1" = --git-dir=*/kit-preview.*/git ]]; then
      "$FIXTURE_GIT" "$1" rev-parse --is-bare-repository | grep -Fx true > /dev/null || exit 1
      "$FIXTURE_GIT" "$1" config --local --get include.path | grep -Fx "$HOME/installed/.git/config" > /dev/null || exit 1
    fi
    "$FIXTURE_GIT" "$1" config --local --includes --get-regexp '^(http\.|credential\.|core\.sshcommand$|url\.)' |
      cmp - "$HOME/settings" || exit 1
    origin_url=$("$FIXTURE_GIT" "$1" config --local --includes --get remote.origin.url) || exit 1
    if [[ "$origin_url" = https://* ]]; then
      printf 'failed for %s\n' "$origin_url" >&2 || exit 1
    fi
    ;;
esac
exec "$FIXTURE_GIT" "$@"
GIT
  chmod +x "$HOME/tools/git" &&
    git -C "$installed" remote set-url origin 'fixture:repo' &&
    git -C "$installed" config "url.$HOME/origin.insteadOf" 'fixture:repo' &&
    git -C "$installed" config http.extraHeader 'test: one' &&
    git -C "$installed" config --add http.extraHeader 'test: two' &&
    git -C "$installed" config credential.helper 'test helper' &&
    git -C "$installed" config core.sshCommand 'ssh -v' &&
    git -C "$installed" config --local --get-regexp '^(http\.|credential\.|core\.sshcommand$|url\.)' > "$HOME/settings" &&
    preview_then_update 0 'Fetched' &&
    git -C "$installed" remote set-url origin 'https://user:fixture-password@example.invalid/repo' &&
    kit 1 update --dry-run && reported 'failed for https://example.invalid/repo' && ! reported fixture-password &&
    kit 1 update && reported 'Fetching https://example.invalid/repo' &&
    reported 'failed for https://example.invalid/repo' && ! reported fixture-password
}

check moved_alias 'preview and --head follow moved latest without changing local tags'
check moved_release 'preview and --to follow a moved release and version works offline'
check deleted_release 'preview and update prune a deleted release and ignore local tags'
check preview_transport 'preview fetch uses origin and clone transport settings without URL arguments'
check preview_arguments 'preview keeps transport keys and values out of Git arguments and output'
check preview_isolation 'preview isolates hooks and ref selection with a separate Git directory'
check preview_condition 'preview warns only when transport key sets differ'
check url_one_at 'Git diagnostics redact a password with one raw @'
check url_two_at 'Git diagnostics redact a password with two raw @ characters'
check url_ampersand 'URL redaction preserves a literal ampersand'
check url_fragment 'URL redaction removes credentials containing a hash'
check url_question 'URL redaction removes credentials containing a question mark'
check blocked_directory 'preview and update refuse an untracked file blocking a directory'
check blocked_file 'preview and update refuse an untracked file blocking a file'
check clean_timestamp 'preview and update accept a clean file with a stale index timestamp'
[ "$failures" = 0 ]
