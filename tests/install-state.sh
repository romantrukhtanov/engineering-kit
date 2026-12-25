#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/install-common.bash" || exit 1
install_fixture kit-review || exit 1

start='<!-- engineering-kit:start -->'
end='<!-- engineering-kit:end -->'

# Reads HOME, sets cli.
move_opencode() {
  cli="$HOME/first kit/bin/kit"
  copy_checkout "$HOME/first kit" && kit 0 install --target opencode &&
    mv "$HOME/first kit" "$HOME/moved kit" || return 1
  cli="$HOME/moved kit/bin/kit"
}

# Reads jq_path, HOME and json.
opencode_reinstall() {
  [ -n "$jq_path" ] || return 0
  move_opencode &&
    jq '.instructions = ["keep"] + .instructions + ["other/rules/core.md"]' "$json" > "$HOME/edit" &&
    mv "$HOME/edit" "$json" && kit 0 install --target opencode &&
    jq -e --arg rule "$HOME/moved kit/rules/core.md" \
      '.instructions == ["keep", $rule, "other/rules/core.md"]' "$json" > /dev/null &&
    kit 0 doctor --target opencode && kit 0 uninstall --target opencode &&
    jq -e '.instructions == ["keep", "other/rules/core.md"]' "$json" > /dev/null
}

# Reads jq_path, HOME, json and state.
opencode_uninstall() {
  [ -n "$jq_path" ] || return 0
  move_opencode &&
    jq '.instructions += ["other/rules/core.md"]' "$json" > "$HOME/edit" &&
    mv "$HOME/edit" "$json" && kit 0 uninstall --target opencode &&
    jq -e '.instructions == ["other/rules/core.md"]' "$json" > /dev/null && [ ! -s "$state/owned.tsv" ]
}

# Reads jq_path, HOME, log and json.
opencode_doctor() {
  [ -n "$jq_path" ] || return 0
  printf '{"model":"local"}' > "$json" && move_opencode &&
    kit 1 doctor --target opencode &&
    grep -F "$HOME/first kit/rules/core.md" "$log" | grep -F 'stale' | grep -F 'kit install --target opencode' > /dev/null &&
    kit 0 install --target opencode && kit 0 uninstall --target opencode &&
    printf '{"model":"local"}' | cmp - "$json"
}

# Reads jq_path, json, log and root.
opencode_unrecorded() {
  [ -n "$jq_path" ] || return 0
  local original='{"instructions":["/other/rules/core.md","keep"]}'
  printf '%s\n' "$original" > "$json" && kit 0 install --target opencode &&
    [ "$(grep -c 'unrecorded' "$log")" = 1 ] &&
    jq -e --arg rule "$root/rules/core.md" \
      '.instructions == ["/other/rules/core.md", "keep", $rule]' "$json" > /dev/null &&
    kit 0 uninstall --target opencode && printf '%s\n' "$original" | cmp - "$json"
}

# Reads jq_path, json and HOME.
opencode_existing_path() {
  [ -n "$jq_path" ] || return 0
  local destination="$HOME/moved kit/rules/core.md"
  move_opencode &&
    jq --arg rule "$destination" '.instructions = [$rule, "keep"] + .instructions' "$json" > "$HOME/edit" &&
    mv "$HOME/edit" "$json" && kit 0 install --target opencode &&
    jq -e --arg rule "$destination" '.instructions == [$rule, "keep", $rule]' "$json" > /dev/null &&
    kit 0 uninstall --target opencode &&
    jq -e --arg rule "$destination" '.instructions == [$rule, "keep"]' "$json" > /dev/null
}

moved() {
  local link="$CLAUDE_CONFIG_DIR/skills/kit-review"
  copy_checkout kit-a || return 1
  cli="$sandbox/kit-a/bin/kit"
  kit 0 install --target claude && mv kit-a kit-b || return 1
  cli="$sandbox/kit-b/bin/kit"
  kit 1 doctor --target claude && reported 'points to another kit location' &&
    reported 'kit install --target claude' || return 1
  kit 0 install --target claude && [ "$link" -ef kit-b/skills/kit-review ] &&
    kit 0 doctor --target claude || return 1
  rm "$link" && ln -s "$HOME" "$link" || return 1
  kit 1 install --target claude && [ "$link" -ef "$HOME" ]
}

