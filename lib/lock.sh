# shellcheck shell=bash

# Only ESRCH proves absence. EPERM and unknown failures keep the lock.
process_gone() {
  local diagnostic
  diagnostic=$(kill -0 "$1" 2>&1) && return 1
  [[ "$diagnostic" = *'No such process' ]]
}

# Compare whole seconds, allowing at least two full seconds for an unfinished write.
past_grace_period() {
  local modified now
  if ! modified=$(stat -f '%m' "$1" 2> /dev/null) || ! [[ "$modified" =~ ^[0-9]+$ ]]; then
    modified=$(stat -c '%Y' "$1" 2> /dev/null) || return 1
  fi
  now=$(date +%s) || return 1
  [[ "$modified" =~ ^[0-9]+$ && "$now" =~ ^[0-9]+$ ]] && [ "$((now - modified))" -gt 2 ]
}

host_uname() {
  if [ -x /usr/bin/uname ]; then
    /usr/bin/uname "$1"
  else
    uname "$1"
  fi
}

pid_namespace() {
  if [ -x /usr/bin/readlink ]; then
    /usr/bin/readlink /proc/self/ns/pid
  else
    readlink /proc/self/ns/pid
  fi
}

machine_identity() {
  local platform registry identifier='' machine_file fingerprint namespace output
  local registry_tool=/usr/sbin/ioreg
  platform=$(host_uname -s) || return 1
  case "$platform" in
    Darwin)
      if [ ! -x "$registry_tool" ]; then
        registry_tool=ioreg
      fi
      registry=$("$registry_tool" -rd1 -c IOPlatformExpertDevice) || return 1
      local pattern='"IOPlatformUUID"[[:space:]]*=[[:space:]]*"([[:xdigit:]-]+)"'
      [[ "$registry" =~ $pattern ]] || return 1
      identifier=${BASH_REMATCH[1]//-/}
      ;;
    Linux)
      if [ "$#" = 0 ]; then
        set -- /etc/machine-id /var/lib/dbus/machine-id
      fi
      for machine_file in "$@"; do
        [ -r "$machine_file" ] || continue
        identifier=$(< "$machine_file") || return 1
        break
      done
      ;;
  esac
  [[ "$identifier" =~ ^[[:xdigit:]]{32}$ && "$identifier" != 00000000000000000000000000000000 ]] || return 1
  if [ "$platform" = Linux ] && namespace=$(pid_namespace) && [ -n "$namespace" ]; then
    identifier+=":$namespace"
  fi
  local -a hasher
  if [ "$platform" = Linux ]; then
    hasher=(sha256sum)
    if [ -x /usr/bin/sha256sum ]; then
      hasher=(/usr/bin/sha256sum)
    fi
  elif [ -x /sbin/sha256sum ]; then
    hasher=(/sbin/sha256sum)
  elif [ -x /usr/bin/shasum ]; then
    hasher=(/usr/bin/shasum -a 256)
  elif type -P shasum > /dev/null; then
    hasher=(shasum -a 256)
  else
    hasher=(sha256sum)
  fi
  output=$(printf 'engineering-kit:%s' "$identifier" | "${hasher[@]}") || return 1
  fingerprint=${output%% *}
  [[ "$fingerprint" =~ ^[a-f0-9]{64}$ ]] && printf 'id-%s\n' "$fingerprint"
}

