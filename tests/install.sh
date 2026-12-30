#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/install-common.bash" || exit 1

start='<!-- engineering-kit:start -->'
end='<!-- engineering-kit:end -->'

fresh() {
  local target skill reports git_path
  git_path=$(type -P git) && ln -s "$git_path" "$HOME/git" || return 1
  tool_path="$HOME:$tool_path"
  export OPENCODE_DISABLE_CLAUDE_CODE_PROMPT=1
  for target in claude codex antigravity opencode; do
    kit 0 install --target "$target" || return 1
    if [ "$target" = opencode ] && [ -z "$jq_path" ]; then
      kit 1 doctor --target opencode && reported manual || return 1
    else
      kit 0 doctor --target "$target" || return 1
    fi
  done
  for skill in "$root"/skills/*; do
    [ "$CLAUDE_CONFIG_DIR/skills/${skill##*/}" -ef "$skill" ] &&
      [ "$HOME/.agents/skills/${skill##*/}" -ef "$skill" ] &&
      [ "$opencode/skills/${skill##*/}" -ef "$skill" ] &&
      [ ! -L "$copies/${skill##*/}" ] &&
      diff -r "$skill" "$copies/${skill##*/}" || return 1
  done
  [ ! -e "$opencode/AGENTS.md" ] || return 1
  rm "$CLAUDE_CONFIG_DIR/skills/kit-review" || return 1
  kit 1 doctor --target claude && reported kit-review && reported 'kit install --target claude' || return 1
  reports=$(grep -Fc "$CLAUDE_CONFIG_DIR/skills/kit-review" "$log") || return 1
  [ "$reports" = 1 ]
}

idempotent() {
  local before after
  kit 0 install || return 1
  before=$(checksum) || return 1
  kit 0 install && reported unchanged || return 1
  after=$(checksum) || return 1
  [ "$before" = "$after" ]
}

preserve() {
  local path mode
  for path in "$claude" "$codex" "$gemini"; do
    printf 'user rules\n' > "$path" || return 1
    chmod 640 "$path" || return 1
  done
  kit 0 install || return 1
  for path in "$claude" "$codex" "$gemini"; do
    grep -Fxq 'user rules' "$path" &&
      grep -Fxq "$start" "$path" &&
      grep -Fxq "$end" "$path" &&
      grep -Fxq '# Engineering rules' "$path" &&
      mode=$(permission_bits "$path") && [ "$mode" = '-rw-r-----' ] || return 1
  done
}

line_endings() {
  printf 'tail' > "$claude" && printf 'one\r\ntwo\r\n' > "$codex" || return 1
  kit 0 install || return 1
  tail -c 4 "$claude" | cmp - <(printf tail) || return 1
  awk '!/\r$/ { exit 1 }' "$codex" || return 1
  kit 0 uninstall || return 1
  printf 'tail' | cmp - "$claude" && printf 'one\r\ntwo\r\n' | cmp - "$codex"
}

damaged() {
  local markers before after
  for markers in "$start" "$start"$'\n'"$start"$'\n'"$end" "$end"$'\n'"$start"; do
    printf '%s\n' "$markers" > "$claude" || return 1
    before=$(checksum) || return 1
    kit 1 install --target claude && reported "$claude" || return 1
    after=$(checksum) || return 1
    [ "$before" = "$after" ] || return 1
  done
  printf 'clean\n' > "$claude" && kit 0 install --target claude || return 1
  printf '%s\n' "$start" >> "$claude" || return 1
  before=$(checksum) || return 1
  kit 1 uninstall --target claude || return 1
  after=$(checksum) || return 1
  [ "$before" = "$after" ]
}

conflicts() {
  local folder="$CLAUDE_CONFIG_DIR/skills"
  mkdir -p "$folder/kit-review" && touch "$folder/kit-roles" &&
    ln -s "$HOME" "$folder/kit-stack" || return 1
  kit 1 install --target claude && reported kit-review && reported kit-roles && reported kit-stack || return 1
  [ -L "$folder/kit-evals" ] && kit 0 uninstall --target claude || return 1
  [ -d "$folder/kit-review" ] && [ -f "$folder/kit-roles" ] && [ "$folder/kit-stack" -ef "$HOME" ] || return 1
  kit 0 install --target codex || return 1
  rm "$HOME/.agents/skills/kit-stack" && ln -s "$HOME" "$HOME/.agents/skills/kit-stack" || return 1
  kit 1 uninstall --target codex && reported kit-stack && [ "$HOME/.agents/skills/kit-stack" -ef "$HOME" ]
}

