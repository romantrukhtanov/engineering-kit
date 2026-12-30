#!/usr/bin/env bash
set -uo pipefail

test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
export HOME="$sandbox/home"
export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
export CLAUDE_CONFIG_DIR="$HOME/.claude" CODEX_HOME="$HOME/.codex" GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
mkdir "$HOME" || exit 1
cd "$HOME" || exit 1

# Reads case_number and failures, checks the exact return code.
# All unit cases run in quick mode.
expect() {
  local description=$1 expected_status=$2 status=0
  shift 2
  case_number=$((case_number + 1))
  time_case "$description" "$@" || status=$?
  if [ "$status" = "$expected_status" ]; then
    printf 'ok %02d %s\n' "$case_number" "$description"
  else
    printf 'FAIL %02d %s (expected %s, got %s)\n' "$case_number" "$description" "$expected_status" "$status"
    failures=$((failures + 1))
  fi
}

# Reads root and sandbox, leaves the kit functions in this shell.
source_kit() {
  local original_mask original_options=$- listing resolved_script
  local CDPATH=sentinel LC_ALL=POSIX
  original_mask=$(umask) && trap -p > "$sandbox/traps" || return 1
  . "$root/bin/kit" || return 1
  resolved_script=$(resolve_file "$root/bin/kit") && [ "$resolved_script" = "$root/bin/kit" ] || return 1
  listing=$(ls -A "$HOME") && [ -z "$listing" ] && [ "$PWD" = "$HOME" ] &&
    [ "$original_mask" = "$(umask)" ] && [ "$original_options" = "$-" ] &&
    [ "${CDPATH:-}" = sentinel ] && [ "$LC_ALL" = POSIX ] &&
    trap -p > "$sandbox/current" && cmp "$sandbox/current" "$sandbox/traps" && declare -F main > /dev/null
}

expect 'sourcing kit preserves the caller and leaves HOME empty' 0 source_kit
. "$root/lib/version.sh" || exit 1
. "$root/lib/update.sh" || exit 1
. "$root/lib/common.sh" || exit 1
. "$root/lib/hosts.sh" || exit 1

expect 'zero release' 0 valid_release v0.0.0
expect 'multi-digit release' 0 valid_release v10.22.333
expect 'missing prefix' 1 valid_release 1.2.3
expect 'missing component' 1 valid_release v1.2
expect 'leading zero' 1 valid_release v1.02.3
expect 'prerelease suffix' 1 valid_release v1.2.3-rc
expect 'equal releases' 1 higher_release v1.2.3 v1.2.3
expect 'major takes precedence' 0 higher_release v2.0.0 v1.99.99
expect 'minor compares numerically' 0 higher_release v1.10.0 v1.9.9
expect 'older patch' 1 higher_release v1.2.5 v1.2.6
expect 'patch beyond integer range' 0 higher_release v1.0.10000000000000000000 v1.0.9999999999999999999

public_address() {
  local remote_url=$1 public_url url_credentials
  split_remote_url && [ "$public_url" = "$2" ] && [ "$url_credentials" = "${3:-}" ]
}

expect 'local path' 0 public_address 'repo with spaces' 'repo with spaces'
expect 'scp syntax' 0 public_address git@host:repo git@host:repo
expect 'query and fragment' 0 public_address 'https://host/repo?query#part' https://host/repo
expect 'credentials with raw at sign' 0 public_address 'https://user:a@b@host/repo' https://host/repo 'user:a@b@'
expect 'fragment in credentials' 0 public_address 'https://user:a#b@host/x#part' https://host/x 'user:a#b@'

# Reads start and end, checks the exact bytes used for replacement and removal.
edit_block() {
  local original=$1 before='' block='' after='' expected
  split_block && expected_block new && [ "$before$after" = "$2" ] &&
    [ "$before$expected$after" = "$3" ] && [ "$before$block$after" = "$original" ]
}

damaged_block() {
  local original=$1 before='' block='' after=''
  split_block
}