lost_state() {
  export OPENCODE_DISABLE_CLAUDE_CODE_PROMPT=1
  printf 'keep\n' > "$claude" && printf '{"instructions":["keep"]}\n' > "$json" || return 1
  kit 0 install && rm -rf "$state" || return 1
  kit 0 uninstall && reported 'nothing recorded' && [ "$(awk 'END {print NR}' "$log")" = 1 ] || return 1
  kit 0 install && kit 0 uninstall || return 1
  printf 'keep\n' | cmp - "$claude" && [ ! -s "$codex" ] && [ ! -s "$gemini" ] &&
    [ ! -L "$CLAUDE_CONFIG_DIR/skills/kit-review" ] && [ ! -e "$copies/kit-review" ] &&
    [ ! -L "$opencode/skills/kit-review" ] && [ ! -s "$state/owned.tsv" ] || return 1
  if [ -n "$jq_path" ]; then
    jq -e '.instructions == ["keep"]' "$json" > /dev/null || return 1
  fi
  printf '%s\nmine\n%s\n' "$start" "$end" > "$claude" || return 1
  kit 1 install --target claude && grep -Fxq mine "$claude" && ! grep -Fq "$claude" "$state/owned.tsv"
}

advice() {
  printf '%s\n' "$start" > "$claude" || return 1
  kit 1 install --target claude && reported 'repair or delete' && ! reported 'kit install' || return 1
  kit 1 doctor --target claude && reported 'repair or delete' && ! reported 'kit install' || return 1
  rm "$claude" && mkdir -p "$CLAUDE_CONFIG_DIR/skills/kit-review" || return 1
  kit 1 install --target claude && reported 'move it away' && ! reported 'kit install' || return 1
  kit 0 install --target antigravity && printf 'mine' > "$copies/kit-review/SKILL.md" || return 1
  kit 1 doctor --target antigravity && reported 'delete it or keep it' && ! reported 'kit install' || return 1
  ln -s .agents "$HOME/.agents" || return 1
  kit 1 install --target codex && reported "$HOME/.agents" && reported 'link loop' && ! reported 'kit install'
}

external_state() {
  ln -s "$sandbox" "$sandbox/alias" || return 1
  XDG_STATE_HOME="$sandbox/alias/${HOME##*/}/ext-state"
  kit 0 install --target claude && [ -f "$HOME/ext-state/engineering-kit/owned.tsv" ] || return 1
  mv "$HOME/ext-state/engineering-kit" "$HOME/saved" &&
    ln -s "$HOME/saved" "$HOME/ext-state/engineering-kit" || return 1
  kit 0 install --target claude && kit 0 doctor --target claude &&
    mv "$HOME/saved/backups" "$HOME/backups" && ln -s "$HOME/backups" "$HOME/saved/backups" &&
    kit 1 install --target claude && reported 'linked backup folder'
}

dangling() {
  ln -s missing.md "$claude" || return 1
  kit 0 install --target claude && reported "$claude resolves to $CLAUDE_CONFIG_DIR/missing.md" &&
    [ -L "$claude" ] && grep -Fxq "$start" "$CLAUDE_CONFIG_DIR/missing.md" &&
    kit 0 uninstall && [ -L "$claude" ] && [ ! -e "$CLAUDE_CONFIG_DIR/missing.md" ]
}

fences() {
  printf '%s\n' '````md' "$start" '```' "$start" '````' '  ~~~' "$end" '  ~~~~' > examples || return 1
  cp examples "$claude" && kit 0 install --target claude &&
    [ "$(head -n 1 "$claude")" = "$start" ] && kit 0 doctor --target claude &&
    kit 0 uninstall --target claude && cmp examples "$claude"
}

read_only() {
  local before after
  printf 'mine\n' > "$claude" && chmod 444 "$claude" || return 1
  before=$(checksum) || return 1
  kit 1 install --target claude && reported 'read-only' && reported "$claude" || return 1
  after=$(checksum) && [ "$before" = "$after" ]
}

string_instructions() {
  local original='{"instructions":"foo.md"}'
  printf '%s\n' "$original" > "$json" || return 1
  local search_path
  for search_path in "$tool_path" "$sandbox/tools"; do
    tool_path=$search_path
    kit 0 install --target opencode && reported 'is a string' &&
      reported "array" && reported "$root/rules/core.md" && ! reported foo.md &&
      printf '%s\n' "$original" | cmp - "$json" || return 1
  done
}

target_names() {
  local program
  for program in claude codex antigravity opencode; do
    grep -Fq "target_$program() {" "$cli" && ! grep -q "^$program()" "$cli" || return 1
  done
  # Match the literal variable reference in the script.
  # shellcheck disable=SC2016
  ! grep -Fq '    "$target" ||' "$cli"
}

