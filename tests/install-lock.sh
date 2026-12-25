#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/install-common.bash" || exit 1
measure_load || exit 1

lock_probe() {
  export BASH_ENV="$HOME/lock-probe.sh"
  cat > "$BASH_ENV" << 'SH'
unset BASH_ENV
if [ "$probe_mode" = stress ]; then
  : > "$HOME/ready.$$" || exit 1
  while [ ! -e "$HOME/start" ]; do
    [ "$SECONDS" -lt 30 ] || exit 1
    sleep 0.01 || exit 1
  done
fi

trace_lock() {
  builtin printf 'pid %s lock %s\n' "$$" "$1" >> "$HOME/trace"
}

# Observe the first target lookup after acquisition, before any target changes.
type() {
  if [ "$2" = claude ]; then
    trace_lock taken
    [[ $- != *C* ]] && [ -f "$lock" ] && [ "$(< "$lock")" = "$$ $lock_host" ] || exit 1
    if ! ln "$lock" "$HOME/inside"; then
      trace_lock overlap
      exit 1
    fi
    case "$probe_mode" in
      install)
        while [ ! -e "$HOME/contended" ] && [ "$SECONDS" -lt 30 ]; do
          sleep 0.05 || exit 1
        done
        [ -e "$HOME/contended" ] || exit 1
        ;;
      stress) sleep 0.05 || exit 1 ;;
    esac
  fi
  builtin type "$@"
}

printf() {
  builtin printf "$@" || return 1
  if [[ "$1" = 'Waiting for another kit command:'* ]]; then
    trace_lock refused
    : > "$HOME/contended"
  fi
}

rm() {
  if [ "${2:-}" = "$lock" ]; then
    [ "$HOME/inside" -ef "$lock" ] && command rm -f "$HOME/inside" || exit 1
    trace_lock released
  fi
  command rm "$@"
}
SH
}

concurrent() {
  local checkout="$sandbox/parallel-$case_number" first_pid second_pid failed=0 skill notices
  copy_checkout "$checkout" || return 1
  cli="$checkout/bin/kit"
  cd "$checkout" && lock_probe || return 1
  probe_mode=install PATH="$tool_path" "$BASH" "$cli" install --target all > first.log 2>&1 &
  first_pid=$!
  probe_mode=install PATH="$tool_path" "$BASH" "$cli" install --target all > second.log 2>&1 &
  second_pid=$!
  wait "$first_pid" || failed=1
  wait "$second_pid" || failed=1
  unset BASH_ENV
  diff -r "$root/skills" "$checkout/skills" || return 1
  notices=$(grep -hF 'Waiting for another kit command' first.log second.log)
  if [ "$failed" != 0 ] || [ "$notices" != "Waiting for another kit command: $state/lock" ]; then
    cat first.log second.log >&2
    return 1
  fi
  [ ! -e "$state/lock" ] || return 1
  kit 0 uninstall || return 1
  for skill in "$checkout"/skills/kit-*; do
    [ ! -L "$CLAUDE_CONFIG_DIR/skills/${skill##*/}" ] &&
      [ ! -L "$HOME/.agents/skills/${skill##*/}" ] &&
      [ ! -L "$opencode/skills/${skill##*/}" ] &&
      [ ! -e "$copies/${skill##*/}" ] || return 1
  done
  [ ! -s "$state/owned.tsv" ] && [ ! -e "$claude" ] && [ ! -e "$codex" ] &&
    [ ! -e "$gemini" ] && [ ! -e "$json" ]
}

blocked_install() {
  local wait_seconds=$1 started=$SECONDS elapsed
  KIT_LOCK_WAIT_SECONDS=$wait_seconds kit 1 install --target claude || return 1
  elapsed=$((SECONDS - started))
  # The lock checks its deadline between 100 ms sleeps.
  [ "$elapsed" -ge "$wait_seconds" ] && within_budget "$elapsed" "$((wait_seconds * 1000 + 100))"
}

