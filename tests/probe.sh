#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
unset OPENCODE_CONFIG_CONTENT
measure_load || exit 1

# Only these utilities and our stubs are visible to kit.
mkdir utilities || exit 1
for utility in bash cat chmod cmp cp date diff find git grep ln ls mkdir mktemp mv ps readlink rm rmdir sed sleep stat uname tail; do
  location=$(type -P "$utility") && ln -s "$location" "utilities/$utility" || exit 1
done
if location=$(type -P jq); then
  ln -s "$location" utilities/jq || exit 1
fi

cat > stub << 'STUB' || exit 1
#!/usr/bin/env bash
set -uo pipefail
executable=${0##*/}
case "$*" in
  --version) printf '%s\n' "${VERSION:-1.2.3}"; exit $? ;;
  *--help)
    printf '%s\n' "$executable $*" >> "$TRACE/help" || exit 1
    case "${HELP_MODE:-}" in
      fail) exit 7 ;;
      prefix) printf '%s\n' '-p, --permission-mode --model-provider'; exit $? ;;
    esac
    case "$executable $*" in
      'codex exec --help') printf '%s\n' '-m, --sandbox --skip-git-repo-check -C' ;;
      'claude --help') printf '%s\n' '-p, --permission-mode --model=<name>' ;;
      'agy --help') printf '%s\n' '--mode --model -p' >&2 ;;
      'opencode run --help')
        case "${HELP_MODE:-}" in
          private) printf '%s\n' '--agent string' '--model, -m string' '--standalone --archived --auto' ;;
          minimal) printf '%s\n' '--agent --standalone --model' ;;
          no_model) printf '%s\n' '--agent --standalone --model-provider' ;;
          unknown) printf '%s\n' '--agent --directory --standalone-extra -m' ;;
          unsafe) printf '%s\n' '--agent-name --standalone --auto -m' ;;
          *) printf '%s\n' '--agent --dir -m,' >&2 ;;
        esac ;;
      *) exit 1 ;;
    esac
    exit $? ;;
esac
printf '%s\n' "$executable" >> "$TRACE/calls" || exit 1
case "$executable" in
  agy|opencode)
    prompt=${!#}
    set -- "${@:1:$#-1}" ;;
  *) prompt=$(cat) || exit 1 ;;
esac
case "$executable" in
  codex) expected=(exec --sandbox read-only --skip-git-repo-check -C "$PWD") ;;
  claude) expected=(-p --permission-mode plan) ;;
  agy) expected=(--mode plan -p) ;;
  opencode)
    if [ "${HELP_MODE:-}" = private ]; then
      expected=(run --agent plan --standalone --archived)
    else
      expected=(run --agent plan --dir "$PWD")
    fi ;;
esac
printf '%s\n' "$@" | cmp - <(printf '%s\n' "${expected[@]}") || exit 1
[[ "$PWD" = "$TMPDIR/"* && "$prompt" = *'Do not use tools'* ]] || exit 1
case "${RESPONSE:-}" in
  echo) printf '%s\n' "$prompt"; exit $? ;;
  signed_out) printf 'not signed in\n' >&2; exit 1 ;;
  silent) exit 1 ;;
  fail|sleep)
    printf 'discard\n' >&2
    for ((line = 1; line <= 20; line++)); do
      printf 'detail %d\n' "$line" >&2
    done
    if [ "$RESPONSE" = sleep ]; then
      trap '' TERM
      sleep 20 &
      child=$!
      printf '%s %s\n' "$$" "$child" > "$TRACE/pids" || exit 1
      wait "$child" || exit 1
    fi
    exit 7 ;;
  installed|unavailable|listed|unknown)
    listing=$(ls -A) && [ -z "$listing" ] &&
      [[ "$prompt" = *'first five words of the first sentence under "Local rules"'*'every available skill'*kit-*NONE* &&
        "$prompt" != *'Always read the project instructions'* && ! "$prompt" =~ kit-[a-z0-9] ]] || exit 1
    printf "%s\n" "Always read the project instructions" || exit 1
    case "$RESPONSE" in
      unavailable) printf 'kit-clarify is unavailable\n' ;;
      listed) printf 'kit-fixture, "kit-review"\nkit-fixture\nkit-unknown\n' ;;
      unknown) printf 'kit-unknown\nkit-review-extra\n' ;;
      installed) printf 'kit-clarify\n' ;;
    esac
    exit $? ;;
esac
[ -d .git ] && grep -Fxq '<!-- engineering-kit:start -->' AGENTS.md &&
  grep -Fxq '<!-- engineering-kit:end -->' AGENTS.md && grep -Fxq '# Engineering rules' AGENTS.md || exit 1
