#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/install-common.bash" || exit 1
install_fixture kit-review || exit 1
measure_load || exit 1

export KIT_LOCK_WAIT_SECONDS=0
dry_run=0

# Close the reader before the stub writes during the transaction.
read_first() {
  head -1 > "$HOME/first" || return 1
  exec 0<&-
  : > "$HOME/closed"
}

pipe_stub() {
  cat > "$HOME/hook" << 'SH'
unset BASH_ENV
if [ "$stream" = stderr ]; then
  exec 3>&2
else
  exec 3>&1
fi
printf 'ready\n' >&3 || exit 1
while [ ! -e "$HOME/closed" ]; do
  [ "$SECONDS" -lt 10 ] && sleep 0.01 || exit 1
done
if [ "${pipe_action:-}" = vendor ]; then
  rm() {
    if [ "${fail_rollback:-}" = yes ] && [ "${2:-}" = AGENTS.md ]; then
      return 1
    fi
    command rm "$@"
  }
  mkdir() {
    if [ "$1" = .agents/skills ]; then
      [ -s AGENTS.md ] && : > "$HOME/midpoint" || exit 1
      problem AGENTS.md 'after rules' 2>&3 || :
    fi
    command mkdir "$@"
  }
else
  # A directory in place of the rules file causes a diagnostic under the lock.
  export CODEX_HOME="$HOME/broken"
fi
SH
}

run_pipe() {
  local -a statuses
  local hook=''
  if [ "$stream" = stderr ] || [ "$1" = vendor ]; then
    pipe_stub || return 1
    hook="$HOME/hook"
  fi
  if [ "$pipe_mode" = ignored ]; then
    trap '' PIPE
  fi
  case "$stream" in
    stdout) PATH="$tool_path" BASH_ENV="$hook" "${launch[@]}" "$@" 2> "$HOME/stderr" | read_first ;;
    stderr) PATH="$tool_path" BASH_ENV="$hook" "${launch[@]}" "$@" 2>&1 > "$log" | read_first ;;
    both) PATH="$tool_path" BASH_ENV="$hook" "${launch[@]}" "$@" 2>&1 | read_first ;;
  esac
  statuses=("${PIPESTATUS[@]}")
  pipe_status=${statuses[0]}
  reader_status=${statuses[1]}
  [ "$reader_status" = 0 ] && [ -s "$HOME/first" ] || return 1
  if [ "$pipe_mode" = ignored ]; then
    [ "$pipe_status" = 1 ] || [ "$pipe_status" = 141 ] || return 1
  else
    [ "$pipe_status" = "$expected_pipe" ] || return 1
  fi
  if [ "${fail_rollback:-}" = yes ]; then
    grep -Fq 'cannot remove file' "$HOME/stderr" || return 1
  elif [ "$stream" = stdout ] && [ "$1" != vendor ]; then
    [ ! -s "$HOME/stderr" ] || return 1
  fi
}

pipe_case() {
  local -a launch interrupt_launch
  launch=("$BASH" "$cli")
  if [ "$pipe_mode" = default ]; then
    interrupt_command PIPE || return 0
    launch=("${interrupt_launch[@]}")
  fi
  local pipe_status=unavailable reader_status=unavailable expected_pipe=141 capture="$HOME/first"
  if [ "$pipe_mode" = ignored ]; then
    expected_pipe='1 or 141'
  fi
  if [ "${fail_rollback:-}" = yes ]; then
    expected_pipe=1
  fi
  if [ "$stream" = stdout ]; then
    capture="$HOME/stderr"
  fi
  if "$pipe_check"; then
    return 0
  fi
  printf 'reader exit seen=%s expected=0\n' "$reader_status" >&2
  failure_context "$pipe_status" "$expected_pipe" "$stream piped" "$capture"
  return 1
}

check_pipe() {
  local pipe_check=$1
  check pipe_case "$2"
}

closed_pipe() {
  if [ "$pipe_action" = doctor ]; then
    kit 0 install --target codex || return 1
  fi
  mkdir -p "$HOME/broken/AGENTS.md" && run_pipe "$pipe_action" --target codex &&
    [ ! -e "$state/lock" ] && kit 0 install --target codex && ! reported 'Removed a lock'
}

vendor_pipe() {
  local tool_path=$PATH before after
  export pipe_action=vendor
  git init -q "$HOME/repo" && before=$(checksum "$HOME/repo") &&
    run_pipe vendor "$HOME/repo" && [ -f "$HOME/midpoint" ] &&
    after=$(checksum "$HOME/repo") && [ "$before" = "$after" ]
}