# Use the name only for legacy records or when a machine ID is unavailable.
identify_host() {
  host_label=$(host_uname -n) && [ -n "$host_label" ] || return 1
  host_label=${host_label//[^a-zA-Z0-9._-]/_}
  if lock_identity=$(machine_identity 2> /dev/null); then
    lock_host="$lock_identity@$host_label"
  else
    lock_identity=$host_label
    lock_host=$host_label
  fi
}

local_host() {
  [ "$1" = "$host_label" ] || [ "$1" = "$lock_host" ]
}

# A legacy PID alone can identify a live holder but cannot prove locality.
read_owner() {
  local contents='' pattern='^([1-9][0-9]{0,9})( ([^[:space:][:cntrl:]]+))?$'
  owner_pid=
  owner_host=
  [ -f "$1" ] && [ ! -L "$1" ] && [ -r "$1" ] || return 1
  IFS= read -r -d '' contents < "$1" && return 1
  contents=${contents%$'\n'}
  [[ "$contents" =~ $pattern ]] && [ "${BASH_REMATCH[1]}" -le 2147483647 ] || return 1
  owner_pid=${BASH_REMATCH[1]}
  owner_host=${BASH_REMATCH[3]:-}
}

stale_lock() {
  blocking_claim=
  read_owner "$1" || return 1
  local_host "$owner_host" && process_gone "$owner_pid" || return 1
  lock_description="a lock left by process $owner_pid that is no longer running"
}

# New claim names include a per-attempt nonce so a delayed cleaner cannot unlink a reused PID.
read_claim() {
  local suffix=${1#"$lock.recover."}
  claimant_host=$lock_host
  if [[ "$suffix" =~ ^(.+)\.[0-9]+\.([1-9][0-9]{0,9})$ ]]; then
    claimant_host=${BASH_REMATCH[1]}
    claimant=${BASH_REMATCH[2]}
  elif [[ "$suffix" =~ ^[1-9][0-9]{0,9}$ ]]; then
    claimant=$suffix
  else
    return 1
  fi
  [ "$claimant" -le 2147483647 ]
}

clear_abandoned_files() {
  local artifact claimant claimant_host owner_pid owner_host
  for artifact in "$lock".recover.* "$state"/.owner.*; do
    [ -f "$artifact" ] && [ ! -L "$artifact" ] || continue
    if [[ "$artifact" = "$lock".recover.* ]]; then
      read_claim "$artifact" || continue
      local_host "$claimant_host" || continue
      process_gone "$claimant" || continue
    elif [[ "${artifact##*/}" =~ ^\.owner\.(.+)\.([1-9][0-9]{0,9})\.[[:alnum:]]{8}$ ]]; then
      claimant=${BASH_REMATCH[2]}
      local_host "${BASH_REMATCH[1]}" || continue
      process_gone "$claimant" || continue
    else
      read_owner "$artifact" 2> /dev/null || continue
      local_host "$owner_host" || continue
      process_gone "$owner_pid" || continue
    fi
    rm -f "$artifact" || return 1
  done
}

# Every contender pins the inode before looking for competing claims.
other_claim() {
  local claim claimant claimant_host
  for claim in "$lock".recover.*; do
    [ "$claim" -ef "$1" ] || continue
    blocking_claim=$claim
    read_claim "$claim" || return 0
    local_host "$claimant_host" || return 0
    [ "$claimant" != "$$" ] || continue
    process_gone "$claimant" || return 0
  done
  blocking_claim=
  return 1
}

# A later claimant sees our link until unlink completes, or finds a different inode.
recover_lock() {
  local claim="$lock.recover.$lock_host.$RANDOM$RANDOM.$$" observed_pid=$owner_pid removed=0
  other_claim "$lock" && return 1
  if ! ln -n "$lock" "$claim" 2> /dev/null; then
    if stale_lock "$lock" 2> /dev/null && [ "$owner_pid" = "$observed_pid" ]; then
      printf 'Did not wait: recovery requires a hard link, delete %s when no kit command is running\n' "$lock" >&2
      exit 1
    fi
    return 1
  fi
  if ! other_claim "$claim" && stale_lock "$claim" && [ "$observed_pid" = "$owner_pid" ] &&
    [ ! -L "$lock" ] && [ "$lock" -ef "$claim" ] && rm "$lock"; then
    removed=1
  fi
  rm -f "$claim" || exit 1
  [ "$removed" = 1 ] || return 1
  printf 'Removed %s\n' "$lock_description" >&2 2> /dev/null || exit 1
}

lock_failure() {
  local command_name
  if [ -z "$owner_host" ] && [ -n "$owner_pid" ] && process_gone "$owner_pid"; then
    owner_pid=
  fi
  if [ -n "$blocking_claim" ]; then
    printf 'Cannot acquire lock %s: leftover claim %s from an interrupted recovery, delete both files when no kit command is running\n' "$lock" "$blocking_claim" >&2
  elif [ -n "$owner_host" ] && ! local_host "$owner_host"; then
    printf 'Cannot acquire lock %s: held by process %s on %s, wait or delete the file if that process is gone\n' "$lock" "$owner_pid" "${owner_host#*@}" >&2
  elif [ -n "$owner_pid" ]; then
    if command_name=$(ps -p "$owner_pid" -o comm= 2> /dev/null) && [ -n "$command_name" ]; then
      command_name=" (${command_name##*/})"
    else
      command_name=
    fi
    printf 'Cannot acquire lock %s: held by process %s%s, wait or delete the file when no kit command is running\n' "$lock" "$owner_pid" "$command_name" >&2
  else
    printf 'Cannot acquire lock %s: cannot read owner, delete the file when no kit command is running\n' "$lock" >&2
  fi
  return 1
}

# shellcheck disable=SC2329
release_lock() {
  local folder=$state failed=0 recorded_owner
  # Bash 3.2 shares $$ with children but increments BASH_SUBSHELL on each fork into shell code.
  [ "$BASH_SUBSHELL" = 0 ] && [ "$$" = "$lock_owner" ] || return 0
  trap '' INT TERM HUP QUIT PIPE
  lock_owner=
  if [ -n "$pending_file" ]; then
    rm -f "$pending_file" || failed=1
  fi
  # Command substitution can include buffered stdout after a failed write in Bash 3.2.
  [ -f "$lock" ] && [ ! -L "$lock" ] && IFS= read -r recorded_owner < "$lock" && [ "$recorded_owner" = "$$ $lock_host" ] || exit 1
  rm -f "$lock" || exit 1
  while [ "$folder" != "$existing_parent" ]; do
    rmdir "$folder" 2> /dev/null || break
    folder=${folder%/*}
    folder=${folder:-/}
  done
  [ "$failed" = 0 ] || exit 1
}

# Without hard links, keep noclobber on only for the exclusive create.
create_lock() {
  ln -n "$pending_file" "$lock" 2> /dev/null && return 0
  [ ! -e "$lock" ] && [ ! -L "$lock" ] && [ -d "$state" ] || return 1
  local status=0 options=$-
  set -C
  printf '%s %s\n' "$$" "$lock_host" 2> /dev/null > "$lock" || status=$?
  if [[ "$options" != *C* ]]; then
    set +C
  fi
  [ "$status" = 0 ]
}

publish_lock() {
  local diagnostic
  if ! pending_file=$(mktemp "$state/.owner.$lock_host.$$.XXXXXXXX" 2>&1); then
    diagnostic=${pending_file:-mktemp failed}
    pending_file=
    [ -d "$state" ] && [ ! -e "$lock" ] && [ ! -L "$lock" ] || return 1
    if ! pending_file=$(mktemp "$state/.owner.$lock_host.$$.XXXXXXXX" 2> /dev/null); then
      [ -d "$state" ] && [ ! -e "$lock" ] && [ ! -L "$lock" ] || return 1
      printf 'Cannot acquire lock %s: %s\n' "$lock" "${diagnostic//"$lock_identity"/"$host_label"}" >&2
      exit 1
    fi
  fi
  if printf '%s %s\n' "$$" "$lock_host" > "$pending_file" && create_lock; then
    lock_owner=$$
    trap release_lock EXIT
    trap 'exit 129' HUP
    trap 'exit 130' INT
    trap 'exit 131' QUIT
    trap 'trap "" PIPE; exit 141' PIPE
    trap 'exit 143' TERM
    rm -f "$pending_file" || exit 1
    pending_file=
    [ "$interrupted" = 0 ] || exit "$interrupted"
    return 0
  fi
  rm -f "$pending_file" || exit 1
  pending_file=
  return 1
}

writable_state() {
  if ! writable_parent "$lock"; then
    printf 'Cannot acquire lock %s: state folder %s is not writable\n' "$lock" "$state" >&2
    return 1
  fi
}

preview_recovery() (
  local probe_folder
  probe_folder=$(mktemp -d "$state/.preview.XXXXXXXX") || return 1
  trap 'rm -f "$probe_folder/link" && rmdir "$probe_folder" || exit 1' EXIT
  ln -n "$lock" "$probe_folder/link" 2> /dev/null
)

wait_for_lock() {
  local attempts=0 interrupted=0
  trap 'interrupted=129' HUP
  trap 'interrupted=130' INT
  trap 'interrupted=131' QUIT
  trap 'trap "" PIPE; interrupted=141' PIPE
  trap 'interrupted=143' TERM
  local deadline=$((SECONDS + wait_seconds)) max_attempts=$((wait_seconds * 10))
  while :; do
    [ -d "$state" ] || mkdir -p "$state" || return 1
    if [ -d "$state" ]; then
      writable_state || return 1
    fi
    if [ "$attempts" = 0 ]; then
      clear_abandoned_files || return 1
    fi
    if stale_lock "$lock" 2> /dev/null; then
      recover_lock || :
    fi
    [ "$interrupted" = 0 ] || exit "$interrupted"
    if [ ! -e "$lock" ] && [ ! -L "$lock" ] && publish_lock; then
      return 0
    fi
    [ "$interrupted" = 0 ] || exit "$interrupted"
    if [ "$attempts" -eq 10 ]; then
      printf 'Waiting for another kit command: %s\n' "$lock" >&2 2> /dev/null || return 1
    fi
    if [ "$attempts" -ge "$max_attempts" ] || [ "$SECONDS" -gt "$deadline" ]; then
      lock_failure
      return 1
    fi
    attempts=$((attempts + 1))
    if ! sleep 0.1; then
      [ "$interrupted" = 0 ] || exit "$interrupted"
      return 1
    fi
    [ "$interrupted" = 0 ] || exit "$interrupted"
  done
}

acquire_lock() {
  local owner_pid='' owner_host='' lock_description='' blocking_claim=''
  if ! identify_host; then
    printf 'Cannot identify the host for %s\n' "$lock" >&2
    return 1
  fi
  writable_state || return 1
  if [ "$dry_run" = 1 ]; then
    if [ -e "$lock" ] || [ -L "$lock" ]; then
      if ! stale_lock "$lock"; then
        lock_failure
        return 1
      fi
      if other_claim "$lock"; then
        lock_failure
        return 1
      fi
      if ! preview_recovery; then
        printf 'Did not wait: recovery requires a hard link, delete %s when no kit command is running\n' "$lock" >&2
        return 1
      fi
      printf 'Would remove %s\n' "$lock_description" >&2 || return 1
    fi
    return 0
  fi
  # KIT_LOCK_WAIT_SECONDS lets tests shorten the lock timeout.
  local wait_seconds=${KIT_LOCK_WAIT_SECONDS:-120}
  if ! [[ "$wait_seconds" =~ ^(0|[1-9][0-9]{0,2})$ ]] || [ "$wait_seconds" -gt 120 ]; then
    wait_seconds=120
  fi
  while [ ! -d "$existing_parent" ]; do
    existing_parent=${existing_parent%/*}
    existing_parent=${existing_parent:-/}
  done
  wait_for_lock
}
