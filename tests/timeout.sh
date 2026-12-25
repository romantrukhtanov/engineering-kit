#!/usr/bin/env bash
set -uo pipefail
if [ "${1:-}" = --quick ]; then
  exit 0
fi
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034,SC2154
. "$root/lib/tools.sh" || exit 1

workspace=$sandbox
snapshot=$sandbox
input=/dev/null
action=review-cli
interrupted=0
seconds=spin
arguments=(/bin/sleep 0.4)
TIMEFORMAT='%3R'

# A child interrupted during startup can still have the parent's EXIT trap.
runner=
timer=
(
  trap tool_cleanup EXIT
  exit 0
) && [ -d "$workspace" ] || exit 1
(
  trap cleanup_sandbox EXIT
  exit 0
) && [ -d "$workspace" ] || exit 1

# Race the alarm against entry to the real wait builtin.
set() {
  if [ "$1" = +m ] && [ "$BASH_SUBSHELL" = 0 ]; then
    local spin
    for ((spin = 0; spin < 20; spin++)); do
      :
    done
  fi
  builtin set "$@"
}

sleep() {
  if [ "$1" = ready ]; then
    while [ ! -f "$workspace/ready" ]; do
      [ "$SECONDS" -lt 5 ] || return 1
    done
    return 0
  fi
  if [ "$1" != spin ]; then
    command sleep "$@"
    return $?
  fi
  local spin
  for ((spin = 0; spin < attempt % 20; spin++)); do
    :
  done
}

# Bash 3.2 can deadlock forking tail after a signal during wait.
read_duration() {
  local timing_line
  duration=
  while IFS= read -r timing_line; do
    duration=$timing_line
  done < "$workspace/duration" || return 1
  [[ "$duration" =~ ^[0-9]+[.][0-9]{3}$ ]]
}

report_timing() {
  printf 'attempt=%s status=%s issue=%q duration=%q limit=0.400 raw time output:\n' \
    "$attempt" "$status" "${tool_issue:-}" "$duration" >&2 || return 1
  cat "$workspace/duration" >&2 || return 1
}

runs=${KIT_TIMEOUT_RUNS:-8}
late=0
wrong=0
for ((attempt = 0; attempt < runs; attempt++)); do
  status=0
  { time run_tool; } 2> "$workspace/duration" || status=$?
  if ! read_duration; then
    report_timing || exit 1
    exit 1
  fi
  if ((10#${duration/./} >= 400)); then
    report_timing || exit 1
    late=$((late + 1))
  fi
  if [ "$status" != 1 ] || [ "$tool_issue" != 'timeout, increase --timeout and retry' ]; then
    report_timing || exit 1
    wrong=$((wrong + 1))
  fi
done
printf 'wait race: %s runs, %s full sleeps, %s wrong results\n' "$runs" "$late" "$wrong"
[ "$late" = 0 ] && [ "$wrong" = 0 ] || exit 1

unset -f set
timeout_during_grace() {
  seconds=ready
  SECONDS=0
  local -a interrupt_launch
  interrupt_command TERM -- "$BASH" -c || return 0
  arguments=("${interrupt_launch[@]}" 'trap "echo stopped; exit 0" TERM; touch ready || exit 1; while :; do :; done')
  status=0
  run_tool || status=$?
  [ "$status" = 1 ] && [ "$tool_issue" = 'timeout, increase --timeout and retry' ] &&
    grep -Fxq stopped "$workspace/answer" || exit 1
  printf 'ok timeout wins when TERM exits successfully during grace\n'
}

missing_status() (
  seconds=2
  arguments=(true)
  # shellcheck disable=SC2329,SC2059
  printf() {
    if [ "$1" = '%s\n' ] && [ "$2" = 0 ]; then
      (command sleep 1 && rm -f "$workspace/result") &
      return 1
    fi
    builtin printf "$@"
  }
  ! run_tool && [ "$tool_issue" = 'cannot read tool status, check free space in TMPDIR' ]
)

ignored_alarm() {
  local ignored_status=0
  # shellcheck disable=SC2016
  "$BASH" -c '
    . "$1/lib/tools.sh" || exit 1
    workspace=$2 snapshot=$2 input=/dev/null interrupted=0
    arguments=(/bin/sleep 2)
    seconds=0.02
    ! run_tool && [[ "$tool_issue" = timeout,* ]] || exit 1
    seconds=invalid
    ! run_tool && [[ "$tool_issue" = "cannot start timer,"* ]]
  ' bash "$root" "$workspace" || ignored_status=$?
  return "$ignored_status"
}

missing_status_runs() {
  for ((attempt = 0; attempt < runs; attempt++)); do
    missing_status || failed=1
  done
  [ "$failed" = 0 ] && printf 'ok missing status fails without hanging\n' || failed=1
}

ignored_alarm_reasons() {
  (trap '' ALRM USR1 && ignored_alarm) && printf 'ok ignored alarms preserve reasons\n' || failed=1
}

normal_completion() {
  unset -f sleep
  seconds=0.1
  arguments=("$BASH" -c 'exit 0')
  run_tool && [ -z "$tool_issue" ] || exit 1
  printf 'ok normal completion cancels timer\n'
}

timer_failure() {
  arguments=("$BASH" -c 'sleep 3 & echo "$!" > child')
  run_tool && read -r child < "$workspace/child" || exit 1
  if ! process_stopped "$child"; then
    kill -TERM "$child" 2> /dev/null || :
    printf 'FAIL normal exit left a child running\n'
    exit 1
  fi

  seconds=invalid
  arguments=(/bin/sleep 1)
  status=0
  run_tool || status=$?
  [ "$status" = 1 ] && [ "$tool_issue" = 'cannot start timer, check job control, sleep and --timeout' ] || exit 1
  printf 'ok timer failure stops the group\n'
}

failed=0
for scenario in timeout_during_grace missing_status_runs ignored_alarm_reasons normal_completion timer_failure; do
  case_number=$((case_number + 1))
  time_case "$scenario" "$scenario" || exit 1
done
[ "$failed" = 0 ]
