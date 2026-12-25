#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
unset OPENCODE_CONFIG_CONTENT
measure_load || exit 1

make_stubs() {
  local executable
  mkdir "$HOME/tools" || return 1
  cat > "$HOME/tools/codex" << 'STUB' || return 1
#!/usr/bin/env bash
set -uo pipefail
executable=${0##*/}
if [ "$executable $*" = 'opencode run --help' ]; then
  case "${HELP_MODE:-}" in
    private) printf '%s\n' '--agent --standalone --archived --auto --model' ;;
    unknown) printf '%s\n' '--agent --directory -m' ;;
    unsafe) printf '%s\n' '--standalone --auto --model' ;;
    *) printf '%s\n' '--dir --agent -m' ;;
  esac
  exit $?
fi
printf '%s\n' "$executable" >> "$HOME/calls" || exit 1
if [ "$executable" = opencode ] && [ "${HELP_MODE:-}" = private ]; then
  printf '%s\n' "${OPENCODE_CONFIG_CONTENT:-}" > "$HOME/policy" || exit 1
fi
printf '%s\n' "$PWD" > "$HOME/cwd" || exit 1
printf '%s\n' "${LC_ALL-unset}" "${CDPATH-unset}" > "$HOME/environment" || exit 1
case "$executable" in
  agy|opencode)
    printf '%s\n' "${!#}" > "$HOME/argument" || exit 1
    prompt_path=${!#}
    prompt_path=${prompt_path#Read }
    prompt_path=${prompt_path%% *}
    cp "$prompt_path" "$HOME/prompt" || exit 1
    set -- "${@:1:$#-1}" ;;
  *) cat > "$HOME/prompt" || exit 1 ;;
esac
printf '%s\n' "$executable" "$@" > "$HOME/args" || exit 1
if [ "${DIAGNOSTICS:-}" = yes ]; then
  awk 'BEGIN {for (line = 1; line <= 20; line++) print "detail " line}' >&2
  printf 'FATAL: model not found xyz' >&2
fi
case "${RESPONSE:-approve}" in
  plan)
    grep -Fq 'Do not run commands.' "$HOME/argument" &&
      grep -Fq 'Do not run commands.' "$HOME/prompt" || exit 0
    diff_path=$(sed -n 's/^Diff: //p' "$HOME/prompt") || exit 1
    [[ "$diff_path" = "$PWD"/.kit-review.*/diff ]] && [ -s "$diff_path" ] &&
      [ -s "${diff_path%/*}/prompt" ] && [ -f .kit-review ] &&
      grep -Fq 'not part of the change' "$HOME/prompt" || exit 0 ;;
  write) printf changed > tracked && touch extra || exit 1 ;;
  inspect)
    cp -R "$PWD" "$HOME/tree" || exit 1
    diff_path=$(sed -n 's/^Diff: //p' "$HOME/prompt") || exit 1
    [[ "$diff_path" = "$PWD"/.kit-review.*/diff ]] && cp "$diff_path" "$HOME/diff" || exit 1 ;;
  sleep)
    trap '' TERM
    sleep 20 &
    child=$!
    printf '%s %s\n' "$$" "$child" > "$HOME/pids" || exit 1
    if [ -f "$HOME/processes" ]; then
      . "$HOME/processes" && process_list > "$HOME/before" 2>&1 || :
    fi
    wait "$child" || exit 1 ;;
  missing) printf 'Review\nVERDICT: approve\n' && exit 0 || exit 1 ;;
  empty) exit 0 ;;
  echo_prompt)
    sed 's/^/debug: /' "$HOME/prompt" >&2
    cat "$HOME/prompt"
    exit 0 ;;
  endings)
    printf 'FATAL: model not found:\ntrailing spaces   \n' >&2
    exit 7 ;;
  large_stderr)
    awk 'BEGIN {for (line = 1; line <= 5120; line++) printf "%01023d\n", line}' >&2
    exit 7 ;;
  failed)
    printf 'VERDICT: approve\n' || exit 1
    exit 7 ;;
  changes-needed) printf 'VERDICT: changes-needed\n' && exit 0 || exit 1 ;;
esac
printf 'VERDICT: approve\nChecked.\n'
STUB
  chmod +x "$HOME/tools/codex" || return 1
  for executable in claude agy opencode; do
    ln -s codex "$HOME/tools/$executable" || return 1
  done
}

