#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/install-common.bash" || exit 1

install_fixture kit-review kit-stack || exit 1
git_path=$(type -P git) && ln -s "$git_path" "$sandbox/tools/git" || exit 1

ignore_block=$'# engineering-kit:start\n.kit/\n# engineering-kit:end\n'

# Reads HOME, state, ignore_block and log, sets XDG_CONFIG_HOME.
ignore_fresh() {
  XDG_CONFIG_HOME="$HOME/config files"
  local ignore="$XDG_CONFIG_HOME/git/ignore" installed notices
  kit 0 install && printf '%s' "$ignore_block" | cmp - "$ignore" &&
    grep -Fxq $'git\tblock\t'"$ignore" "$state/owned.tsv" &&
    notices=$(grep -c '^git:' "$log") && [ "$notices" = 1 ] &&
    installed=$(checksum) && kit 0 install && checksum | grep -Fx "$installed" > /dev/null &&
    [ ! -e "$GIT_CONFIG_GLOBAL" ] && kit 0 uninstall && [ ! -e "$ignore" ]
}

# Reads HOME and ignore_block.
ignore_default() {
  unset XDG_CONFIG_HOME
  mkdir "$HOME/.bb" && kit 0 install --target bb &&
    printf '%s' "$ignore_block" | cmp - "$HOME/.config/git/ignore"
}

# Reads XDG_CONFIG_HOME, state and ignore_block.
ignore_bytes() {
  local ignore="$XDG_CONFIG_HOME/git/ignore" original expected
  mkdir -p "$XDG_CONFIG_HOME/git" || return 1
  for original in $'# user\n*.local\n' $'*.local\nlast' $'# user\r\n*.local\r\n'; do
    expected=$ignore_block
    if [[ "$original" = *$'\r\n'* ]]; then
      expected=$'# engineering-kit:start\r\n.kit/\r\n# engineering-kit:end\r\n'
    fi
    printf '%s' "$original" > "$ignore" && kit 0 install --target codex &&
      printf '%s' "$expected$original" | cmp - "$ignore" &&
      printf '%s' "$original" | cmp - "$state/backups/git$ignore/original" &&
      kit 0 install --target claude && kit 0 uninstall --target codex &&
      printf '%s' "$expected$original" | cmp - "$ignore" &&
      kit 0 uninstall --target claude && printf '%s' "$original" | cmp - "$ignore" &&
      [ ! -s "$state/owned.tsv" ] && rm -r "$state" || return 1
  done
}

# Reads HOME, XDG_CONFIG_HOME and ignore_block.
ignore_configured() {
  local setting ignore="$HOME/custom folder/excludes"
  for setting in "$ignore" \~/'custom folder/excludes'; do
    git config --global core.excludesFile "$setting" && kit 0 install --target codex &&
      git config --global --get core.excludesFile | grep -Fx "$setting" > /dev/null &&
      printf '%s' "$ignore_block" | cmp - "$ignore" && [ ! -e "$XDG_CONFIG_HOME/git/ignore" ] &&
      kit 0 uninstall && [ ! -e "$ignore" ] || return 1
  done
}

# Reads XDG_CONFIG_HOME and state.
ignore_manual() {
  local ignore="$XDG_CONFIG_HOME/git/ignore" original=$'# user\r\n.kit/'
  mkdir -p "$XDG_CONFIG_HOME/git" && printf '%s' "$original" > "$ignore" &&
    kit 0 install --target claude && reported 'by hand' && reported "$ignore" &&
    ! grep -q '^git' "$state/owned.tsv" && [ ! -e "$state/backups/git" ] &&
    printf '%s' "$original" | cmp - "$ignore" &&
    kit 0 uninstall && printf '%s' "$original" | cmp - "$ignore"
}