old_block="$start"$'\nold\n'"$end"$'\n'
new_block="$start"$'\nnew\n'"$end"$'\n'
expect 'empty rules file' 0 edit_block '' '' "$new_block"
expect 'replace between user lines' 0 edit_block $'a\n'"${old_block}b" $'a\nb' $'a\n'"${new_block}b"
expect 'preserve CRLF' 0 edit_block "${old_block//$'\n'/$'\r\n'}" '' "${new_block//$'\n'/$'\r\n'}"
expect 'missing final newline' 0 edit_block "${old_block%$'\n'}" '' "$new_block"
expect 'unclosed block' 1 damaged_block "$start"
expect 'unexpected end' 1 damaged_block "$end"
expect 'duplicate block' 1 damaged_block "$old_block$old_block"

host_config() {
  local host_folder=$HOME executable='' config='' skills_dir='' UNIT_DIR="${2:-}"
  printf '%s\n' "$1" > "$host_folder/host.conf" || return 2
  read_host_config || return 1
  [ "$executable" = tool ] && [ "$config" = "$UNIT_DIR" ] && [ "$skills_dir" = "${3:-}" ] || return 2
}

settings=$'program=tool\ndata_env=UNIT_DIR\ndefault_dir=.tool\nskills_dir='
expect 'program and comment with CRLF' 0 host_config $'# sample\r\nprogram=tool\r'
expect 'configured skills folder' 0 host_config "${settings}plugins" "$HOME/custom" plugins
expect 'duplicate program' 1 host_config $'program=tool\nprogram=other'
expect 'incomplete settings' 1 host_config $'program=tool\ndata_env=UNIT_DIR'
expect 'parent traversal' 1 host_config "${settings}../plugins"
expect 'unknown property' 1 host_config $'program=tool\nunknown=1'
. "$root/lib/lock.sh" || exit 1
identify_host || exit 1
lock="$HOME/lock"
true &
dead_pid=$!
wait "$dead_pid" || exit 1

denied_signal() (
  kill() {
    printf 'Operation not permitted\n' >&2
    return 1
  }
  process_gone "$dead_pid"
)

expect 'dead pid is gone' 0 process_gone "$dead_pid"
expect 'live pid is present' 1 process_gone "$$"
expect 'permission denied is not absence' 1 denied_signal
printf 'garbage\n' > "$lock" || exit 1
expect 'fresh lock is within grace period' 1 past_grace_period "$lock"
expect 'fresh garbage is protected' 1 stale_lock "$lock"
touch -t 202001010101 "$lock" || exit 1
expect 'old lock is beyond grace period' 0 past_grace_period "$lock"
expect 'old garbage is stale' 1 stale_lock "$lock"
printf '%s\n' "$dead_pid" > "$lock" || exit 1
expect 'unlabelled dead pid stays protected' 1 stale_lock "$lock"
printf '%s remote.example\n' "$dead_pid" > "$lock" && touch -t 202001010101 "$lock" || exit 1
expect 'dead local pid on a foreign host is protected' 1 stale_lock "$lock"
printf '%s %s\n' "$dead_pid" "$host_label" > "$lock" || exit 1
expect 'dead local owner is stale' 0 stale_lock "$lock"
ln "$lock" "$lock.recover.$$" && ln "$lock" "$lock.recover.$dead_pid" || exit 1
expect 'own and dead claims do not block' 1 other_claim "$lock"
ln "$lock" "$lock.recover.remote.example.123.$dead_pid" || exit 1
expect 'foreign claim is protected even if its pid is dead here' 0 other_claim "$lock"
rm "$lock.recover.remote.example.123.$dead_pid" || exit 1
ln "$lock" "$lock.recover.$PPID" || exit 1
expect 'other live claim blocks recovery' 0 other_claim "$lock"
serial_failures() {
  local test_path mode status
  mkdir -p scripts tests && cp "$root/scripts/test.sh" scripts/ || return 1
  for test_path in "$root"/tests/*.sh; do
    # shellcheck disable=SC2016
    printf 'printf "%%s\\n" "$0"\n' > "tests/${test_path##*/}" || return 1
  done
  printf 'exit 7\n' >> tests/install.sh && printf 'exit 3\n' >> tests/review.sh || return 1
  for mode in parallel serial single; do
    case "$mode" in
      parallel) set -- --jobs 2 ;;
      serial) set -- --serial ;;
      single) set -- --jobs 1 ;;
    esac
    status=0
    "$BASH" scripts/test.sh "$@" > "$mode" 2>&1 || status=$?
    [ "$status" = 1 ] && grep -Fxq 'FAIL tests/install.sh (exit 7)' "$mode" &&
      grep -Fxq 'FAIL tests/review.sh (exit 3)' "$mode" && grep -Fxq tests/unit.sh "$mode" &&
      cmp parallel "$mode" || return 1
  done
}

