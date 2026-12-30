# shellcheck shell=bash
export LC_ALL=C
unset GIT_INDEX_FILE GIT_DIR GIT_WORK_TREE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
unset GIT_NAMESPACE GIT_PREFIX GIT_COMMON_DIR GIT_CONFIG
for setting in "${!GIT_CONFIG_@}"; do
  unset "$setting" || exit 1
done
unset CDPATH KIT_LOCK_WAIT_SECONDS BB_DATA_DIR
unset OPENCODE_DISABLE_CLAUDE_CODE OPENCODE_DISABLE_CLAUDE_CODE_PROMPT

root=$(cd -P "$test_folder/.." && pwd -P) || exit 1
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/kit-tests.XXXXXXXX") || exit 1
# A signal can reach a child before Bash resets inherited traps.
cleanup_sandbox() {
  [ "$BASH_SUBSHELL" = 0 ] && [ "${BASHPID:-$$}" = "$$" ] || return 0
  rm -rf "$sandbox" || exit 1
}
trap cleanup_sandbox EXIT
sandbox=$(cd "$sandbox" && pwd -P) || exit 1
cd "$sandbox" || exit 1

cli="$root/bin/kit"
log="$sandbox/output"
tool_path=$PATH

# Measure process startup separately from the operation under test.
measure_load() {
  local TIMEFORMAT='%3R' duration launch
  duration=$(
    { time for ((launch = 0; launch < 20; launch++)); do
      "$BASH" -c : || exit 1
    done; } 2>&1
  ) || return 1
  [[ "$duration" =~ ^[0-9]+[.][0-9]{3}$ ]] || return 1
  startup_ms=$((10#${duration/./}))
  # Allow four seconds plus one per 100 ms of startup, always below the stub's 20 s.
  margin_seconds=$((4 + startup_ms / 100))
  if [ "$margin_seconds" -gt 14 ]; then
    margin_seconds=14
  fi
}

# Round the designed delay up to the resolution of Bash SECONDS.
within_budget() {
  local elapsed=$1 limit=$((($2 + 999) / 1000 + margin_seconds))
  if [ "$elapsed" -ge "$limit" ]; then
    printf 'elapsed=%ss, expected <%ss (startup=%sms, margin=%ss)\n' "$elapsed" "$limit" "$startup_ms" "$margin_seconds" >&2
    return 1
  fi
}

grace_ms=50
timeout_seconds=1

# Each process group can cost one TERM-to-KILL grace period.
within_tool_timeout() {
  within_budget "$1" "$((timeout_seconds * 1000 + 2 * grace_ms))"
}

# Reads tool_path, cli, log, sets nothing.
kit() {
  local expected=$1
  local status
  shift
  local -a command_line
  command_line=("$BASH" "$cli")
  if [ -n "${kit_launch[0]:-}" ]; then
    command_line=("${kit_launch[@]}")
  fi
  PATH="$tool_path" "${command_line[@]}" "$@" > "$log" 2>&1
  status=$?
  if [ "$status" -ne "$expected" ]; then
    printf 'Expected %s, got %s for kit %s\n' "$expected" "$status" "$*" >&2
    cat "$log" >&2 || return 1
    return 1
  fi
}

# Reads log, sets nothing.
reported() {
  grep -Fq -- "$1" "$log"
}

permission_bits() {
  # The first ten mode characters are independent of the file name on BSD and GNU ls.
  # shellcheck disable=SC2012
  ls -ld "$1" | cut -c1-10
}

# Keep paths first for comm, including empty directories and literal link targets.
tree_entries() {
  local path
  find "$@" -type f -exec cksum {} + | awk '{
    digest = $1 " " $2
    sub(/^[0-9]+ +[0-9]+ +/, "")
    print $0 "\tfile " digest
  }' || return 1
  if type -P perl > /dev/null; then
    find "$@" -type l -exec perl -e '
      for my $path (@ARGV) {
        my $target = readlink $path;
        defined $target or die "$path: $!";
        print "$path\tlink $target\n" or die $!;
      }
      close STDOUT or die $!;
    ' {} + -o ! -type f -print
    return $?
  fi
  find "$@" ! -type f -print0 | while IFS= read -r -d '' path; do
    if [ -L "$path" ]; then
      printf '%s\tlink ' "$path" && readlink "$path" || exit 1
    else
      printf '%s\n' "$path" || exit 1
    fi
  done
}

checksum() (
  cd "${1:-$HOME}" || exit 1
  tree_entries . | sort | cksum
)

# Reads root, sets nothing.
copy_checkout() {
  local destination=$1 skill
  shift
  mkdir "$destination" && cp -R "$root/bin" "$root/lib" "$root/rules" "$root/hosts" "$root/LICENSE" "$destination/" || return 1
  if [ "$#" = 0 ]; then
    cp -R "$root/skills" "$destination/"
    return $?
  fi
  mkdir "$destination/skills" || return 1
  for skill in "$@"; do
    cp -R "$root/skills/$skill" "$destination/skills/" || return 1
  done
}

copy_checker() {
  mkdir -p scripts lib && cp "$root/lib/profile-files.sh" lib/ && cp "$root/scripts/check.sh" scripts/
}

# Bash time measures builtins and subshells without starting another process.
time_case() {
  local case_label=$1
  shift
  if [ "${KIT_TEST_TIMING:-}" = 1 ]; then
    local TIMEFORMAT="time %3R ${0##*/} $case_number ${case_label//%/%%}"
    time "$@"
  else
    "$@"
  fi
}

test_mode=${1:-}
failures=0
case_number=0
check() {
  if [ "$test_mode" = --quick ] && [ "${3:-}" != quick ]; then
    return 0
  fi
  local sandbox=$sandbox
  case_number=$((case_number + 1))
  local skip_marker="$sandbox/skip-$case_number"
  # Exercise a linked ancestor even when TMPDIR is already physical.
  case "${0##*/}:$1" in
    install.sh:fresh | vendor.sh:empty | update.sh:update_current | ignore.sh:ignore_linked_home)
      ln -s . "$sandbox/linked" || exit 1
      sandbox="$sandbox/linked/"
      ;;
  esac
  if time_case "$2" run_case "$1"; then
    printf 'ok %02d %s\n' "$case_number" "$2"
  elif [ "$?" = 77 ] && [ -f "$skip_marker" ]; then
    rm "$skip_marker" || exit 1
  else
    printf 'FAIL %02d %s\n' "$case_number" "$2"
    failures=$((failures + 1))
  fi
}