rollback_failure() {
  local tool_path=$PATH
  export pipe_action=vendor
  git init -q "$HOME/repo" && run_pipe vendor "$HOME/repo" &&
    [ -f "$HOME/midpoint" ] && [ -s "$HOME/repo/AGENTS.md" ]
}

preview_pipe() {
  export TMPDIR="$HOME/scratch"
  local listing
  mkdir "$TMPDIR" && run_pipe install --dry-run --target codex &&
    listing=$(ls -A "$TMPDIR") && [ -z "$listing" ]
}

dead_owner() {
  local owner
  mkdir -p "$state" || return 1
  true &
  owner=$!
  wait "$owner" && printf '%s %s\n' "$owner" "$(uname -n)" > "$state/lock" || return 1
  PATH="$tool_path" "$BASH" "$cli" install --target codex > /dev/null 2> "$log" &&
    printf 'Removed a lock left by process %s that is no longer running\n' "$owner" | cmp - "$log" &&
    [ ! -e "$state/lock" ]
}

live_owner() {
  local owner name='' failed=0 started
  mkdir -p "$state" || return 1
  local -a interrupt_launch
  interrupt_command TERM -- sleep 30 || return 0
  "${interrupt_launch[@]}" &
  owner=$!
  printf '%s %s\n' "$owner" "$(uname -n)" > "$state/lock" || failed=1
  started=$SECONDS
  kit 1 install --target codex && within_budget "$((SECONDS - started))" 0 || failed=1
  if ps -p "$owner" -o comm= > /dev/null 2>&1; then
    name=' (sleep)'
  fi
  reported "Cannot acquire lock $state/lock: held by process $owner$name, wait or delete the file when no kit command is running" &&
    cp "$log" "$HOME/live" && kit 1 install --dry-run --target codex && cmp "$log" "$HOME/live" &&
    [ "$(< "$state/lock")" = "$owner $(uname -n)" ] && [ ! -e "$codex" ] || failed=1
  kill "$owner" || failed=1
  wait "$owner" 2> /dev/null || [ "$?" = 143 ] || failed=1
  return "$failed"
}

blocked_claim() {
  local owner claim host_label
  true &
  owner=$!
  wait "$owner" && host_label=$(uname -n) && mkdir -p "$state" &&
    printf '%s %s\n' "$owner" "$host_label" > "$state/lock" || return 1
  for claim in "$state/lock.recover.$$" "$state/lock.recover.invalid"; do
    ln "$state/lock" "$claim" && kit 1 install --dry-run --target codex &&
      printf 'Cannot acquire lock %s: leftover claim %s from an interrupted recovery, delete both files when no kit command is running\n' \
        "$state/lock" "$claim" | cmp - "$log" &&
      cp "$log" "$HOME/preview" && kit 1 install --target codex && cmp "$log" "$HOME/preview" &&
      [ "$claim" -ef "$state/lock" ] && rm "$claim" || return 1
  done
}

permission_denied() {
  mkdir -p "$state" && printf '1\n' > "$state/lock" || return 1
  cat > "$HOME/denied" << 'SH' || return 1
kill() {
  printf 'kill: (1) - Operation not permitted\n' >&2
  return 1
}
SH
  BASH_ENV="$HOME/denied" kit 1 install && reported 'held by process 1' &&
    [ "$(< "$state/lock")" = 1 ] && [ ! -e "$codex" ] && [ ! -e "$copies" ]
}

without_lock() {
  mkdir -p "$state" && printf '%s\n' "$$" > "$state/lock" &&
    kit 0 version && kit 0 help && kit 2 install --invalid && kit 2 doctor --invalid &&
    kit 2 probe --invalid && [ "$(< "$state/lock")" = "$$" ]
}

invalid_owner() {
  mkdir -p "$state" && printf '%s' "$1" > "$state/lock" &&
    kit 1 install --target codex && reported 'delete the file when no kit command is running' &&
    printf '%s' "$1" | cmp - "$state/lock" && [ ! -e "$codex" ] &&
    touch -t 202001010101 "$state/lock" && kit 1 install --target codex &&
    reported 'delete the file when no kit command is running' && printf '%s' "$1" | cmp - "$state/lock"
}

empty_lock() {
  invalid_owner ''
}

garbage_lock() {
  invalid_owner 'no PID'
}