# Reads XDG_CONFIG_HOME and sandbox.
ignore_refusals() {
  local ignore="$XDG_CONFIG_HOME/git/ignore" outside="$sandbox/external-ignore" before
  mkdir -p "$XDG_CONFIG_HOME/git" && printf '# engineering-kit:start\n.kit/\n' > "$ignore" &&
    before=$(checksum "$XDG_CONFIG_HOME") && kit 1 install --target claude && reported 'damaged markers' &&
    [ -s "$claude" ] && [ -L "$CLAUDE_CONFIG_DIR/skills/kit-review" ] &&
    checksum "$XDG_CONFIG_HOME" | grep -Fx "$before" > /dev/null && printf mine > "$ignore" && chmod 444 "$ignore" &&
    before=$(checksum) && kit 1 install --target claude && reported 'read-only' &&
    checksum | grep -Fx "$before" > /dev/null && chmod 644 "$ignore" && mv "$ignore" "$outside" &&
    ln -s "$outside" "$ignore" && kit 0 install --target claude &&
    reported "$ignore resolves to $outside" && [ -L "$ignore" ] && grep -Fxq .kit/ "$outside" &&
    kit 0 doctor --target claude && kit 0 uninstall && printf mine | cmp - "$outside"
}

# Reads state, XDG_CONFIG_HOME and ignore_block.
ignore_adopt() {
  local ignore="$XDG_CONFIG_HOME/git/ignore"
  mkdir -p "$XDG_CONFIG_HOME/git" && printf mine > "$ignore" && kit 0 install --target claude &&
    rm -r "$state" && kit 0 install --target claude &&
    grep -Fxq $'git\tblock\t'"$ignore" "$state/owned.tsv" &&
    printf '%smine' "$ignore_block" | cmp - "$ignore" && kit 0 uninstall &&
    printf mine | cmp - "$ignore"
}

# Reads sandbox and HOME, sets tool_path.
without_git() {
  local utility
  tool_path="$HOME/no-git"
  mkdir "$tool_path" || return 1
  for utility in "$sandbox"/tools/*; do
    [ "${utility##*/}" != git ] || continue
    ln -s "$utility" "$tool_path/" || return 1
  done
}

# Reads XDG_CONFIG_HOME and log.
ignore_doctor() {
  local ignore="$XDG_CONFIG_HOME/git/ignore"
  kit 0 install --target claude && kit 0 doctor --target claude &&
    grep -Fxq "git: .kit/ ignored in $ignore" "$log" &&
    rm "$ignore" && kit 1 doctor --target claude && reported "$ignore" &&
    reported 'missing .kit/' && reported 'Run kit install' && ! reported '--target git' &&
    printf '.kit/\n' > "$ignore" && kit 0 doctor --target claude && reported 'by hand' &&
    without_git && kit 0 doctor --target claude && reported 'git not found'
}

# Reads XDG_CONFIG_HOME, state, tool_path and ignore_block.
ignore_update() {
  local ignore="$XDG_CONFIG_HOME/git/ignore" with_git="$tool_path"
  update_clone && without_git && kit 0 install --target codex && [ ! -e "$ignore" ] &&
    ! grep -q '^git' "$state/owned.tsv" || return 1
  tool_path=$with_git
  kit 0 update --target codex && printf '%s' "$ignore_block" | cmp - "$ignore" &&
    grep -Fxq $'git\tblock\t'"$ignore" "$state/owned.tsv"
}

# Reads HOME.
ignore_repository() (
  local plan=.kit/tasks/x/plan.md changes
  git init -q "$HOME/repo" && cd "$HOME/repo" && printf 'mine\n' > .gitignore &&
    git config --global core.excludesFile "$PWD/.gitignore" && kit 0 install --target claude &&
    reported "work tree $PWD" && grep -Fxq .kit/ .gitignore && kit 0 uninstall &&
    git config --global core.excludesFile "$PWD/.kit/ignore" && kit 0 install --target claude &&
    reported "work tree $PWD" && grep -Fxq .kit/ .kit/ignore && kit 0 uninstall && rmdir .kit &&
    printf 'mine\n' | cmp - .gitignore && git config --global --unset core.excludesFile &&
    git add .gitignore && kit 0 install --target claude && [ ! -e .kit ] &&
    printf 'mine\n' | cmp - .gitignore && mkdir -p .kit/tasks/x && touch "$plan" &&
    changes=$(git status --porcelain -- "$plan") && [ -z "$changes" ] &&
    printf '!.kit/\n' >> .gitignore && git status --porcelain -- "$plan" | grep -Fx "?? $plan" > /dev/null
)