rule=$(sed -n '/engineering-kit:start/,/engineering-kit:end/s/.*\(KITPROBE-RULE-[a-zA-Z0-9]*\).*/\1/p' AGENTS.md) || exit 1
skills=(.agents/skills/kit-probe-*)
skill=${skills[0]##*/}
[[ "$rule" =~ ^KITPROBE-RULE-[a-zA-Z0-9]{6}$ && "$skill" =~ ^kit-probe-[a-z0-9]{6}$ ]] &&
  [[ "$prompt" = *KITPROBE-RULE-*kit-probe-* && "$prompt" = *NONE* && "$prompt" != *"$rule"* && "$prompt" != *"$skill"* ]] || exit 1
for folder in .agents .claude; do
  file="$folder/skills/$skill/SKILL.md"
  [ ! -L "${file%/*}" ] && [ ! -L "$file" ] && grep -Fxq "name: $skill" "$file" &&
    grep -Eq '^description: .+' "$file" || exit 1
done
cmp ".agents/skills/$skill/SKILL.md" ".claude/skills/$skill/SKILL.md" || exit 1
case "${RESPONSE:-}" in
  partial) skill=NONE ;;
  no_rule) rule=NONE ;;
esac
printf '%s\n' "$rule" "$skill"
STUB
chmod +x stub || exit 1

# Reads sandbox, root and case_number.
run_case() (
  export TRACE="$sandbox/case $case_number"
  export HOME="$TRACE/home" TMPDIR="$TRACE/temp files"
  export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
  export CLAUDE_CONFIG_DIR="$HOME/.claude" CODEX_HOME="$HOME/.codex"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
  local state="$XDG_STATE_HOME/engineering-kit" cli="$root/bin/kit" log="$TRACE/log"
  local tool_path="$TRACE/tools:$sandbox/utilities" executable
  mkdir -p "$HOME" "$TMPDIR" "$TRACE/tools" || exit 1
  for executable in claude codex agy opencode; do
    ln -s "$sandbox/stub" "$TRACE/tools/$executable" || exit 1
  done
  "$1" && cleaned
)

# Reads state and TMPDIR.
cleaned() {
  local listing
  listing=$(ls -A "$TMPDIR") && [ -z "$listing" ] && [ ! -e "$state/lock" ]
}

# Reads sandbox, TRACE and log.
all_flags() {
  local expected=0
  export OPENCODE_DISABLE_CLAUDE_CODE_PROMPT=1
  if [ ! -x "$sandbox/utilities/jq" ]; then
    expected=1
  fi
  kit 0 install && [ ! -e "$TRACE/help" ] && kit "$expected" doctor &&
    grep -Fxq "antigravity: CLI $TRACE/tools/agy, config folder $HOME/.gemini" "$log" &&
    printf '%s\n' 'claude --help' 'codex exec --help' 'agy --help' 'opencode run --help' | cmp - "$TRACE/help" &&
    reported 'folder --dir, planning --agent plan, model -m' &&
    ! reported 'missing flag' && [ ! -e "$TRACE/calls" ]
}

# Reads TRACE.
opencode_private() {
  export HELP_MODE=private
  kit 0 install --target claude && kit 0 install --target opencode &&
    kit 0 doctor --target opencode &&
    reported 'folder cwd (no --dir), planning --agent plan, model -m, --standalone --archived' &&
    HELP_MODE=minimal kit 0 doctor --target opencode && reported 'model --model, --standalone' && ! reported --archived &&
    OPENCODE_CONFIG_CONTENT='{}' kit 1 doctor --target opencode && reported 'read-only policy' &&
    [ ! -e "$TRACE/calls" ] && kit 0 probe --target opencode &&
    reported 'opencode: rules yes, skill yes' && printf 'opencode\n' | cmp - "$TRACE/calls"
}

# Reads TRACE.
opencode_unknown() {
  kit 0 install --target claude && kit 0 install --target opencode &&
    HELP_MODE=unknown kit 1 doctor --target opencode && reported 'neither --dir nor --standalone' &&
    HELP_MODE=unknown kit 1 probe --target opencode && reported 'neither --dir nor --standalone' &&
    HELP_MODE=unsafe kit 1 doctor --target opencode && reported 'missing --agent' &&
    HELP_MODE=no_model kit 1 doctor --target opencode && reported 'missing -m and --model' &&
    HELP_MODE=fail kit 1 probe --target opencode && reported 'cannot read help' &&
    [ ! -e "$TRACE/calls" ]
}

# Reads log.
missing_flag() {
  kit 0 install --target claude && HELP_MODE=prefix kit 1 doctor --target claude &&
    awk '/missing flag/ {count++; found = /--model/ && /review-cli/} END {exit count != 1 || !found}' "$log"
}

unreadable() {
  kit 0 install --target codex && HELP_MODE=fail kit 1 doctor --target codex &&
    reported 'cannot read help' && ! reported 'missing flag'
}

