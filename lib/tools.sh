# shellcheck shell=bash

# Sets executable, help, mode, folder_option, model_option and prompt delivery.
tool_facts() {
  executable=$1
  help=(--help)
  mode=()
  folder_option=
  model_option=-m
  prompt_option=
  prompt_argument=0
  case "$1" in
    codex)
      help=(exec --help)
      mode=(exec --sandbox read-only --skip-git-repo-check)
      folder_option=-C
      ;;
    claude)
      mode=(-p --permission-mode plan)
      model_option=--model
      ;;
    antigravity)
      executable=agy
      mode=(--mode plan)
      model_option=--model
      prompt_option=-p
      prompt_argument=1
      ;;
    opencode)
      help=(run --help)
      mode=(run --agent plan)
      prompt_argument=1
      ;;
    *) return 1 ;;
  esac
}

help_flag() {
  local pattern="(^|[^[:alnum:]_-])$2([^[:alnum:]_-]|$)"
  [[ "$1" =~ $pattern ]]
}

# Reads executable and action, sets mode, folder_option and model_option.
opencode_flags() {
  local target=opencode description folder server_flags=''
  if ! description=$("$executable" "${help[@]}" 2>&1); then
    problem 'run --help' 'cannot read help, check opencode run --help'
    return 1
  fi
  if ! help_flag "$description" --agent; then
    problem 'run --help' 'missing --agent, cannot request read-only planning for review-cli and probe'
    return 1
  fi
  if ! help_flag "$description" -m; then
    if help_flag "$description" --model; then
      model_option=--model
    else
      problem 'run --help' 'missing -m and --model for review-cli'
      return 1
    fi
  fi
  if help_flag "$description" --dir; then
    folder_option=--dir
    folder=--dir
  elif help_flag "$description" --standalone; then
    folder='cwd (no --dir)'
    local -a server_options=(--standalone)
    if help_flag "$description" --archived; then
      server_options+=(--archived)
    fi
    mode+=("${server_options[@]}")
    server_flags=", ${server_options[*]}, review policy: read only (not tested)"
    if [ "$action" != probe ] && [ -n "${OPENCODE_CONFIG_CONTENT:-}" ]; then
      problem 'review-cli' 'cannot set read-only policy without replacing OPENCODE_CONFIG_CONTENT'
      return 1
    fi
  else
    problem 'run --help' 'unknown folder support, found neither --dir nor --standalone for review-cli and probe'
    return 1
  fi
  if [ "$action" = doctor ]; then
    print_status 'opencode: run --help: folder %s, planning --agent plan, model %s%s\n' "$folder" "$model_option" "$server_flags"
  fi
}