# Sets base and head in the disposable repository.
fixture() {
  git init -q && git fast-import --quiet << 'HISTORY' || return 1
commit refs/heads/change
committer Kit <kit@example.invalid> 1000000000 +0000
data 4
base
M 100644 inline tracked
data 5
base
M 100644 inline .gitignore
data 8
ignored

commit refs/heads/change
committer Kit <kit@example.invalid> 1000000010 +0000
data 4
head
M 100644 inline tracked
data 5
head
M 100644 inline added
data 4
new

HISTORY
  head=$(git rev-parse change) && base=$(git rev-parse change^) &&
    git read-tree "$base" && printf 'local\n' > tracked &&
    printf 'ignored\n' > .gitignore && touch ignored untracked
}

# Prepare one repository and copy its working tree, index and stubs into each home.
export HOME="$sandbox/template"
export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
mkdir -p "$HOME/repo with spaces" "$HOME/temp files" && make_stubs &&
  copy_checkout "$HOME/kit with spaces" kit-review && cd "$HOME/repo with spaces" &&
  fixture && cd "$sandbox" || exit 1

# Reads sandbox, case_number, base and head.
run_case() (
  export HOME="$sandbox/case $case_number"
  export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
  export CLAUDE_CONFIG_DIR="$HOME/.claude" CODEX_HOME="$HOME/.codex"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
  export TMPDIR="$HOME/temp files"
  local cli="$HOME/kit with spaces/bin/kit"
  export PATH="$HOME/tools:$PATH"
  cp -R "$sandbox/template" "$HOME" && cd "$HOME/repo with spaces" || exit 1
  "$1" && clean
)

# Reads cli.
review() {
  local expected=$1
  shift
  "$BASH" "$cli" review-cli "$@" > "$HOME/output" 2> "$HOME/errors"
  review_status=$?
  if [ "$review_status" -ne "$expected" ]; then
    printf 'Expected %s, got %s\n' "$expected" "$review_status" >&2
    return 1
  fi
}

# Reads base and head.
run_head() {
  local expected=$1 tool=$2
  shift 2
  review "$expected" --with "$tool" --base "$base" --head "$head" "$@"
}

# Reads base, head and TMPDIR.
flags() {
  local tool executable snapshot model_flag expected_flags
  for tool in codex claude antigravity opencode; do
    executable=$tool
    model_flag=-m
    case "$tool" in
      claude) model_flag=--model ;;
      antigravity)
        executable=agy
        model_flag=--model
        ;;
    esac
    run_head 0 "$tool" "$@" && read -r snapshot < "$HOME/cwd" &&
      [[ "$snapshot" = "$TMPDIR/"*/* ]] && grep -Fq "$tool" "$HOME/errors" || return 1
    case "$tool" in
      codex) expected_flags=(exec --sandbox read-only --skip-git-repo-check -C "$snapshot") ;;
      claude) expected_flags=(-p --permission-mode plan) ;;
      antigravity) expected_flags=(--mode plan) ;;
      opencode) expected_flags=(run --agent plan --dir "$snapshot") ;;
    esac
    if [ "$#" -gt 0 ]; then
      expected_flags+=("$model_flag" "$2")
    fi
    if [ "$tool" = antigravity ]; then
      expected_flags+=(-p)
    fi
    printf '%s\n' "$executable" "${expected_flags[@]}" | cmp - "$HOME/args" &&
      grep -Fq 'VERDICT: approve' "$HOME/prompt" || return 1
  done
}

models() {
  flags --model 'provider/model name'
}

opencode_private() {
  local snapshot policy
  plan_patch &&
    HELP_MODE=private RESPONSE=plan review 0 --with opencode --base "$base" --patch "$HOME/patch" --model 'provider/model#variant' &&
    read -r snapshot < "$HOME/cwd" && [[ "$snapshot" = "$TMPDIR"/kit-review.*/snapshot ]] &&
    printf '%s\n' opencode run --agent plan --standalone --archived --model 'provider/model#variant' | cmp - "$HOME/args" &&
    policy=$(tr -d '[:space:]' < "$HOME/policy") &&
    [ "$policy" = '{"policies":[{"action":"tool.use","resource":"*","effect":"deny"},{"action":"tool.use","resource":"read:*","effect":"allow"}]}' ]
}

opencode_refusal() {
  HELP_MODE=unsafe run_head 1 opencode && grep -Fq 'missing --agent' "$HOME/errors" &&
    HELP_MODE=unknown run_head 1 opencode && grep -Fq 'neither --dir nor --standalone' "$HOME/errors" &&
    HELP_MODE=private OPENCODE_CONFIG_CONTENT='{}' run_head 1 opencode && grep -Fq OPENCODE_CONFIG_CONTENT "$HOME/errors" &&
    HELP_MODE=private run_head 1 opencode --model --auto && [ ! -e "$HOME/calls" ]
}