lock_cleanup() {
  mkdir -p "$state/lock" || return 1
  blocked_install 1 &&
    reported "Cannot acquire lock $state/lock: cannot read owner, delete the file when no kit command is running" &&
    [ -d "$state/lock" ] && [ ! -e "$claude" ] || return 1
  KIT_LOCK_WAIT_SECONDS=0 kit 1 doctor --target claude && reported 'cannot read owner' &&
    rmdir "$state/lock" "$state" "$XDG_STATE_HOME" "$HOME/.local" || return 1
  # Interrupt after the PID write, before the holder installs its EXIT trap.
  local -a interrupt_launch kit_launch
  interrupt_command TERM || return 0
  kit_launch=("${interrupt_launch[@]}")
  cat > interrupt.sh << 'SH' || return 1
ln() {
  command ln "$@" || return 1
  if [ "${3:-}" = "$lock" ] && [ -f "$lock" ]; then
    kill -TERM "$$"
  fi
}
SH
  BASH_ENV="$sandbox/interrupt.sh" kit 143 install --target claude &&
    [ ! -e "$HOME/.local" ] && [ ! -e "$claude" ]
}

lock_timeout() {
  local before after command_name=
  mkdir -p "$state" && printf '%s\n' "$$" > "$state/lock" || return 1
  printf 'user rules\n' > "$claude" || return 1
  before=$(checksum) || return 1
  blocked_install 2 || return 1
  if command_name=$(ps -p "$$" -o comm= 2> /dev/null) && [ -n "$command_name" ]; then
    command_name=" (${command_name##*/})"
  else
    command_name=
  fi
  printf 'Waiting for another kit command: %s\nCannot acquire lock %s: held by process %s%s, wait or delete the file when no kit command is running\n' \
    "$state/lock" "$state/lock" "$$" "$command_name" | cmp - "$log" || return 1
  after=$(checksum) || return 1
  [ -f "$state/lock" ] && [ "$before" = "$after" ]
}

subshell_lock() {
  # Force the holder's EXIT handler to run in a child, even on shells that reset traps.
  cat > probe.sh << 'SH'
ln() {
  if [ "$1" = -n ] || [ -e probed ]; then
    command ln "$@"
    return $?
  fi
  [ -s "$CLAUDE_CONFIG_DIR/CLAUDE.md" ] && [ -f "$lock" ] || return 1
  (trap release_lock EXIT; exit 0) || return 1
  [ -f "$lock" ] && command ln "$@" || return 1
  (trap release_lock EXIT; exit 0) || return 1
  [ -L "$3" ] && [ -f "$lock" ] && : > probed
}
SH
  BASH_ENV="$sandbox/probe.sh" kit 0 install --target claude &&
    [ -e probed ] && [ ! -e "$state/lock" ]
}

serialized_skills() {
  local holder=first.log waiter=second.log
  concurrent || return 1
  if grep -Fq 'Waiting for another kit command' first.log; then
    holder=second.log
    waiter=first.log
  fi
  grep -F '/skills/kit-' "$holder" > installed || return 1
  grep -F '/skills/kit-' "$waiter" > unchanged || return 1
  if grep -Ev '^[a-z]+: installed (link|copy) ' installed ||
    grep -Ev '^[a-z]+: unchanged ' unchanged; then
    return 1
  fi
  sed -E 's/: installed (link|copy) /: unchanged /' installed | diff - unchanged
}

lock_workers() {
  local count=$1 action=$2
  local worker failed=0 deadline
  local -a worker_pids ready_files
  lock_probe || return 1
  # Start all contenders together once every shell has reached the barrier.
  for ((worker = 1; worker <= count; worker++)); do
    probe_mode=stress PATH="$tool_path" "$BASH" "$cli" "$action" --target claude > "$HOME/worker.$worker" 2>&1 &
    worker_pids[worker]=$!
  done
  deadline=$((SECONDS + 30))
  while [ "$SECONDS" -lt "$deadline" ]; do
    ready_files=("$HOME"/ready.*)
    if [ "${#ready_files[@]}" = "$count" ]; then
      break
    fi
    sleep 0.01 || return 1
  done
  [ "${#ready_files[@]}" = "$count" ] || failed=1
  : > "$HOME/start" || failed=1
  for worker in "${!worker_pids[@]}"; do
    if ! wait "${worker_pids[worker]}"; then
      failed=1
      cat "$HOME/worker.$worker" >&2 || failed=1
    fi
  done
  [ "$failed" = 0 ] && [ ! -e "$state/lock" ] && [ ! -e "$HOME/inside" ] &&
    [ "$(grep -c 'lock taken' "$HOME/trace")" = "$count" ] &&
    [ "$(grep -c 'lock released' "$HOME/trace")" = "$count" ]
}