# Reads HOME, state and XDG_CONFIG_HOME.
ignore_targets() {
  local ignore="$XDG_CONFIG_HOME/git/ignore"
  kit 1 install --target paseo && [ ! -e "$ignore" ] &&
    kit 0 install --target codex && kit 0 install --target paseo &&
    kit 0 uninstall --target codex && [ -f "$ignore" ] && kit 0 uninstall &&
    [ ! -e "$ignore" ] && [ ! -s "$state/owned.tsv" ]
}

ignore_include() {
  local ignore="$HOME/included-ignore"
  git config --file "$HOME/include" core.excludesFile "$ignore" &&
    git config --global include.path "$HOME/include" &&
    kit 0 install --target codex && printf '%s' "$ignore_block" | cmp - "$ignore" && kit 0 doctor --target codex
}

ignore_effective() {
  local ignore="$XDG_CONFIG_HOME/git/ignore"
  kit 0 install --target codex && printf '!.kit/\n' >> "$ignore" &&
    kit 1 doctor --target codex && reported 'check-ignore' && reported '!.kit/' &&
    printf '.kit/\n!.kit/\n' > "$ignore" && kit 1 doctor --target codex && reported 'check-ignore'
}

ignore_boundaries() {
  git init -q "$HOME/other" && git config --global core.excludesFile "$HOME/other/missing/global" &&
    kit 0 install --target codex && reported "work tree $HOME/other" && grep -Fxq .kit/ "$HOME/other/missing/global" &&
    mkdir "$HOME/config" && touch "$HOME/elsewhere" && ln -s "$HOME/elsewhere" "$HOME/config/ignore" &&
    git config --global core.excludesFile "$HOME/config/ignore" &&
    kit 0 install --target codex && reported "resolves to $HOME/elsewhere" && grep -Fxq .kit/ "$HOME/elsewhere"
}

# Compare preview, real writes and Git's own diagnosis.
ignore_scenario() {
  local ignore="$XDG_CONFIG_HOME/git/ignore" physical=$1 expected=$2 notice=$3 before
  before=$(checksum) && kit "$expected" install --target codex --dry-run &&
    reported "$notice" && reported 'would create link' && reported "$physical" &&
    checksum | grep -Fx "$before" > /dev/null || return 1
  kit "$expected" install --target codex && reported "$notice" &&
    [ -s "$codex" ] && [ "$HOME/.agents/skills/kit-review" -ef "$root/skills/kit-review" ] &&
    [ -s "$state/owned.tsv" ] && [ ! -e "$state/lock" ] || return 1
  if [ "$expected" = 0 ]; then
    printf '%s' "$ignore_block" | cmp - "$physical" && kit 0 doctor --target codex &&
      reported "git: .kit/ ignored in $ignore"
  else
    [ -d "$ignore" ] && kit 1 doctor --target codex && reported "$notice"
  fi
}

ignore_linked_home() {
  local physical_home tool_path="$sandbox/stub-codex:$tool_path"
  mkdir "$sandbox/stub-codex" &&
    rmdir "$opencode" "$XDG_CONFIG_HOME" "$CLAUDE_CONFIG_DIR" "$CODEX_HOME" "$HOME/.gemini" &&
    printf '%s\n' '#!/bin/sh' 'echo "codex --sandbox --skip-git-repo-check -C -m"' > "$sandbox/stub-codex/codex" &&
    chmod +x "$sandbox/stub-codex/codex" || return 1
  physical_home=$(cd -P "$HOME" && pwd -P) && [ "$HOME" != "$physical_home" ] &&
    XDG_STATE_HOME="$HOME/.state" && state="$XDG_STATE_HOME/engineering-kit" &&
    GIT_CONFIG_GLOBAL="$HOME/gitconfig" &&
    ignore_scenario "$physical_home/.config/git/ignore" 0 "$HOME/.config/git/ignore resolves to $physical_home/.config/git/ignore" &&
    kit 0 uninstall --dry-run --target codex && reported "would remove $state/backups" && [ -f "$codex" ] &&
    kit 0 uninstall --target codex && [ ! -e "$state/backups" ] && [ ! -s "$state/owned.tsv" ] &&
    [ ! -e "$codex" ] && [ ! -e "$XDG_CONFIG_HOME/git/ignore" ]
}