restore() {
  local path
  for path in "$claude" "$codex" "$gemini"; do
    printf 'original %s\n\n' "$path" > "$path" || return 1
  done
  printf '{"model":"local"}' > "$json" || return 1
  kit 0 install && kit 0 uninstall || return 1
  for path in "$claude" "$codex" "$gemini"; do
    printf 'original %s\n\n' "$path" | cmp - "$path" || return 1
  done
  printf '{"model":"local"}' | cmp - "$json" || return 1
  [ ! -s "$state/owned.tsv" ] && [ ! -L "$HOME/.agents/skills/kit-review" ] &&
    [ ! -e "$copies/kit-review" ] && [ ! -L "$opencode/skills/kit-review" ]
}

outside_edit() {
  kit 0 install --target claude || return 1
  { printf 'above\n' && cat "$claude" && printf 'below'; } > edited || return 1
  mv edited "$claude" && kit 0 uninstall --target claude || return 1
  printf 'above\nbelow' | cmp - "$claude"
}

changed_copy() {
  kit 0 install --target antigravity || return 1
  printf 'local' > "$copies/kit-review/SKILL.md" || return 1
  kit 1 doctor --target antigravity && reported kit-review || return 1
  kit 1 uninstall --target antigravity && reported kit-review || return 1
  printf 'local' | cmp - "$copies/kit-review/SKILL.md"
}

override() {
  local override_path="$CODEX_HOME/AGENTS.override.md"
  printf 'preferred\n' > "$override_path" || return 1
  kit 0 install --target codex && grep -Fxq "$start" "$override_path" && [ ! -e "$codex" ] || return 1
  kit 0 uninstall --target codex && : > "$override_path" || return 1
  kit 0 install --target codex && grep -Fxq "$start" "$codex" && [ ! -s "$override_path" ]
}

json_rules() {
  local original='{"instructions":["keep"],"model":"local"}'
  printf '%s\n' "$original" > "$json" || return 1
  if [ -n "$jq_path" ]; then
    kit 0 install --target opencode && kit 0 install --target opencode || return 1
    jq -e --arg rule "$root/rules/core.md" '.instructions == ["keep", $rule]' "$json" > /dev/null || return 1
    kit 0 uninstall --target opencode && printf '%s\n' "$original" | cmp - "$json" || return 1
    kit 0 install --target opencode || return 1
    printf '{"instructions":["edited"]}\n' > "$json" || return 1
    kit 0 install --target opencode && kit 0 uninstall --target opencode || return 1
    printf '{"instructions":["edited"]}\n' | cmp - "$json" || return 1
    printf '%s\n' "$original" > "$json" || return 1
  fi
  tool_path="$sandbox/tools"
  kit 0 install --target opencode && reported "\"$root/rules/core.md\"" || return 1
  printf '%s\n' "$original" | cmp - "$json" || return 1
  kit 1 doctor --target opencode && reported manual || return 1
  tool_path="$sandbox/tools:$sandbox/json"
  printf '// comment\n{}\n' > "$json" || return 1
  kit 0 install --target opencode && reported "\"$root/rules/core.md\"" || return 1
  printf '// comment\n{}\n' | cmp - "$json"
}

stale() {
  kit 0 install --target claude || return 1
  sed 's/# Engineering rules/# Old rules/' "$claude" > old && mv old "$claude" || return 1
  kit 1 doctor --target claude && reported stale && reported 'kit install --target claude' || return 1
  kit 0 install --target claude && grep -Fxq '# Engineering rules' "$claude" &&
    kit 0 doctor --target claude
}