hook_index() {
  local sentinel="$HOME/hook-index"
  printf 'sentinel\n' > "$sentinel" || return 1
  # shellcheck disable=SC2016
  GIT_INDEX_FILE="$sentinel" "$BASH" -c '
    test_folder=$1
    . "$test_folder/helpers.bash" && git init -q && touch probe && git add -A
  ' bash "$root/tests" && printf 'sentinel\n' | cmp - "$sentinel"
}

skip_signal() (
  # shellcheck disable=SC2329
  run_case() (
    trap '' INT
    PATH=/nonexistent interrupt_command INT || return 0
  )
  case_number=0
  check ignored 'ignored signal' quick > "$sandbox/skip"
  [ "$(cat "$sandbox/skip")" = 'skip 01 INT (inherited ignored INT and perl unavailable)' ] && [ "$failures" = 0 ]
)

unmarked_failure() (
  # shellcheck disable=SC2329
  run_case() (
    exit 77
  )
  case_number=0
  check unexpected 'unexpected status' quick > "$sandbox/unmarked"
  [ "$(cat "$sandbox/unmarked")" = 'FAIL 01 unexpected status' ] && [ "$failures" = 1 ]
)

expect 'unmarked exit 77 fails' 0 unmarked_failure
expect 'ignored signal reports only skip' 0 skip_signal
expect 'hook index stays untouched' 0 hook_index
expect 'serial failures match parallel reports and file order' 0 serial_failures
task_directory() (
  local first_path second_path alias_path
  mkdir -p "$HOME/one/my app/src" "$HOME/two/my app" &&
    git init -q "$HOME/one/my app" && cd "$HOME/one/my app/src" &&
    first_path=$("$cli" task-dir feature-1) && [ -d "$first_path" ] &&
    [[ "$first_path" = "$HOME/.kit/projects/my app-"????????????????/tasks/feature-1 ]] &&
    [ ! -e ../.kit ] && [ ! -e .kit ] &&
    ln -s "$HOME/one/my app" "$HOME/alias" &&
    alias_path=$("$cli" task-dir feature-1 "$HOME/alias") && [ "$first_path" = "$alias_path" ] &&
    second_path=$("$cli" task-dir feature-1 "$HOME/two/my app") &&
    [ -d "$second_path" ] && [ "$first_path" != "$second_path" ] &&
    ! "$cli" task-dir invalid / > "$log" 2>&1 && grep -q "task-dir:" "$log" &&
    ! HOME=relative "$cli" task-dir invalid > "$log" 2>&1 &&
    ! "$cli" task-dir ../escape > "$log" 2>&1 &&
    ! "$cli" task-dir .. > "$log" 2>&1 &&
    ln -s "$HOME" "${first_path%/*}/linked" &&
    ! "$cli" task-dir linked > "$log" 2>&1 && grep -Fq "${first_path%/*}/linked" "$log"
)

expect 'task folders use physical roots, isolate names and reject links' 0 task_directory
[ "$failures" = 0 ]