caller_notes() {
  awk '
    /^(read_text|owned|record|save_original|apply_rules|split_block|block_rules|manual_json|json_rules|manage_rules|manage_link|manage_copy|manage_skill|check_owned|manage_target|problem)\(\)/ {
      if (comment !~ /^# Reads .* sets /) {
        exit 1
      }
    }
    { comment = $0 }
  ' "$cli"
}

stat_fallback() {
  mkdir gnu || return 1
  cat > gnu/stat << 'SH'
#!/usr/bin/env bash
if [ "$1" = -f ]; then
  printf 'bsd\n' >> probes
  exit 1
fi
[ "$1" = -c ] && [ "$2" = '%a' ] || exit 1
printf 'gnu\n' >> probes
printf '640\n'
SH
  chmod +x gnu/stat && printf 'mine\n' > "$claude" && chmod 640 "$claude" || return 1
  tool_path="$sandbox/gnu:$tool_path"
  kit 0 install --target claude && grep -Fxq bsd probes && grep -Fxq gnu probes &&
    [ "$(permission_bits "$claude")" = '-rw-r-----' ]
}

plain_scalar() (
  mkdir -p fixture/skills/kit-example && cd fixture || exit 1
  copy_checker && cp -R "$root/rules" . || exit 1
  printf '# Rules\n' > rules/core.md || exit 1
  printf '%s\n' '---' 'name: kit-example' 'description: first line' > skills/kit-example/SKILL.md || exit 1
  printf '  %01030d\n---\n' 0 >> skills/kit-example/SKILL.md || exit 1
  git init -q && git add -A || exit 1
  "$BASH" scripts/check.sh > "$log" 2>&1
  [ "$?" = 1 ] && reported 'one line or a block scalar'
)

private_state() {
  [ -n "$jq_path" ] || return 0
  local listing
  printf '{"apiKey":"synthetic-private"}' > "$json" && kit 0 install --target opencode &&
    kit 0 install --target antigravity && [ -s "$state/backups/opencode$json/installed" ] &&
    listing=$(find "$state" \( -type f ! -perm 600 -o -type d ! -perm 700 \) -print) &&
    [ -z "$listing" ] && kit 0 uninstall --target opencode &&
    [ ! -e "$state/backups/opencode" ] && [ -d "$state/backups/antigravity" ] &&
    kit 0 uninstall && [ "$(ls -A "$state")" = owned.tsv ] && [ ! -s "$state/owned.tsv" ]
}

recorded_paths() {
  kit 0 install --target codex && kit 0 install --target claude || return 1
  export CODEX_HOME="$HOME/new" CLAUDE_CONFIG_DIR="$HOME/new"
  mkdir "$CODEX_HOME" && kit 0 uninstall --dry-run --target codex && reported "$codex" &&
    kit 0 uninstall --target codex && [ ! -e "$codex" ] && kit 0 uninstall &&
    [ ! -e "$claude" ] && [ ! -L "${claude%/*}/skills/kit-review" ] && [ ! -s "$state/owned.tsv" ] &&
    printf 'unknown\tlink\t%s\n' "$HOME/left" > "$state/owned.tsv" && kit 1 uninstall && reported "$HOME/left"
}

rules_destination() {
  printf 'mine\n' > "$HOME/shared" && ln -s "$HOME/shared" "$codex" &&
    kit 0 install --dry-run --target codex && reported "$HOME/shared" &&
    kit 0 install --target codex && reported "$HOME/shared" && [ -L "$codex" ] &&
    kit 0 uninstall && reported "$HOME/shared" && printf 'mine\n' | cmp - "$HOME/shared"
}

shared_rules() {
  local backup="$state/backups/claude$claude/original" first second
  printf 'mine\n' > "$claude" && ln -s "$claude" "$codex" || return 1
  for first in codex claude; do
    second=claude
    if [ "$first" = claude ]; then
      second=codex
    fi
    kit 0 install --target claude && kit 0 install --target codex &&
      kit 0 uninstall --dry-run --target "$first" && reported "would keep rules block for $second" &&
      ! reported "would update $claude" && ! reported "would remove $backup" &&
      kit 0 uninstall --target "$first" && reported "keeping rules block for $second" &&
      ! grep -q "^$first"$'\tblock\t' "$state/owned.tsv" && grep -Fxq "$start" "$claude" &&
      printf 'mine\n' | cmp - "$backup" && kit 0 doctor --target "$second" &&
      kit 0 uninstall --target "$second" && printf 'mine\n' | cmp - "$claude" &&
      [ ! -e "$state/backups" ] && [ ! -s "$state/owned.tsv" ] || return 1
  done
}