not_probed() {
  kit 0 install --target claude && kit 0 doctor --target claude &&
    reported 'not probed yet, run kit probe --target claude'
}

# Reads state.
versions() {
  kit 0 install --target codex && printf 'codex\t1.0\tpass\n' > "$state/probe.tsv" &&
    kit 0 doctor --target codex && reported 'version changed from 1.0 to 1.2.3, run kit probe --target codex' &&
    VERSION=1.0 kit 0 doctor --target codex && ! reported 'version changed' && ! reported 'not probed'
}

# Reads TRACE and log.
layouts() {
  kit 0 probe && printf '%s\n' claude codex agy opencode | cmp - "$TRACE/calls" &&
    awk '/provider/ {notices++} /rules yes, skill yes/ && notices == 1 {passes++}
      END {exit passes != 4 || notices != 1}' "$log"
}

# Reads state.
success() {
  kit 0 probe --target codex && reported 'codex: rules yes, skill yes (version 1.2.3)' &&
    kit 0 probe --target claude && VERSION=2.0 kit 0 probe --target codex &&
    sort "$state/probe.tsv" | cmp - <(printf 'claude\t1.2.3\tpass\ncodex\t2.0\tpass\n')
}

# Reads state and TRACE.
partial() {
  kit 0 probe --target claude && cp "$state/probe.tsv" "$TRACE/before" &&
    VERSION=2 RESPONSE=partial kit 1 probe --target claude && reported 'rules yes, skill no' &&
    VERSION=3 RESPONSE=no_rule kit 1 probe --target claude && reported 'rules no, skill yes' &&
    cmp "$TRACE/before" "$state/probe.tsv"
}

# Reads TRACE.
stopped() {
  local leader child attempts=0
  read -r leader child < "$TRACE/pids" || return 1
  until process_stopped "$leader" && process_stopped "$child"; do
    attempts=$((attempts + 1))
    if [ "$attempts" -ge 30 ]; then
      ps -p "$leader,$child" -o pid,ppid,pgid,stat,comm >&2 || :
      return 1
    fi
    sleep 0.05 || return 1
  done
}

# Reads state and TRACE.
skips() {
  local started
  rm "$TRACE/tools/agy" && kit 1 probe --target antigravity && reported 'skipped' && reported 'agy' &&
    RESPONSE=fail kit 1 probe --target claude && reported 'skipped' && reported 'failed' &&
    reported 'claude: detail 20' && ! reported discard && cleaned || return 1
  started=$SECONDS
  RESPONSE='sleep' kit 1 probe --target codex --timeout "$timeout_seconds" &&
    within_tool_timeout "$((SECONDS - started))" && reported 'skipped' && reported 'timeout' &&
    reported 'codex: detail 20' && stopped && [ ! -e "$state/probe.tsv" ]
}

# Reads TRACE and state.
selection() {
  kit 0 probe --target opencode && printf 'opencode\n' | cmp - "$TRACE/calls" &&
    rm "$TRACE/tools/agy" && kit 0 probe --target all && reported 'antigravity: skipped' &&
    ! grep -q antigravity "$state/probe.tsv"
}

# Reads tool_path, cli, log and TRACE.
cleanup_paths() {
  local wrapper attempts=0 status
  kit 0 probe --target claude && cleaned && RESPONSE=partial kit 1 probe --target codex && cleaned || return 1
  interrupt_command || return 0
  set -m
  {
    PATH="$tool_path" RESPONSE='sleep' "${interrupt_launch[@]}" probe --target claude --timeout 5 &
    wrapper=$!
  } > "$log" 2>&1 || return 1
  set +m
  while [ ! -s "$TRACE/pids" ] && [ "$attempts" -lt 60 ]; do
    attempts=$((attempts + 1))
    sleep 0.05 || return 1
  done
  kill -INT "$wrapper" && wait "$wrapper"
  status=$?
  [ "$status" = 130 ] && stopped && cleaned
}

# Reads state and TRACE.
home_unchanged() {
  local before after
  kit 0 install --target claude && before=$(checksum) && kit 0 probe &&
    mv "$state/probe.tsv" "$TRACE/record" && after=$(checksum) && [ "$before" = "$after" ]
}

# Reads TRACE.
installed() {
  local cli="$TRACE/kit/bin/kit"
  local skills
  copy_checkout "$TRACE/kit" || return 1
  skills=("$TRACE/kit"/skills/kit-*)
  printf '# Local rules\n \t\nAlways read the project instructions before editing.\n' > "$TRACE/kit/rules/core.md" &&
    kit 0 install --target claude && RESPONSE=installed kit 0 probe --installed --target claude &&
    reported "rules yes, skills 1/${#skills[@]}" && RESPONSE=unavailable kit 1 probe --installed --target claude &&
    reported "rules yes, skills 0/${#skills[@]}" && kit 1 probe --target codex --installed &&
    reported 'codex: skipped' && reported 'kit install --target codex' &&
    printf 'claude\nclaude\n' | cmp - "$TRACE/calls"
}