# Reads executable and resolves it before changing the working folder.
resolve_tool() {
  local command_path
  command_path=$(type -P "$executable") || return 1
  case "$command_path" in
    /*) executable=$command_path ;;
    *) executable="$PWD/$command_path" ;;
  esac
}

# Reads executable, sets version.
tool_version() {
  version=$("$executable" --version 2> /dev/null) || return 1
  version=${version%%$'\n'*}
  version=${version%$'\r'}
  [[ -n "$version" && "$version" != *[[:cntrl:]]* ]]
}

# Reads tool facts and snapshot, sets arguments and input.
tool_arguments() {
  if [ "$tool" = opencode ]; then
    opencode_flags || return 1
  fi
  arguments=("$executable" "${mode[@]}")
  input=$1
  if [ -n "$folder_option" ]; then
    arguments+=("$folder_option" "$snapshot")
  fi
  if [ -n "$3" ]; then
    arguments+=("$model_option" "$3")
  fi
  if [ -n "$prompt_option" ]; then
    arguments+=("$prompt_option")
  fi
  if [ "$prompt_argument" = 1 ]; then
    arguments+=("$2")
    input=/dev/null
  fi
}

# Reads tool and workspace.
tool_diagnostics() {
  tail -n 20 "$workspace/stderr" | LC_ALL=C sed "s/^/$tool: /" >&2
}

signal_group() {
  local leader=$1
  if kill -TERM -- "-$leader" 2> /dev/null; then
    sleep 0.05 || :
    kill -KILL -- "-$leader" 2> /dev/null || :
  fi
}

stop_group() {
  [ -n "$1" ] || return 0
  signal_group "$1"
  wait "$1" 2> /dev/null || :
}

# Reads starting and sets interrupted until cleanup knows the folder and process groups.
tool_interrupt() {
  if [ "$starting" = 1 ]; then
    interrupted=$1
  else
    exit "$1"
  fi
}

# Reads and clears timer and runner.
stop_tool() {
  stop_group "$timer"
  stop_group "$runner"
  timer=
  runner=
}

# Reads action and workspace, clears workspace.
remove_workspace() {
  if [ -n "$workspace" ] && ! rm -rf "$workspace" 2> /dev/null; then
    printf '%s: remove the temporary folder at %s\n' "$action" "$workspace" >&2
    return 1
  fi
  workspace=
}

# Reads action, timer, runner and workspace, releases the probe lock last.
tool_cleanup() {
  # Only the parent owns the workspace and the running process groups.
  [ "$BASH_SUBSHELL" = 0 ] && [ "${BASHPID:-$$}" = "$$" ] || return 0
  local failed=0
  trap '' HUP INT QUIT PIPE TERM
  stop_tool
  remove_workspace || failed=1
  if [ "$action" = probe ]; then
    release_lock
  fi
  [ "$failed" = 0 ] || exit 1
}

# Reads action, initializes shared signal and workspace state for the EXIT trap.
open_workspace() {
  local parent=$1 prefix=$2
  starting=1
  interrupted=0
  runner=
  timer=
  workspace=
  trap 'tool_interrupt 129' HUP
  trap 'tool_interrupt 130' INT
  trap 'tool_interrupt 131' QUIT
  trap 'trap "" PIPE; tool_interrupt 141' PIPE
  trap 'tool_interrupt 143' TERM
  trap tool_cleanup EXIT
  workspace=$(mktemp -d "$parent/kit-$prefix.XXXXXXXX" 2> /dev/null) || {
    printf '%s: set TMPDIR to a writable folder\n' "$action" >&2
    exit 1
  }
  starting=0
  [ "$interrupted" = 0 ] || exit "$interrupted"
}

clear_git_environment() {
  unset GIT_DIR GIT_COMMON_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
}

# Bash 3.2 sets $! to the background subshell's own PID and lacks BASHPID.
tool_group_ready() {
  kill -0 -- "-${BASHPID:-$!}" 2> /dev/null
}

# Reads workspace, snapshot, input, arguments and seconds, sets tool_issue and process groups.
run_tool() {
  local status=1 completion=''
  tool_issue=
  # Give each background job its own process group, including its descendants.
  starting=1
  set -m || {
    printf '%s: enable Bash job control and retry\n' "$action" >&2
    exit 1
  }
  # Bash can warn about a redundant setpgid before applying the child's redirections.
  {
    (
      if ! tool_group_ready; then
        printf 'Cannot start tool process group, check Bash job control\n' >&2
        exit 1
      fi
      leader=${BASHPID:-$!}
      set +m
      trap : TERM
      clear_git_environment
      cd "$snapshot" && { "${arguments[@]}" 2> "$workspace/stderr"; } 2> /dev/null
      status=$?
      # Only one of the leader and timer can create the result file.
      set -C
      if : 2> /dev/null > "$workspace/result"; then
        printf '%s\n' "$status" 2> /dev/null > "$workspace/status" || :
        # Stop any descendants while we still own the group ID.
        signal_group "$leader"
        exit "$status"
      fi
      # Pin the group through TERM, even if the timer cannot write its status.
      if [ -f "$workspace/result" ]; then
        command sleep 1 || :
      else
        signal_group "$leader"
      fi
      exit 1
    ) 2> "$workspace/stderr" < "$input" > "$workspace/answer" &
    runner=$!
    (
      set +m
      signal=USR1
      if tool_group_ready && sleep "$seconds"; then
        signal=ALRM
      fi
      set -C
      if : > "$workspace/result"; then
        # Stopping the runner wakes wait without interrupting Bash's stdio.
        printf '%s\n' "$signal" > "$workspace/status" || :
        signal_group "$runner"
      elif [ ! -e "$workspace/result" ]; then
        signal_group "$runner"
      fi
    ) &
    timer=$!
  } 2> /dev/null
  set +m
  starting=0
  [ "$interrupted" = 0 ] || exit "$interrupted"
  wait "$runner" 2> /dev/null || :
  if [ -f "$workspace/status" ]; then
    IFS= read -r completion < "$workspace/status" || completion=
  fi
  if [ "$completion" = ALRM ] || [ "$completion" = USR1 ]; then
    wait "$timer" 2> /dev/null || :
    if [ "$completion" = ALRM ]; then
      tool_issue='timeout, increase --timeout and retry'
    else
      tool_issue='cannot start timer, check job control, sleep and --timeout'
    fi
  else
    stop_group "$timer" 2> /dev/null
    if [ -z "$completion" ]; then
      tool_issue='cannot read tool status, check free space in TMPDIR'
    else
      status=$completion
    fi
  fi
  runner=
  timer=
  rm -f "$workspace/result" "$workspace/status" || return 1
  [ -z "$tool_issue" ] && [ "$status" = 0 ]
}