# Reads base and head.
head_tree() {
  RESPONSE=inspect run_head 0 codex && printf 'head\n' | cmp - "$HOME/tree/tracked" &&
    [ -f "$HOME/tree/added" ] && [ ! -e "$HOME/tree/.git" ] &&
    [ ! -e "$HOME/tree/untracked" ] && [ ! -e "$HOME/tree/ignored" ] &&
    git diff --binary "$base" "$head" | cmp - "$HOME/diff"
}

# Reads base and head.
patch_tree() {
  printf 'binary\0bytes' > binary &&
    git read-tree "$head" && git update-index --add binary &&
    git diff --cached --binary "$base" > "$HOME/input patch" || return 1
  RESPONSE=inspect review 0 --with codex --base "$base" --patch "$HOME/input patch" &&
    cmp "$HOME/input patch" "$HOME/diff" && cmp binary "$HOME/tree/binary" &&
    printf 'new\n' | cmp - "$HOME/tree/added" && printf 'head\n' | cmp - "$HOME/tree/tracked" &&
    [ ! -e "$HOME/tree/.git" ]
}

unchanged() {
  local before after
  before=$(checksum .) && cp .git/index "$HOME/index" &&
    RESPONSE='write' run_head 0 codex && cmp .git/index "$HOME/index" &&
    after=$(checksum .) && [ "$before" = "$after" ]
}

verdicts() {
  run_head 0 codex && grep -Fxq 'VERDICT: approve' "$HOME/output" &&
    RESPONSE=changes-needed run_head 3 codex && grep -Fxq 'VERDICT: changes-needed' "$HOME/output"
}

invalid_reviews() {
  local response
  for response in missing failed empty; do
    RESPONSE=$response run_head 1 codex &&
      awk 'END {exit NR != 2}' "$HOME/errors" &&
      grep -Ei 'verdict|failed|empty' "$HOME/errors" > /dev/null &&
      ! grep -Fq 'Minimal fix:' "$HOME/errors" || return 1
  done
}

stopped() {
  local reviewer child attempts=0
  read -r reviewer child < "$HOME/pids" || return 1
  until process_stopped "$reviewer" && process_stopped "$child"; do
    attempts=$((attempts + 1))
    [ "$attempts" -lt 30 ] && sleep 0.05 || return 1
  done
}

process_list() {
  local group_id reviewer=0 child=0
  group_id=$(ps -p "$test_pid" -o pgid=) || return 1
  if [ -s "$HOME/pids" ]; then
    read -r reviewer child < "$HOME/pids" || return 1
  fi
  ps -A -o pid=,pgid=,stat=,comm= |
    awk -v group="$group_id" -v reviewer="$reviewer" -v child="$child" '
      $2 == group + 0 || $2 == reviewer || $1 == reviewer || $1 == child'
}

deadline() {
  local started review_status=unavailable elapsed command_start command_exit timeout_at=unavailable
  export test_pid=$$
  declare -f process_list > "$HOME/processes" || return 1
  process_list > "$HOME/before" 2>&1 || :
  cat >> "$HOME/observe" << 'SH' || return 1
unset BASH_ENV
printf() {
  builtin printf "$@" || return 1
  if [[ "$1" = review-cli:* && "${2:-}" = timeout,* ]]; then
    date +%s > "$HOME/timeout-at"
  fi
}
SH
  command_start=$(date +%s) || return 1
  started=$SECONDS
  BASH_ENV="$HOME/observe" RESPONSE='sleep' run_head 1 codex --timeout "$timeout_seconds" || :
  elapsed=$((SECONDS - started))
  command_exit=$(date +%s) || return 1
  if [ -s "$HOME/timeout-at" ]; then
    timeout_at=$(< "$HOME/timeout-at")
  fi
  if within_tool_timeout "$elapsed" && [ "$review_status" = 1 ] &&
    grep -Eiq 'timeout|timed out' "$HOME/errors" && stopped && clean; then
    return 0
  fi
  process_list > "$HOME/after" 2>&1 || :
  failure_context "$review_status" 1 review "$HOME/errors"
  {
    printf 'command start=%s timeout line=%s command exit=%s elapsed=%ss\n' "$command_start" "$timeout_at" "$command_exit" "$elapsed"
    if [ -s "$HOME/pids" ]; then
      printf 'reviewer and child PIDs: %s\n' "$(< "$HOME/pids")"
    fi
    printf 'before timeout (PID PGID STAT COMMAND):\n'
    cat "$HOME/before" || :
    printf 'after timeout (PID PGID STAT COMMAND):\n'
    cat "$HOME/after" || :
  } >&2
  return 1
}