ignore_linked_config() {
  mv "$XDG_CONFIG_HOME" "$HOME/dotfiles" && ln -s dotfiles "$XDG_CONFIG_HOME" &&
    ignore_scenario "$HOME/dotfiles/git/ignore" 0 "$XDG_CONFIG_HOME/git/ignore resolves to $HOME/dotfiles/git/ignore"
}

ignore_tracked_home() {
  local ignore="$XDG_CONFIG_HOME/git/ignore" changes
  git init -q "$HOME" && mkdir "$XDG_CONFIG_HOME/git" && touch "$ignore" &&
    git -C "$HOME" add .config/git/ignore &&
    printf '.*\n' > "$HOME/.git/info/exclude" &&
    ignore_scenario "$ignore" 0 "work tree $HOME" &&
    changes=$(git -C "$HOME" status --porcelain) && [ "$changes" = 'AM .config/git/ignore' ]
}

ignore_directory() {
  local ignore="$XDG_CONFIG_HOME/git/ignore" before
  mkdir -p "$ignore" && ignore_scenario "$ignore" 1 'not a regular file' &&
    reported 'core.excludesFile' && kit 0 uninstall --target codex --dry-run && [ -s "$codex" ] &&
    kit 0 uninstall --target codex && reported 'not a regular file' && [ ! -e "$codex" ] &&
    rmdir "$ignore" && kit 0 install --target codex &&
    mv "$ignore" "$HOME/original" && mkdir "$ignore" && before=$(checksum) &&
    kit 1 uninstall --target codex --dry-run && reported 'not a regular file' &&
    checksum | grep -Fx "$before" > /dev/null && kit 1 uninstall --target codex &&
    reported 'not a regular file' && [ ! -e "$codex" ] && [ ! -L "$HOME/.agents/skills/kit-review" ] &&
    rmdir "$ignore" && mv "$HOME/original" "$ignore" && kit 0 uninstall --target codex && [ ! -e "$ignore" ]
}

ignore_safety() {
  local ignore="$XDG_CONFIG_HOME/git/ignore"
  mkdir -p "$XDG_CONFIG_HOME/git" && mkfifo "$ignore" &&
    kit 1 install --target codex && reported 'not a regular file' && rm "$ignore" &&
    ln -s ignore "$ignore" && kit 1 install --target codex && reported 'link loop' && rm "$ignore" &&
    ln -s ../../missing/file "$ignore" && kit 0 install --target codex &&
    [ -L "$ignore" ] && grep -Fxq .kit/ "$HOME/missing/file" && kit 0 doctor --target codex
}

ignore_unrecorded() {
  local setting
  mkfifo "$HOME/pipe" || return 1
  for setting in relative "$HOME/pipe"; do
    git config --global core.excludesFile "$setting" && kit 1 install --target codex &&
      kit 0 uninstall && reported core.excludesFile && [ ! -e "$codex" ] && [ ! -s "$state/owned.tsv" ] || return 1
  done
}

check ignore_unrecorded 'unusable unrecorded ignore only warns'
check ignore_include 'global includes choose the ignore file'
check ignore_linked_home 'install through an unresolved home path'
check ignore_linked_config 'install through a linked config directory'
check ignore_tracked_home 'tracked global ignore in the home work tree'
check ignore_directory 'a directory blocks only the ignore change'
check ignore_safety 'special files, loops and missing targets'
check ignore_effective 'doctor checks effective git ignore'
check ignore_boundaries 'refuse other work trees and escaping ignore links'
check ignore_fresh 'fresh XDG ignore, one block per install and idempotent reinstall'
check ignore_default 'host-only install defaults to .config/git/ignore'
check ignore_bytes 'user lines, missing final newline and CRLF survive until last uninstall'
check ignore_configured 'absolute and tilde core.excludesFile paths are respected'
check ignore_manual 'hand-written .kit/ stays unowned'
check ignore_refusals 'damaged, read-only and escaping ignore files stop install without changes'
check ignore_adopt 'install adopts a matching ignore block after state loss'
check ignore_doctor 'doctor reports managed, missing, manual and git unavailable'
check ignore_update 'update adds the ignore block to an older install'
check ignore_repository 'git hides task files until the project opts in with !.kit/'
check ignore_targets 'a recorded host keeps the block until full uninstall'
[ "$failures" -eq 0 ]