killed_owner() {
  local host_label owner sleeper status=0 deadline=$((SECONDS + 15))
  mkdir "$HOME/stub" || return 1
  cat > "$HOME/stub/git" << 'SH' || return 1
#!/usr/bin/env bash
printf '%s\n' "$$" > "$HOME/sleeper" || exit 1
exec sleep 30
SH
  chmod +x "$HOME/stub/git" || return 1
  local -a interrupt_launch
  interrupt_command TERM || return 0
  PATH="$HOME/stub:$tool_path" "${interrupt_launch[@]}" install --target codex > "$log" 2>&1 &
  owner=$!
  while [ ! -s "$HOME/sleeper" ] && [ "$SECONDS" -lt "$deadline" ]; do
    sleep 0.02 || return 1
  done
  host_label=$(uname -n) || return 1
  [ -s "$HOME/sleeper" ] && [[ "$(< "$state/lock")" =~ ^$owner" "(id-[0-9a-f]{64}@)?"$host_label"$ ]] || return 1
  sleeper=$(< "$HOME/sleeper")
  kill -9 "$owner" || return 1
  wait "$owner" 2> /dev/null || status=$?
  kill "$sleeper" && [ "$status" = 137 ] && kit 0 install --target codex &&
    reported "Removed a lock left by process $owner that is no longer running" && [ ! -e "$state/lock" ]
}

preview() {
  local owner before after
  kit 0 install --target codex || return 1
  true &
  owner=$!
  wait "$owner" && printf '%s %s\n' "$owner" "$(uname -n)" > "$state/lock" && before=$(checksum) &&
    kit 0 install --dry-run --target codex && reported "Would remove a lock left by process $owner that is no longer running" &&
    reported 'Nothing would change.' && after=$(checksum) && [ "$before" = "$after" ]
}

no_links() {
  cat > "$HOME/no-links" << 'SH' || return 1
ln() {
  return 1
}
SH
  BASH_ENV="$HOME/no-links" kit 0 uninstall --target codex && [ ! -e "$state/lock" ] &&
    mkdir -p "$state" && printf '%s\n' "$$" > "$state/lock" &&
    BASH_ENV="$HOME/no-links" kit 1 uninstall --target codex &&
    reported "held by process $$" && [ "$(< "$state/lock")" = "$$" ]
}

no_recovery_links() {
  local owner
  true &
  owner=$!
  wait "$owner" && mkdir -p "$state" && printf '%s %s\n' "$owner" "$(uname -n)" > "$state/lock" &&
    printf 'ln() { return 1; }\n' > "$HOME/no-links" &&
    BASH_ENV="$HOME/no-links" kit 1 uninstall --dry-run --target codex &&
    reported 'hard link' && ! reported 'Nothing would change' &&
    BASH_ENV="$HOME/no-links" KIT_LOCK_WAIT_SECONDS=3 kit 1 uninstall --target codex &&
    reported "Did not wait: recovery requires a hard link, delete $state/lock when no kit command is running" &&
    ! reported 'Waiting' && [ "$(< "$state/lock")" = "$owner $(uname -n)" ]
}

foreign_owner() {
  local owner
  true &
  owner=$!
  wait "$owner" && mkdir -p "$state" && printf '%s remote.example\n' "$owner" > "$state/lock" &&
    touch -t 202001010101 "$state/lock" && kit 1 install --target codex &&
    reported "held by process $owner on remote.example, wait or delete the file if that process is gone" && kit 1 install --dry-run --target codex &&
    reported 'remote.example' && [ "$(< "$state/lock")" = "$owner remote.example" ]
}

lost_state_folder() {
  cat > "$HOME/race" << 'SH' || return 1
mktemp() {
  if [ ! -e "$HOME/raced" ]; then
    : > "$HOME/raced" && rmdir "$state" || exit 1
  fi
  command mktemp "$@"
}
SH
  BASH_ENV="$HOME/race" KIT_LOCK_WAIT_SECONDS=2 PATH="$tool_path" "$BASH" "$cli" uninstall --target codex \
    > /dev/null 2> "$log" && [ -f "$HOME/raced" ] && [ ! -s "$log" ]
}

dead_artifacts() {
  local owner host_label
  host_label=$(uname -n) || return 1
  true &
  owner=$!
  wait "$owner" && mkdir -p "$state" && printf '%s %s\n' "$owner" "$(uname -n)" > "$state/lock" &&
    ln "$state/lock" "$state/lock.recover.$owner" &&
    ln "$state/lock" "$state/lock.recover.$host_label.123.$owner" &&
    : > "$state/.owner.$host_label.$owner.12345678" &&
    : > "$state/.owner.$host_label.$$.12345678" &&
    printf '%s %s\n' "$owner" "$host_label" > "$state/.owner.ABCDEFGH" &&
    printf '%s remote.example\n' "$owner" > "$state/.owner.foreign1" &&
    printf '%s\n' "$$" > "$state/.owner.live1234" &&
    kit 0 uninstall --target codex && [ ! -e "$state/lock.recover.$owner" ] &&
    [ ! -e "$state/lock.recover.$host_label.123.$owner" ] &&
    [ ! -e "$state/.owner.$host_label.$owner.12345678" ] && [ -f "$state/.owner.$host_label.$$.12345678" ] &&
    [ ! -e "$state/.owner.ABCDEFGH" ] && [ -s "$state/.owner.foreign1" ] && [ -s "$state/.owner.live1234" ]
}