inherited_rules() {
  kit 0 install --target claude && kit 0 install --target opencode &&
    sed '2s/.*/stale/' "$claude" > "$HOME/stale" && mv "$HOME/stale" "$claude" &&
    kit 0 install --target opencode && reported 'stale inherited rules. Run kit install --target claude' &&
    kit 1 doctor --target opencode && reported 'stale' && reported 'kit install --target claude'
}

help_flags() {
  local command_name flag
  for flag in -h --help; do
    kit 0 "$flag" && reported 'Usage: kit' || return 1
    for command_name in install uninstall update version doctor probe vendor review-cli help; do
      kit 0 "$command_name" "$flag" && reported 'Usage: kit' || return 1
    done
  done
}

changelog_names() (
  mkdir -p "$HOME/check/hosts/example" && cd "$HOME/check" &&
    copy_checker && printf 'example\n' > CHANGELOG.md &&
    git init -q && git add -A || exit 1
  "$BASH" scripts/check.sh > "$log" 2>&1
  [ "$?" = 1 ] && reported 'move references to example' && reported CHANGELOG.md
)

killed_write() {
  local leftover notices
  mkdir "$HOME/hooks" && printf 'private\n' > "$claude" && chmod 600 "$claude" || return 1
  cat > "$HOME/hooks/mv" << 'SH' || return 1
#!/usr/bin/env bash
if [ "$3" = "$CLAUDE_CONFIG_DIR/CLAUDE.md" ]; then
  printf '%s\n' "$2" > "$HOME/pending" && kill -9 "$PPID"
  exit 1
fi
exec "$REAL_MV" "$@"
SH
  chmod +x "$HOME/hooks/mv" && export REAL_MV="$sandbox/tools/mv" || return 1
  tool_path="$HOME/hooks:$tool_path" kit 1 install --target claude &&
    IFS= read -r leftover < "$HOME/pending" && grep -Fxq private "$leftover" &&
    grep -Fxq "$start" "$leftover" && printf 'private\n' | cmp - "$claude" &&
    [ "$(permission_bits "$leftover")" = '-rw-------' ] &&
    touch -t 200001010000 "$leftover" && kit 0 install --target claude &&
    [ -f "$leftover" ] && notices=$(grep -Fc "Cannot verify temporary file, leaving $leftover" "$log") && [ "$notices" = 1 ]
}

check killed_write 'SIGKILL before rename leaves a private copy and warns on retry'
check private_state 'private state until last uninstall'
check recorded_paths 'uninstall uses recorded paths and reports leftovers'
check rules_destination 'symlinked rules report physical destination'
check shared_rules 'shared block and backup stay until the last target is removed'
check inherited_rules 'doctor compares inherited Claude rules'
check help_flags 'help flags for every command'
check changelog_names 'core name check includes changelog'
check moved 'owned links follow a moved kit'
check lost_state 'install adopts matching files after state loss'
check advice 'actionable problem messages'
check external_state 'external state under a linked ancestor'
check dangling 'dangling rules link names both paths'
check fences 'fenced markers are examples'
check read_only 'read-only rules stay intact'
check string_instructions 'OpenCode string to array advice'
check target_names 'explicit target dispatch'
check caller_notes 'caller variables documented'
check stat_fallback 'BSD then GNU stat'
check plain_scalar 'reject continued plain frontmatter'
check opencode_reinstall 'OpenCode replaces only the recorded path in place after a move'
check opencode_uninstall 'OpenCode uninstall after a move preserves later edits'
check opencode_doctor 'OpenCode doctor reports the stale path and fix after a move'
check opencode_unrecorded 'OpenCode leaves similar unrecorded paths alone with one notice'
check opencode_existing_path 'OpenCode preserves a preexisting destination at its own position'

# Reads root and log, sets nothing.
malformed_references() (
  mkdir -p references/skills/kit-example references/rules && cd references || exit 1
  copy_checker &&
    printf '%s\n' '---' 'name: kit-example' 'description: example' '---' > skills/kit-example/SKILL.md &&
    printf '%s\n' 'kit-example kit-* kit-<name> kit review-cli' > rules/core.md &&
    git init -q && git add -A && "$BASH" scripts/check.sh > "$log" 2>&1 || exit 1
  printf '%s\n' 'kit-Missing kit-missing-' >> rules/core.md || exit 1
  "$BASH" scripts/check.sh > "$log" 2>&1
  [ "$?" = 1 ] && reported 'kit-Missing' && reported 'kit-missing-'
)

check malformed_references 'malformed skill references fail outside placeholders'

[ "$failures" -eq 0 ]