alarm_before_wait() {
  cat > "$HOME/observe" << 'SH' || return 1
wait() {
  unset -f wait
  # Let the timer finish killing the group before entering the builtin.
  while kill -0 "$timer" 2> /dev/null; do
    [ "$SECONDS" -lt 5 ] && sleep 0.01 || exit 1
  done
  [ "$(< "$workspace/status")" = ALRM ] && : > "$HOME/alarm" || exit 1
  builtin wait "$@"
}
SH
  deadline && [ -e "$HOME/alarm" ]
}

clean() {
  local leftovers
  leftovers=$(ls -A "$TMPDIR") && [ -z "$leftovers" ]
}

# Reads cli, base and head.
interrupt_review() {
  local wrapper attempts=0 status
  local -a interrupt_launch
  interrupt_command "$1" || return 0
  # Allow background kit to receive INT and QUIT.
  set -m
  {
    RESPONSE='sleep' "${interrupt_launch[@]}" review-cli --with codex --base "$base" --head "$head" --timeout 5 &
    wrapper=$!
  } > "$HOME/output" 2> "$HOME/errors" || return 1
  set +m
  while [ ! -s "$HOME/pids" ] && [ "$attempts" -lt 50 ]; do
    attempts=$((attempts + 1))
    sleep 0.05 || return 1
  done
  kill -"$1" "$wrapper" || return 1
  wait "$wrapper"
  status=$?
  [ "$status" -eq "$2" ] && stopped && clean && rm "$HOME/pids"
}

cleanup_paths() {
  run_head 0 codex && clean && RESPONSE=failed run_head 1 codex && clean &&
    interrupt_review INT 130 && interrupt_review QUIT 131 && interrupt_review TERM 143 || return 1
  interrupt_review HUP 129 && [ ! -e "$HOME/pids" ]
}

save_review() {
  run_head 0 codex --out "$HOME/saved review" && cmp "$HOME/output" "$HOME/saved review" &&
    rm "$HOME/calls" && run_head 1 codex --out "$HOME/missing/file" &&
    chmod 444 tracked && run_head 1 codex --out tracked && [ ! -e "$HOME/calls" ]
}

rejected() {
  local reason=$1
  shift
  review 1 --with codex "$@" && [ ! -e "$HOME/calls" ] && grep -Fiq "$reason" "$HOME/errors"
}

# Reads base and head.
bad_inputs() {
  local executable location
  git diff --binary "$base" "$head" > "$HOME/patch" &&
    rejected commit --base "$base" --head "$head:tracked" &&
    rejected ancestor --base "$head" --head "$base" &&
    rejected patch --base "$head" --patch "$HOME/patch" &&
    rejected criteria --base "$base" --head "$head" --criteria absent || return 1
  mkdir "$HOME/limited" || return 1
  for executable in bash git readlink grep; do
    location=$(type -P "$executable") && ln -s "$location" "$HOME/limited/$executable" || return 1
  done
  PATH="$HOME/limited" rejected codex --base "$base" --head "$head"
}

prompt() {
  local tool
  printf '%140000s\n%s\n' '' 'Check the approved decision.' > "$HOME/criteria" || return 1
  for tool in codex claude antigravity opencode; do
    RESPONSE=inspect run_head 0 "$tool" --criteria "$HOME/criteria" &&
      grep -Fxq 'Check the approved decision.' "$HOME/prompt" &&
      grep -Fxq '[severity: blocker|major|minor|nit] path/to/file.ts:123' "$HOME/prompt" &&
      grep -Fq 'Do not invent test results' "$HOME/prompt" &&
      grep -Fq 'VERDICT: changes-needed' "$HOME/prompt" &&
      ! grep -Fq 'diff --git' "$HOME/prompt" && ! grep -Fq 'approved decision' "$HOME/errors" &&
      ! grep -Fq 'approved decision' "$HOME/output" && rm -r "$HOME/tree" || return 1
    if [ -f "$HOME/argument" ]; then
      ! grep -Fq 'approved decision' "$HOME/argument" || return 1
    fi
  done
}