interrupt_wait() {
  local signal=$1 expected=$2 waiter status=0 started
  mkdir -p "$state" && printf '%s\n' "$$" > "$state/lock" || return 1
  cat > "$HOME/wait" << 'SH' || return 1
sleep() {
  kill -"$signal" -- "-$$" || exit 1
  return 1
}
SH
  local -a interrupt_launch
  interrupt_command "$signal" || return 0
  set -m || return 1
  started=$SECONDS
  signal="$signal" KIT_LOCK_WAIT_SECONDS=$((margin_seconds + 5)) BASH_ENV="$HOME/wait" PATH="$tool_path" "${interrupt_launch[@]}" install --target codex > "$log" 2>&1 &
  waiter=$!
  set +m
  wait "$waiter" || status=$?
  within_budget "$((SECONDS - started))" 0 && [ "$status" = "$expected" ] && [ "$(< "$state/lock")" = "$$" ]
}

wait_term() {
  interrupt_wait TERM 143
}

wait_int() {
  interrupt_wait INT 130
}

space_hostname() {
  HOSTNAME='Mac With Spaces' kit 0 install --target codex
}

renamed_host() {
  local owner digest_tool identity
  digest_tool=$(type -P shasum || type -P sha256sum) || return 1
  ln -s "$digest_tool" "$HOME/${digest_tool##*/}" || return 1
  local tool_path="$HOME:$tool_path"
  cat > "$HOME/identity" << 'SH' || return 1
uname() {
  case "$1" in
    -n) printf '%s\n' "$label" ;;
    -s) printf 'Darwin\n' ;;
  esac
}
ioreg() {
  printf '"IOPlatformUUID" = "01234567-89AB-CDEF-0123-456789ABCDEF"\n'
}
function /usr/bin/uname() {
  uname "$@"
}
function /usr/sbin/ioreg() {
  ioreg "$@"
}
rm() {
  if [ "${2:-}" = "$lock" ] && [ "$label" = Mac ]; then
    cp "$lock" "$HOME/record" || exit 1
  fi
  command rm "$@"
}
SH
  export label=Mac BASH_ENV="$HOME/identity"
  kit 0 install --target codex && read -r owner identity < "$HOME/record" || return 1
  [[ "$identity" =~ ^id-[0-9a-f]{64}@Mac$ ]] || return 1
  identity=${identity%@Mac}
  cp "$HOME/record" "$state/lock" &&
    ln "$state/lock" "$state/lock.recover.$identity.123.$owner" || return 1
  label=Mac-2.local
  HOSTNAME=other kit 1 install --target codex && reported 'on Mac, wait' &&
    cmp "$HOME/record" "$state/lock" && [ -f "$state/lock.recover.$identity.123.$owner" ] || return 1
  printf '%s id-%064d@Mac-2.local\n' "$owner" 1 > "$state/lock" &&
    kit 1 install --target codex && reported "on $label, wait" && ! reported 'id-' && [ -f "$state/lock" ]
}

unwritable_state() {
  mkdir -p "$state" && chmod 555 "$state" || return 1
  if [ -w "$state" ]; then
    printf 'skip chmod 555 (privileged user)\n'
    return 0
  fi
  kit 1 install --dry-run --target codex && cp "$log" "$HOME/preview" &&
    KIT_LOCK_WAIT_SECONDS=2 kit 1 install --target codex && cmp "$log" "$HOME/preview" &&
    printf 'Cannot acquire lock %s: state folder %s is not writable\n' "$state/lock" "$state" | cmp - "$log"
}

failed_mktemp() {
  cat > "$HOME/broken" << 'SH' || return 1
mktemp() {
  printf 'mktemp: no space left\n' >&2
  return 1
}
SH
  BASH_ENV="$HOME/broken" KIT_LOCK_WAIT_SECONDS=2 kit 1 install --target codex &&
    printf 'Cannot acquire lock %s: mktemp: no space left\n' "$state/lock" | cmp - "$log"
}