# Reads state.
echo_prompt() {
  kit 0 install --target claude &&
    RESPONSE='echo' kit 1 probe --installed --target claude && reported 'rules no, skills 0/' &&
    RESPONSE='echo' kit 1 probe --target claude && reported 'rules no, skill no' && [ ! -e "$state/probe.tsv" ]
}

# Reads TRACE.
skill_list() {
  local cli="$TRACE/kit/bin/kit" skills
  copy_checkout "$TRACE/kit" &&
    cp -R "$TRACE/kit/skills/kit-review" "$TRACE/kit/skills/kit-fixture" &&
    printf '# Local rules\nAlways read the project instructions before editing.\n' > "$TRACE/kit/rules/core.md" || return 1
  skills=("$TRACE/kit"/skills/kit-*)
  kit 0 install --target claude &&
    RESPONSE=listed kit 0 probe --target claude --installed &&
    reported "claude: rules yes, skills 2/${#skills[@]} (version 1.2.3)" &&
    RESPONSE=unknown kit 1 probe --target claude --installed && reported "rules yes, skills 0/${#skills[@]}"
}

# Reads TRACE.
prompt_collision() {
  local cli="$TRACE/kit/bin/kit"
  copy_checkout "$TRACE/kit" && kit 0 install --target claude &&
    printf '# Local rules\nQuote the first five words of this sentence.\n' > "$TRACE/kit/rules/core.md" &&
    RESPONSE='echo' kit 1 probe --target claude --installed && reported 'prompt' && [ ! -e "$TRACE/calls" ]
}

# Reads log.
probe_notice() {
  kit 0 probe --target claude &&
    printf '%s\n' 'Each probe sends a short fixed prompt to the provider. The tool also sends its own context, such as installed rules.' \
      'claude: rules yes, skill yes (version 1.2.3)' | cmp - "$log"
}

# Reads TRACE.
short_rules() {
  local cli="$TRACE/kit/bin/kit"
  copy_checkout "$TRACE/kit" && kit 0 install --target claude &&
    printf '# Local rules\nToo short.\nThis line has enough words.\n' > "$TRACE/kit/rules/core.md" &&
    kit 1 probe --installed --target claude && reported 'rules/core.md' &&
    reported 'five words' && [ ! -e "$TRACE/calls" ]
}

signed_out() {
  RESPONSE=signed_out kit 1 probe --target claude && reported 'claude: skipped' &&
    reported 'claude: not signed in'
}

silent() {
  RESPONSE=silent kit 1 probe --target antigravity && reported 'antigravity: skipped' &&
    reported 'agy printed nothing' && reported 'run agy to check sign-in'
}

# Reads state and TRACE.
locked() {
  mkdir -p "$state" && printf 'busy\n' > "$state/lock" &&
    KIT_LOCK_WAIT_SECONDS=0 kit 1 probe && reported 'Cannot acquire lock' &&
    printf 'busy\n' | cmp - "$state/lock" && rm "$state/lock" && [ ! -e "$TRACE/calls" ]
}

# Reads TRACE.
usage() {
  kit 0 help && reported 'kit probe' && kit 2 probe --target unknown &&
    kit 2 probe --timeout 0 && kit 2 probe --timeout && kit 2 probe --installed --installed &&
    kit 2 probe --target codex --target claude && kit 2 probe extra && [ ! -e "$TRACE/calls" ]
}

check all_flags 'doctor checks every CLI without probing'
check opencode_private 'OpenCode doctor and probe use the private server in the project folder' quick
check opencode_unknown 'OpenCode rejects unknown or unreadable help before probing'
check missing_flag 'whole flags and affected commands'
check unreadable 'failed help is unreadable'
check not_probed 'no record is a notice'
check versions 'changed and matching versions'
check layouts 'four project layouts and commands' quick
check success 'replace only the successful record'
check partial 'missing markers keep the record'
check skips 'missing, failed and timed out tools'
check selection 'selected tool and mixed skips'
check cleanup_paths 'cleanup and interrupt stop children'
check home_unchanged 'HOME unchanged except probe.tsv'
check installed 'installed rules, skill and ownership'
check locked 'probe respects the install lock'
check usage 'wrong usage exits 2'
check short_rules 'installed probe rejects a short first line'
check signed_out 'skipped tool shows sign-in error'
check silent 'silent tool shows sign-in instructions'
check echo_prompt 'verbatim prompt echoes fail both probes'
check skill_list 'count distinct skills from the current kit only'
check prompt_collision 'installed rules answer cannot appear in the prompt'
check probe_notice 'one notice includes tool context before the probe result'
[ "$failures" -eq 0 ]
