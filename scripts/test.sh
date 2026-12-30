#!/usr/bin/env bash
set -uo pipefail

unset CDPATH
script_folder=$(dirname "$0") || exit 1
cd "$script_folder/.." || exit 1

test_files=(
  tests/unit.sh tests/timeout.sh tests/preset-checks.sh tests/vendor-changes.sh tests/vendor.sh
  tests/install.sh tests/ignore.sh tests/profiles.sh tests/profile-files.sh
  tests/profile-starters.sh tests/profile-signals.sh tests/review.sh tests/update.sh
  tests/dry-run.sh tests/hosts.sh tests/install-lock.sh tests/dry-vendor.sh tests/install-state.sh
  tests/lock.sh tests/dry-update.sh tests/probe.sh tests/update-preview.sh tests/vendor-errors.sh
)
if [ "$#" = 0 ] || { [ "$#" = 1 ] && [ "$1" = --quick ]; }; then
  if ! jobs=$(getconf _NPROCESSORS_ONLN 2> /dev/null) || ! [[ "$jobs" =~ ^[1-9][0-9]*$ ]]; then
    if ! jobs=$(sysctl -n hw.ncpu 2> /dev/null) || ! [[ "$jobs" =~ ^[1-9][0-9]*$ ]]; then
      jobs=2
    fi
  fi
elif [ "$#" = 1 ] && [ "$1" = --serial ]; then
  jobs=1
  shift
elif [ "$#" = 2 ] && [ "$1" = --jobs ] && [[ "$2" =~ ^[1-9][0-9]*$ ]]; then
  jobs=$2
  shift 2
else
  printf 'Usage: %s [--quick | --serial | --jobs N]\n' "$0" >&2
  exit 2
fi

file_count=${#test_files[@]}
if [ "${#jobs}" -gt "${#file_count}" ] || [ "$jobs" -gt "$file_count" ]; then
  jobs=$file_count
fi
reports=$(mktemp -d "${TMPDIR:-/tmp}/kit-reports.XXXXXXXX") || exit 1
trap 'rm -rf "$reports" || exit 1' EXIT
test_pids=()
launching=1
interrupted=0

stop_tests() {
  local test_pid
  interrupted=$1
  if [ "$launching" = 1 ]; then
    return 0
  fi
  trap '' HUP INT TERM
  for test_pid in "${test_pids[@]}"; do
    [ -n "$test_pid" ] || continue
    kill -TERM -- "-$test_pid" 2> /dev/null || :
  done
  for test_pid in "${test_pids[@]}"; do
    [ -n "$test_pid" ] || continue
    wait "$test_pid" 2> /dev/null || :
  done
  exit "$interrupted"
}

trap 'stop_tests 129' HUP
trap 'stop_tests 130' INT
trap 'stop_tests 143' TERM

failed=0
launched=0
for position in "${!test_files[@]}"; do
  launching=1
  # Background shells must receive INT and QUIT for the interrupt tests.
  set -m || exit 1
  while ((launched < file_count && launched - position < jobs)); do
    test_file=${test_files[launched]}
    # Bash can warn about setpgid before the child redirects its own stderr.
    {
      "$BASH" "$test_file" "$@" > "$reports/${test_file##*/}" 2>&1 &
    } 2> /dev/null
    test_pids+=("$!")
    launched=$((launched + 1))
    [ "$interrupted" = 0 ] || break
  done
  set +m
  launching=0
  if [ "$interrupted" != 0 ]; then
    stop_tests "$interrupted"
  fi
  test_file=${test_files[position]}
  status=0
  wait "${test_pids[position]}" || status=$?
  test_pids[position]=
  cat "$reports/${test_file##*/}" || failed=1
  if [ "$status" != 0 ]; then
    printf 'FAIL %s (exit %s)\n' "$test_file" "$status" >&2
    failed=1
  fi
done
awk '/^skip [0-9]+ / {skipped++} END {print "Skipped: " skipped + 0}' "$reports"/*.sh || failed=1
exit "$failed"