export stream
for pipe_mode in default ignored; do
  for stream in stdout stderr both; do
    for pipe_action in doctor install; do
      case "$pipe_action:$stream:$pipe_mode" in
        doctor:stdout:default) check_pipe closed_pipe 'doctor | head -1 releases the lock on PIPE' ;;
        doctor:stdout:ignored) check_pipe closed_pipe 'doctor | head -1 releases the lock on write error' ;;
        install:stdout:ignored) check_pipe closed_pipe 'install releases the lock on write error' ;;
        *) check_pipe closed_pipe "$pipe_action releases the lock ($stream, PIPE $pipe_mode)" ;;
      esac
    done
    check_pipe vendor_pipe "vendor rolls back ($stream, PIPE $pipe_mode)"
  done
  check_pipe preview_pipe "preview removes scratch (both, PIPE $pipe_mode)"
done
check dead_owner 'dead PID recovered once on stderr'
check live_owner 'live sleep blocks install and preview'
check blocked_claim 'live or unreadable recovery claim names both files in install and preview'
check permission_denied 'permission denied keeps the live lock'
check without_lock 'version, help and usage errors bypass the lock'
check empty_lock 'empty lock respects the grace period'
check garbage_lock 'garbage lock respects the grace period'
check killed_owner 'install recovers after SIGKILL'
check preview 'preview reports stale lock without changing HOME'
check no_links 'exclusive create without hard links'
check no_recovery_links 'no hard links reports blocked takeover immediately'
check foreign_owner 'remote owner blocks recovery and preview'
check lost_state_folder 'state removed before mktemp retries silently'
check dead_artifacts 'remove only dead local claims and owner files'
check wait_term 'group TERM while waiting exits 143'
check wait_int 'group INT while waiting exits 130'
stream=stdout
pipe_mode=default
fail_rollback=yes check_pipe rollback_failure 'rollback failure after broken stdout exits 1 and reports on stderr'
fallback_label() {
  local owner
  true &
  owner=$!
  wait "$owner" && mkdir -p "$state" && cat > "$HOME/label" << 'SH' || return 1
uname() {
  printf 'local\n'
}
function /usr/bin/uname() {
  uname "$@"
}
SH
  export BASH_ENV="$HOME/label"
  printf '%s id-%064d@local\n' "$$" 1 > "$state/lock" && kit 1 uninstall && reported "held by process $$" &&
    printf '%s id-%064d@other\n' "$owner" 1 > "$state/lock" && kit 1 uninstall && reported 'on other' &&
    printf '%s id-%064d@local\n' "$owner" 1 > "$state/lock" && kit 1 uninstall && reported 'on local' &&
    kit 1 uninstall --dry-run && reported 'on local' && printf '%s id-%064d@local\n' "$owner" 1 | cmp - "$state/lock"
}

short_identity() {
  . "$root/lib/lock.sh" || return 1
  local full_identity short_identity full_host
  identify_host && full_host=$lock_host && PATH="$HOME" identify_host && [ "$lock_host" = "$full_host" ] || return 1
  full_identity=$(machine_identity) || return 0
  short_identity=$(PATH=/usr/bin:/bin machine_identity) && [ "$short_identity" = "$full_identity" ]
}

namespace_identity() {
  . "$root/lib/lock.sh" || return 1
  local first_identity second_identity fixture_namespace=101 PATH="$PATH:/sbin"
  uname() {
    printf 'Linux\n'
  }
  readlink() {
    [ "$1" = /proc/self/ns/pid ] && printf 'pid:[%s]\n' "$fixture_namespace"
  }
  function /usr/bin/uname() {
    uname "$@"
  }
  function /usr/bin/readlink() {
    readlink "$@"
  }
  printf '%032d\n' 1 > "$HOME/machine" && : > "$HOME/empty" || return 1
  first_identity=$(machine_identity "$HOME/machine") || return 1
  fixture_namespace=102
  second_identity=$(machine_identity "$HOME/machine") && [ "$first_identity" != "$second_identity" ] &&
    ! machine_identity "$HOME/empty"
}

check fallback_label 'label alone cannot take over a lock with a machine identifier'
check short_identity 'short PATH preserves machine identity'
check namespace_identity 'Linux identity includes pid namespace and rejects empty id'
check space_hostname 'ignore inherited HOSTNAME with spaces'
check renamed_host 'machine identity survives a network rename for lock and claim'
check unwritable_state 'report unwritable state without waiting'
check failed_mktemp 'report persistent mktemp failure once'
[ "$failures" -eq 0 ]