state_creation() {
  local create_folder
  cat > "$HOME/create-parent" << 'SH' || return 1
unset BASH_ENV
# Run the other creator after the missing-directory test, before the existence test.
function [ {
  builtin [ "$@" || return $?
  if [[ ${FUNCNAME[1]:-} = writable_parent && $1 = '!' && $2 = -d && $3 = "$create_folder" ]]; then
    mkdir -p "$create_folder" && : > "$HOME/created" || exit 1
  fi
}
SH
  for create_folder in "$HOME/.local" "$XDG_STATE_HOME"; do
    BASH_ENV="$HOME/create-parent" create_folder="$create_folder" kit 0 install --dry-run --target claude &&
      [ -d "$create_folder" ] && rm "$HOME/created" || return 1
  done
  BASH_ENV="$HOME/create-parent" create_folder="$state" kit 0 install --target claude &&
    [ -f "$HOME/created" ] && [ -s "$state/owned.tsv" ] && [ ! -e "$state/lock" ]
}

fresh_stress() {
  local artifact
  local -a skills
  [ ! -e "$HOME/.local" ] && lock_workers 30 install || return 1
  for artifact in "$state"/lock* "$state"/.owner.*; do
    [ ! -e "$artifact" ] && [ ! -L "$artifact" ] || return 1
  done
  skills=("$root"/skills/kit-*)
  awk -v rules="$claude" -v skills="${#skills[@]}" '
    $0 == "claude: updated " rules { updated[FILENAME]++ }
    $0 == "claude: unchanged " rules { unchanged[FILENAME]++ }
    /^claude: installed link .*\/skills\/kit-/ { installed[FILENAME]++ }
    /^claude: unchanged .*\/skills\/kit-/ { kept[FILENAME]++ }
    END {
      for (worker in updated) {
        if (updated[worker] != 1 || installed[worker] != skills || kept[worker]) {
          exit 1
        }
        writers++
      }
      for (worker in unchanged) {
        if (unchanged[worker] != 1 || kept[worker] != skills || installed[worker]) {
          exit 1
        }
        readers++
      }
      exit !(writers == 1 && readers == 29)
    }
  ' "$HOME"/worker.*
}

lock_stress() {
  kit 0 install --target claude && lock_workers 20 doctor
}

stale_stress() {
  local owner notices
  mkdir -p "$state" || return 1
  true &
  owner=$!
  wait "$owner" && printf '%s %s\n' "$owner" "$(uname -n)" > "$state/lock" && lock_workers 10 install || return 1
  unset BASH_ENV
  notices=$(grep -h '^Removed a lock' "$HOME"/worker.*) &&
    [ "$notices" = "Removed a lock left by process $owner that is no longer running" ] &&
    kit 0 doctor --target claude && kit 0 uninstall --target claude &&
    [ ! -s "$state/owned.tsv" ] && [ ! -e "$claude" ] && [ ! -e "$state/lock" ]
}

state_removal() {
  cat > "$HOME/remove-parent" << 'SH' || return 1
unset BASH_ENV
function [ {
  if [[ ${FUNCNAME[1]:-} = writable_parent && $1 = -w && $2 = "$XDG_STATE_HOME/engineering-kit" && ! -e "$HOME/removed" ]]; then
    rmdir "$2" && : > "$HOME/removed" || exit 1
  fi
  builtin [ "$@"
}
SH
  mkdir -p "$state" && BASH_ENV="$HOME/remove-parent" kit 0 install --target claude &&
    [ -f "$HOME/removed" ] && [ -s "$state/owned.tsv" ] && [ ! -e "$state/lock" ]
}

check state_removal 'a parent removed during the writable check is retried'
check concurrent 'concurrent installs preserve ownership and sources'
check lock_cleanup 'stale lock and signal cleanup'
check lock_timeout 'lock timeout leaves the existing lock and HOME unchanged'
check subshell_lock 'subshell exits cannot release the install lock'
check serialized_skills 'waiting install reports only unchanged skills'
check lock_stress '20 concurrent doctors never share the lock'
check stale_stress '10 concurrent installs recover one stale lock exactly once'
check state_creation 'a parent created during the writable check is accepted'
rounds=1
if [ "${KIT_LOCK_STRESS:-}" = 1 ]; then
  rounds=20
fi
for ((round = 1; round <= rounds; round++)); do
  check fresh_stress "30 concurrent installs on a fresh home ($round/$rounds)"
done
[ "$failures" = 0 ]