# Reads sandbox, log, claude and tool_path, sets tool_path and CLAUDE_CONFIG_DIR.
absent() {
  rmdir "$CLAUDE_CONFIG_DIR" || return 1
  kit 0 install --target all && reported skipped && [ ! -e "$CLAUDE_CONFIG_DIR" ] || return 1
  kit 1 doctor --target claude && reported skipped || return 1
  mkdir fake && ln -s "$BASH" fake/claude || return 1
  tool_path="$sandbox/fake:$tool_path"
  CLAUDE_CONFIG_DIR="$HOME/custom claude"
  kit 0 install --target claude && grep -Fxq "claude: CLI $sandbox/fake/claude" "$log" &&
    [ -f "$CLAUDE_CONFIG_DIR/CLAUDE.md" ] && [ ! -e "$claude" ]
}

# Reads log and CLAUDE_CONFIG_DIR, sets nothing.
folder_only() {
  local command_name
  for command_name in install doctor uninstall; do
    kit 0 "$command_name" --target claude &&
      grep -Fxq "claude: config folder $CLAUDE_CONFIG_DIR, CLI not found on PATH" "$log" || return 1
  done
}

escape() {
  local outside="$sandbox/outside"
  printf 'safe' > "$outside" && ln -s "$outside" "$claude" || return 1
  kit 0 install --target claude && reported "$claude resolves to $outside" && [ -L "$claude" ] &&
    grep -Fxq "$start" "$outside" && kit 0 uninstall || return 1
  printf 'safe' | cmp - "$outside" || return 1
  rm "$claude" && rmdir "$CLAUDE_CONFIG_DIR/skills" && mkdir external && ln -s "$sandbox/external" "$CLAUDE_CONFIG_DIR/skills" || return 1
  kit 0 install --target claude && [ external/kit-review -ef "$root/skills/kit-review" ] && kit 0 uninstall || return 1
  mkdir -p "$HOME/.local" && ln -s "$sandbox/external" "$HOME/.local/unsafe" || return 1
  XDG_STATE_HOME="$HOME/.local/unsafe"
  kit 0 install --target codex && [ -s external/engineering-kit/owned.tsv ] && [ -f "$codex" ]
}

usage() {
  kit 0 help && kit 2 && kit 2 wrong && kit 2 install --target &&
    kit 2 uninstall --target wrong && kit 2 doctor extra && kit 2 help extra
}

spaces() {
  local checkout="$sandbox/kit with spaces"
  copy_checkout "$checkout" || return 1
  ln -s 'kit with spaces/bin/kit' command || return 1
  cli="$sandbox/command"
  touch "$opencode/AGENTS.md" || return 1
  kit 0 install && [ "$HOME/.agents/skills/kit-review" -ef "$checkout/skills/kit-review" ] || return 1
  if [ -n "$jq_path" ]; then
    kit 0 doctor && grep -Fq "$checkout/rules/core.md" "$json" || return 1
  fi
  printf 'updated\n' >> "$checkout/skills/kit-review/SKILL.md" || return 1
  kit 1 doctor --target antigravity && reported kit-review || return 1
  kit 0 install --target antigravity && diff -r "$checkout/skills/kit-review" "$copies/kit-review" || return 1
  printf 'newer\n' >> "$checkout/skills/kit-review/SKILL.md" || return 1
  kit 0 uninstall && [ ! -e "$copies/kit-review" ]
}

check fresh 'install and doctor for each target' quick
install_fixture kit-review kit-roles kit-stack kit-evals || exit 1
check idempotent 'second install leaves HOME unchanged'
check preserve 'user rules and file modes'
check line_endings 'missing final newline and CRLF'
check damaged 'damaged markers stop the target'
check conflicts 'foreign file, folder and link'
check restore 'uninstall restores original bytes' quick
check outside_edit 'edits outside the block survive'
check changed_copy 'modified Antigravity copy is kept'
check override 'nonempty Codex override wins'
check json_rules 'OpenCode instructions and manual fallback'
check stale 'doctor detects stale rules and install refreshes them'
check absent 'missing tool is skipped'
check escape 'symlinks leaving HOME are refused'
check usage 'wrong usage exits 2'
check spaces 'checkout with spaces via a symlink'
check folder_only 'config folder without a CLI is reported and handled'
[ "$failures" = 0 ]