failure_context() {
  local status_line state_folder="$XDG_STATE_HOME/engineering-kit"
  {
    printf 'exit seen=%s expected=%s\nstate %s:\n' "$1" "$2" "$state_folder"
    if [ -d "$state_folder" ]; then
      ls -la "$state_folder" || :
      if [ -f "$state_folder/lock" ]; then
        cat "$state_folder/lock" || :
      fi
    else
      printf '(absent)\n'
    fi
    printf 'stderr (last 20 lines, %s):\n' "$3"
    tail -n 20 "$4" || :
    printf '\ntrap -p PIPE:\n'
    trap -p PIPE
    if [ -r /proc/self/status ]; then
      while IFS= read -r status_line; do
        if [[ "$status_line" = SigIgn:* ]]; then
          printf '%s\n' "$status_line"
          break
        fi
      done < /proc/self/status
    fi
  } >&2
}

# Non-interactive Bash cannot reset signals ignored at startup.
# shellcheck disable=SC2034,SC2016
interrupt_command() {
  local perl_path requested_signal
  if [ "$#" = 0 ]; then
    set -- INT QUIT
  fi
  local -a signals
  signals=()
  while [ "$#" -gt 0 ] && [ "$1" != -- ]; do
    signals+=("$1")
    shift
  done
  if [ "$#" = 0 ]; then
    set -- "$BASH" "$cli"
  else
    shift
  fi
  interrupt_launch=("$@")
  if perl_path=$(type -P perl); then
    interrupt_launch=("$perl_path" -e '$SIG{$_}="DEFAULT" for split / /, shift; exec @ARGV or die $!' "${signals[*]}" "$@")
    return 0
  fi
  for requested_signal in "${signals[@]}"; do
    if ! "$BASH" -c 'trap : "$1"; [[ "$(trap -p "$1")" = *:* ]]' bash "$requested_signal"; then
      printf 'skip %02d %s (inherited ignored %s and perl unavailable)\n' "$case_number" "${signals[*]}" "$requested_signal"
      if [ -n "${skip_marker:-}" ]; then
        : > "$skip_marker" || exit 1
        exit 77
      fi
      return 1
    fi
  done
}

# A killed orphan may still have a PID until its new parent reaps it.
process_stopped() {
  local process_state
  kill -0 "$1" 2> /dev/null || return 0
  process_state=$(ps -p "$1" -o stat= 2> /dev/null) || return 1
  [[ "$process_state" = Z* ]]
}