# Reads cli, base and head.
spaces() {
  mkdir nested && cd nested && LC_ALL=POSIX CDPATH=. run_head 0 opencode &&
    printf 'POSIX\nunset\n' | cmp - "$HOME/environment"
}

# Reads cli, base and head.
usage() {
  "$BASH" "$cli" help > "$HOME/output" && grep -Fq 'review-cli' "$HOME/output" &&
    review 2 --base "$base" --head "$head" &&
    run_head 2 codex --patch absent && review 2 --with codex --base "$base" &&
    run_head 2 other && run_head 2 codex --timeout 0 && [ ! -e "$HOME/calls" ]
}

diagnostics() {
  local response
  printf 'x\n' > criteria || return 1
  for response in failed empty missing; do
    DIAGNOSTICS=yes RESPONSE=$response run_head 1 codex --criteria criteria &&
      awk 'NR == 2 && !/failed|empty|missing verdict/ {invalid = 1}
        NR > 2 && NR < 22 && $0 != "codex: detail " (NR - 1) {invalid = 1}
        END {exit invalid || NR != 22 || $0 != "codex: FATAL: model not found xyz"}' "$HOME/errors" || return 1
  done
  printf 'Confidential criteria\n' > criteria &&
    RESPONSE=echo_prompt run_head 1 antigravity --criteria criteria &&
    grep -Fxq 'antigravity: debug: Confidential criteria' "$HOME/errors" && [ ! -s "$HOME/output" ]
}

stderr_endings() {
  RESPONSE=endings run_head 1 codex &&
    grep -Fxq 'codex: FATAL: model not found:' "$HOME/errors" &&
    grep -Fxq 'codex: trailing spaces   ' "$HOME/errors"
}

large_stderr() {
  local started=$SECONDS
  RESPONSE=large_stderr run_head 1 codex && within_budget "$((SECONDS - started))" "$grace_ms" &&
    awk 'NR > 2 && $0 != sprintf("codex: %01023d", 5100 + NR - 2) {invalid = 1}
      END {exit invalid || NR != 22}' "$HOME/errors"
}

private_prompt() {
  local tool
  for tool in codex claude antigravity opencode; do
    run_head 0 "$tool" && grep -Fq 'Minimal fix:' "$HOME/prompt" &&
      ! grep -Fq 'Minimal fix:' "$HOME/args" || return 1
    if [ -f "$HOME/argument" ]; then
      awk 'END {exit NR != 1 || length > 200}' "$HOME/argument" &&
        grep -Fq '/prompt' "$HOME/argument" || return 1
    fi
  done
}

# Reads and updates head in the disposable repository.
snapshot_attributes() {
  git fast-import --quiet << HISTORY || return 1
commit refs/heads/change
committer Kit <kit@example.invalid> 1000000020 +0000
data 5
attrs
from $head
M 100644 inline .gitattributes
data <<END
secret.txt export-ignore
version export-subst
END
M 100644 inline secret.txt
data 4
keep
M 100644 inline version
data <<END
\$Format:%H\$
END
M 160000 $head nested/module

HISTORY
  # Check the unexpanded Git archive placeholder.
  # shellcheck disable=SC2016
  head=$(git rev-parse change) && RESPONSE=inspect run_head 0 codex &&
    printf keep | cmp - "$HOME/tree/secret.txt" &&
    printf '%s\n' '$Format:%H$' | cmp - "$HOME/tree/version" &&
    grep -Fxq 'Submodule nested/module: not included' "$HOME/prompt"
}

relative_paths() {
  ln -s "$TMPDIR" reltmp && mkdir notes &&
    CDPATH=. TMPDIR=reltmp run_head 0 codex --out notes/review &&
    cmp "$HOME/output" notes/review && grep -Fxq unset "$HOME/environment"
}

leading_hyphens() {
  flags --model '-weird model *' && printf 'Check errors\n' > ./-criteria &&
    run_head 0 codex --criteria -criteria --out -review &&
    grep -Fxq 'Check errors' "$HOME/prompt" && cmp "$HOME/output" ./-review
}

local_destination() {
  mkdir notes && run_head 0 codex --out notes/review &&
    cmp "$HOME/output" notes/review && run_head 0 codex --out tracked &&
    cmp "$HOME/output" tracked
}

ignored_hangup() (
  trap '' HUP
  cleanup_paths
)

# Reads base and head.
plan_patch() {
  git read-tree "$head" && touch .kit-review && git update-index --add .kit-review &&
    git diff --cached --binary "$base" > "$HOME/patch"
}

