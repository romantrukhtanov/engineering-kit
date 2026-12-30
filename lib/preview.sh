# shellcheck shell=bash

change_count=0
planned_paths=$'\n'
removed_paths=$'\n'
scratch=
claude_block=

# Reads scratch and change_count from the preview process.
# shellcheck disable=SC2329
finish_preview() {
  local status=$?
  trap '' HUP INT QUIT PIPE TERM
  if [ -n "$scratch" ]; then
    rm -rf "$scratch" || status=1
  fi
  if [ "$status" = 141 ] || [ "${preview_lock_failed:-0}" = 1 ]; then
    exit "$status"
  fi
  case "$change_count" in
    0) printf 'Nothing would change.\n' ;;
    1) printf '1 change would be made.\n' ;;
    *) printf '%s changes would be made.\n' "$change_count" ;;
  esac 2> /dev/null || status=1
  exit "$status"
}

start_preview() {
  trap finish_preview EXIT
  trap 'trap "" PIPE; exit 141' PIPE
  trap 'exit 129' HUP
  trap 'exit 130' INT
  trap 'exit 131' QUIT
  trap 'exit 143' TERM
  local parent
  if ! parent=$(cd -P "${TMPDIR:-/tmp}" && pwd -P) ||
    ! scratch=$(mktemp -d "$parent/kit-preview.XXXXXXXX"); then
    printf '%s: set TMPDIR to a writable folder\n' "$action" >&2
    return 1
  fi
}

# Count a persistent path once, even when recording many owners.
plan_change() {
  local path=$2
  if [[ "$path" != /* ]]; then
    path="$PWD/$path"
  fi
  if [ "$1" = remove ]; then
    removed_paths+="$path"$'\n'
  elif [[ "$removed_paths" = *$'\n'"$path"$'\n'* ]]; then
    removed_paths=${removed_paths/$'\n'"$path"$'\n'/$'\n'}
  elif [[ "$planned_paths" = *$'\n'"$path"$'\n'* ]]; then
    return 0
  fi
  planned_paths+="$path"$'\n'
  change_count=$((change_count + 1))
  print_status 'would %s %s%s\n' "$1" "$path" "${3:-}"
}

planned_removal() {
  local path=$1
  if [[ "$path" != /* ]]; then
    path="$PWD/$path"
  fi
  [[ "$removed_paths" = *$'\n'"$path"$'\n'* ]]
}

empty_folder() {
  local child
  for child in "$1"/* "$1"/.[!.]* "$1"/..?*; do
    [ -e "$child" ] || [ -L "$child" ] || continue
    planned_removal "$child" || return 1
  done
}

# Limit the diff inputs themselves to the managed blocks.
rules_diff() {
  local path=$1 replacement=$2 status original='' file_text before='' block='' after=''
  [ "$dry_run" = 1 ] || return 0
  if [ "$target" = opencode ]; then
    if [ "$recorded_index" != -1 ]; then
      print_status -- '- instructions: %s\n' "$recorded_core"
    fi
    if [ "$action" = install ]; then
      print_status '+ instructions: %s\n' "$core"
    fi
    return 0
  fi
  if [ -f "$path" ]; then
    read_text "$path" || return 1
    original=$file_text
    split_block || return 1
  fi
  printf '%s' "$block" > "$scratch/old" || return 1
  original=$replacement
  before='' block='' after=''
  split_block && printf '%s' "$block" > "$scratch/new" || return 1
  diff -u -L "$path" -L "$path" "$scratch/old" "$scratch/new"
  status=$?
  if [ "$status" -gt 1 ]; then
    printf '%s: cannot show changes to %s, check diff and TMPDIR\n' "$action" "$path" >&2
    return 1
  fi
}

# A newly planned parent already passed its own check.
writable_parent() {
  local parent=${1%/*}
  if [ "$parent" = "$1" ]; then
    parent=.
  fi
  local attempt
  for ((attempt = 0; attempt < 3; attempt++)); do
    while [ ! -d "${parent:-/}" ]; do
      if [[ "$planned_paths" = *$'\n'"$parent"$'\n'* ]]; then
        return 0
      fi
      if [ -e "$parent" ] || [ -L "$parent" ]; then
        # A concurrent mkdir may have created this component since the loop test.
        [ -d "$parent" ] || return 1
        break
      fi
      if [[ "$parent" = */* ]]; then
        parent=${parent%/*}
      else
        parent=.
      fi
    done
    [ -w "${parent:-/}" ] && [ -x "${parent:-/}" ] && return 0
    [ ! -d "${parent:-/}" ] || return 1
  done
  return 1
}

# Reads target, creates one vendor folder or the missing personal parents.
make_folder() {
  local folder=$1
  if [ "$dry_run" = 1 ]; then
    if [ -d "$folder" ] && ! planned_removal "$folder"; then
      return 0
    fi
    if [[ "$folder" = /*/* ]] && [ "$target" != vendor ]; then
      make_folder "${folder%/*}" || return 1
    fi
    writable_parent "$folder" && plan_change 'create folder' "$folder" && return 0
  elif [ "$target" = vendor ]; then
    mkdir "$folder" 2> /dev/null && return 0
  elif [ -d "$folder" ] || mkdir -p "$folder" 2> /dev/null; then
    return 0
  fi
  io_problem "$folder" 'create folder'
}

# Reads tree_mode, sets copy_changed or records the preview.
tree_difference() {
  if [ "$tree_mode" = compare ]; then
    copy_changed=1
  else
    plan_change "$@"
  fi
}

# Report the persistent differences of an atomic tree replacement.
plan_tree() {
  local source=$1 path=$2 child name comparison
  if [ -d "$path" ] && [ ! -L "$path" ]; then
    for child in "$path"/*; do
      name=${child##*/}
      if [ -z "$source" ] || ! skill_candidate "$source/$name"; then
        plan_tree '' "$child" || return 1
      fi
    done
  fi
  if [ -z "$source" ]; then
    tree_difference remove "$path"
    return $?
  fi
  if [ -d "$source" ]; then
    if [ ! -d "$path" ]; then
      tree_difference 'create folder' "$path" || return 1
    fi
    for child in "$source"/*; do
      skill_candidate "$child" || continue
      plan_tree "$child" "$path/${child##*/}" || return 1
    done
  else
    if [ -f "$path" ] && [ ! -L "$path" ]; then
      cmp -s "$source" "$path"
      comparison=$?
      [ "$comparison" != 0 ] || return 0
      [ "$comparison" = 1 ] || return 1
    fi
    [ -r "$source" ] && tree_difference copy "$path"
  fi
}

walk_tree() {
  local status tree_mode=$3
  local nullglob=0 dotglob=0
  shopt -q nullglob && nullglob=1
  shopt -q dotglob && dotglob=1
  shopt -s nullglob dotglob
  plan_tree "$1" "$2"
  status=$?
  [ "$nullglob" = 1 ] || shopt -u nullglob
  [ "$dotglob" = 1 ] || shopt -u dotglob
  return "$status"
}

preview_tree() {
  writable_parent "$2" && walk_tree "$1" "$2" preview
}