plan_files() {
  local tool
  plan_patch || return 1
  for tool in antigravity opencode; do
    RESPONSE=plan review 0 --with "$tool" --base "$base" --patch "$HOME/patch" || return 1
  done
}

assignments() {
  run_head 0 codex && grep -Fq 'Assignment not provided' "$HOME/prompt" &&
    run_head 0 antigravity --author 'Family A' --reviewer 'Family B' &&
    grep -Fxq 'Author: Family A' "$HOME/prompt" && grep -Fxq 'Reviewer: Family B' "$HOME/prompt" &&
    ! grep -Fq 'Family' "$HOME/argument" &&
    run_head 0 claude --reviewer 'Family C' && grep -Fxq 'Author: not provided' "$HOME/prompt" &&
    grep -Fxq 'Reviewer: Family C' "$HOME/prompt"
}

# Reads root and runs the path check only in a disposable copy.
compiler_paths() (
  local flag
  mkdir checks && cd checks && copy_checker && cp -R "$root/skills" "$root/rules" . &&
    git init -q && printf '%s\n' 'docs/home/page.md and prose about home folders' > sample &&
    git add -A && "$BASH" scripts/check.sh > "$HOME/checks" || exit 1
  for flag in '-I/home' '-L/Users' '-isystem/home'; do
    printf '%s/alex/include\n' "$flag" > sample || exit 1
    "$BASH" scripts/check.sh > "$HOME/checks"
    [ "$?" = 1 ] && grep -Fq 'FAIL  machine paths' "$HOME/checks" || exit 1
  done
)

review_notice() {
  printf 'Check errors\n' > decisions.md && run_head 0 codex &&
    printf '%s\n' 'review-cli: sending the diff, snapshot and review rules to the provider via codex' | cmp - "$HOME/errors" &&
    run_head 0 codex --criteria decisions.md &&
    printf '%s\n' 'review-cli: sending the diff, snapshot, review rules and criteria file decisions.md to the provider via codex' |
    cmp - "$HOME/errors"
}

cleanup_failure() {
  cat > "$HOME/tools/rm" << 'SH' || return 1
#!/usr/bin/env bash
if [[ "$2" = "$TMPDIR"/kit-review.* && "$2" != */git ]]; then
  exit 1
fi
exec /bin/rm "$@"
SH
  chmod +x "$HOME/tools/rm" && run_head 1 codex &&
    grep -Fq "remove the temporary folder at $TMPDIR/kit-review." "$HOME/errors" &&
    /bin/rm -rf "$TMPDIR"/kit-review.*
}

check flags 'read-only flags and snapshot cwd' quick
check opencode_private 'OpenCode private review reads the snapshot with only read permission' quick
check opencode_refusal 'OpenCode refuses unsafe or unknown review modes before launch'
check models 'model flag per tool'
check head_tree 'only committed files and binary diff'
check patch_tree 'patch with new and binary files'
check unchanged 'checkout and index unchanged after writes'
check verdicts 'approve and changes-needed'
check invalid_reviews 'missing verdict, failure and empty output'
check deadline 'timeout stops reviewer and child'
check cleanup_paths 'cleanup on success, failure and signal'
check save_review 'identical output and unwritable destination'
check bad_inputs 'invalid inputs stop before launch'
check prompt 'criteria, rules, format and diff path'
check spaces 'paths with spaces and inherited environment'
check usage 'wrong usage exits 2'
check diagnostics 'last 20 stderr lines on each reviewer error'
check stderr_endings 'stderr preserves trailing colons and spaces'
check large_stderr 'last 20 lines of 5 MiB stderr in under 5 seconds'
check private_prompt 'no prompt in arguments without criteria'
check snapshot_attributes 'export attributes and submodule notice'
check relative_paths 'relative TMPDIR and output with CDPATH'
check leading_hyphens 'option values starting with a hyphen'
check local_destination 'write reviews inside the repository'
check ignored_hangup 'interrupt cleanup with inherited ignored HUP'
check plan_files 'plan mode reads local files without commands or collisions'
check assignments 'optional author and reviewer in prompt only'
check compiler_paths 'machine paths attached to compiler flags'
check review_notice 'one notice names review rules and optional criteria file'
check cleanup_failure 'failed cleanup reports the temporary folder'
check alarm_before_wait 'timeout delivered just before wait stops reviewer and child'
[ "$failures" -eq 0 ]
