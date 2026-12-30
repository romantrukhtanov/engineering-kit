# shellcheck shell=bash

start='<!-- engineering-kit:start -->'
end='<!-- engineering-kit:end -->'

# Reads target, sets interrupted so vendor can finish its journal before rollback.
problem() {
  if ! printf '%s: %s: %s\n' "$target" "$1" "$2" >&2 2> /dev/null; then
    if [ "$target" = vendor ]; then
      exec 2> /dev/null
      interrupted=141
    else
      exit 1
    fi
  fi
  return 1
}

# Reads state, sets folder_issue. Vendor and backup trees must stay self-contained.
safe_folder() {
  local folder=$1 boundary=${2:-} parent
  folder_issue="invalid folder path $folder"
  case "$folder/" in
    *$'\t'* | *$'\n'* | */../*) return 1 ;;
    /*) ;;
    *) return 1 ;;
  esac
  if [ -n "$boundary" ]; then
    if [ "$folder" = "$boundary" ]; then
      return 0
    fi
    [[ "$folder" = "$boundary/"* ]] || return 1
  elif [ "$folder" = "$HOME" ] || [ "$folder" = / ]; then
    return 0
  fi
  parent=${folder%/*}
  safe_folder "${parent:-/}" "$boundary" || return 1
  if [ -L "$folder" ]; then
    folder_issue="linked folder $folder"
    [ -z "$boundary" ] || return 1
    if [[ "$folder" = "$state/"* ]]; then
      folder_issue="linked backup folder $folder"
      return 1
    fi
    folder_issue="broken folder link or link loop at $folder"
    [ -d "$folder" ] || return 1
  fi
  folder_issue="$folder is not a directory"
  [ ! -e "$folder" ] || [ -d "$folder" ]
}

# Resolve existing parents physically and retain the suffix that mkdir will create.
resolve_destination() {
  local path=$1 suffix='' destination depth=0 parent
  if [[ "$path" != /* ]]; then
    rules_issue='use an absolute file path'
    return 1
  fi
  while :; do
    case "$path" in
      *$'\t'* | *$'\n'*)
        rules_issue='remove tabs and newlines from the destination path'
        return 1
        ;;
    esac
    if [ -z "$suffix" ] && [[ "$path" = */ ]]; then
      rules_issue='not a regular file, choose a path without a trailing slash'
      return 1
    fi
    if [ -d "$path" ]; then
      if ! parent=$(cd -P "$path" && pwd -P && printf .); then
        rules_issue="cannot enter folder $path, check permissions"
        return 1
      fi
      parent=${parent%$'\n.'}
      if [[ "$parent" = *$'\n'* || "$parent" = *$'\t'* ]]; then
        rules_issue='remove tabs and newlines from the destination path'
        return 1
      fi
      rules_file="${parent%/}$suffix"
      destination_parent=$parent
      return 0
    fi
    if [ -L "$path" ]; then
      depth=$((depth + 1))
      if [ "$depth" -gt 40 ]; then
        rules_issue="link loop or more than 40 links at $path, repair the link"
        return 1
      fi
      if ! destination=$(readlink "$path" && printf .); then
        rules_issue="cannot read link $path, check permissions"
        return 1
      fi
      destination=${destination%$'\n.'}
      case "$destination" in
        /*) path=$destination ;;
        *) path="${path%/*}/$destination" ;;
      esac
    else
      if [ -n "$suffix" ] && [ -e "$path" ]; then
        rules_issue="$path is not a directory, choose a folder"
        return 1
      fi
      if [[ "$path" = */.. || "$path" = */. ]]; then
        rules_issue="cannot resolve $path, create its parent first"
        return 1
      fi
      if [ -n "${path##*/}" ]; then
        suffix="/${path##*/}$suffix"
      fi
      path=${path%/*}
      path=${path:-/}
    fi
  done
}

# Reads target and rules, sets rules_file, destination_parent and rules_issue.
check_destination() {
  resolve_destination "$rules" || return 1
  if [ "$rules_file" != "$rules" ]; then
    print_status '%s: %s resolves to %s\n' "$target" "$rules" "$rules_file"
  fi
  if ! safe_file "$rules_file" || [ -d "$rules" ]; then
    rules_issue='not a regular file, choose a regular file or a link to one'
    return 1
  fi
}

safe_file() {
  [ ! -L "$1" ] && { [ ! -e "$1" ] || [ -f "$1" ]; }
}

# Reads nothing, sets file_text.
read_text() {
  local contents
  contents=$(cat "$1" && printf .) || return 1
  file_text=${contents%.}
  printf '%s' "$file_text" | cmp -s - "$1"
}

file_mode() {
  local mode
  if ! mode=$(stat -f '%Lp' "$1" 2> /dev/null) || ! [[ "$mode" =~ ^[0-7]+$ ]]; then
    mode=$(stat -c '%a' "$1") || return 1
  fi
  printf '%s\n' "$mode"
}

# Reads nothing, sets rules_issue, file_text, original.
read_rules_file() {
  local rules_file=$1 mode
  mode=$(file_mode "$rules_file") || return 1
  if [ ! -w "$rules_file" ] || (((8#$mode & 0222) == 0)); then
    rules_issue='read-only rules file, check write permissions'
    return 1
  fi
  read_text "$rules_file" || return 1
  original=$file_text
}

# Reads target, sets nothing.
io_problem() {
  local retry="kit $action --target $target"
  if [ "$target" = git ] || [ "$target" = init ] || [ "$target" = selection ]; then
    retry="kit $action"
  elif [ "$target" = vendor ]; then
    retry='kit vendor'
    if [ "$vendor_mode" = remove ]; then
      retry+=' --remove'
    fi
  fi
  problem "$1" "cannot $2, check free space, make the parent folder writable and run $retry again"
}

# Reads target, sets nothing.
remove_file() {
  if [ "$dry_run" = 1 ]; then
    [ -e "$1" ] || [ -L "$1" ] || return 0
    if ! writable_parent "$1"; then
      io_problem "$1" 'remove file'
      return 1
    fi
    plan_change remove "$1"
    return $?
  fi
  rm -f "$1" 2> /dev/null || io_problem "$1" 'remove file'
}

# Reads target, checks the destination before staging or planning a write.
write_text() {
  local path=$1 verb=create
  if ! planned_removal "$path" && ! safe_file "$path"; then
    problem "$path" 'cannot write, move the link or non-file away'
    return 1
  fi
  if [ "$target" != vendor ] && [ ! -d "${path%/*}" ]; then
    make_folder "${path%/*}" || return 1
  fi
  if [ "$dry_run" = 1 ]; then
    if ! writable_parent "$path"; then
      io_problem "$path" 'write temporary file'
      return 1
    fi
    if [ -f "$path" ] && ! planned_removal "$path"; then
      if [ -z "${3:-}" ] && printf '%s' "$2" | cmp -s - "$path"; then
        return 0
      fi
      verb=update
    fi
    plan_change "$verb" "$path"
    return $?
  fi
  local candidate modified now
  for candidate in "${path%/*}"/.kit.????????; do
    [ -f "$candidate" ] && [ ! -L "$candidate" ] && [[ "${candidate##*/}" =~ ^\.kit\.[[:alnum:]]{8}$ ]] || continue
    [[ "${reported_copies:-}" != *$'\n'"$candidate"$'\n'* ]] || continue
    if ! modified=$(stat -f '%m' "$candidate" 2> /dev/null) || ! [[ "$modified" =~ ^[0-9]+$ ]]; then
      modified=$(stat -c '%Y' "$candidate") || continue
    fi
    now=$(date +%s) || continue
    [[ "$modified" =~ ^[0-9]+$ && "$now" =~ ^[0-9]+$ ]] && [ "$((now - modified))" -gt 60 ] || continue
    # Neither the random name nor matching bytes prove ownership.
    print_status 'Cannot verify temporary file, leaving %s\n' "$candidate"
    reported_copies+=$'\n'"$candidate"$'\n'
  done
  atomic_write "$@"
}

# Reads target and caller_mask, sets nothing.
atomic_write() (
  local path=$1 contents=$2 mode pending_file
  trap '' PIPE
  if [ "$target" = vendor ]; then
    trap '' HUP INT QUIT TERM
  fi
  umask 077 || return 1
  if ! pending_file=$(mktemp "${path%/*}/.kit.XXXXXXXX" 2> /dev/null); then
    io_problem "$path" 'write temporary file'
    return 1
  fi
  trap 'remove_file "$pending_file" || exit 1' EXIT
  if [ -n "${3:-}" ]; then
    if ! cp "$3" "$pending_file" 2> /dev/null; then
      io_problem "$path" "write copy of $3"
      return 1
    fi
  else
    if ! printf '%s' "$contents" 2> /dev/null > "$pending_file"; then
      io_problem "$path" 'write file'
      return 1
    fi
  fi
  mode=
  if [ -f "$path" ]; then
    if ! mode=$(file_mode "$path"); then
      io_problem "$path" 'read file permissions'
      return 1
    fi
  elif [[ "$target" = vendor || "$target" = init ]]; then
    local source_mode=0
    if [ -n "${3:-}" ] && ! source_mode=$(file_mode "$3"); then
      io_problem "$3" 'read source permissions'
      return 1
    fi
    printf -v mode '%o' "$(((0666 | (8#$source_mode & 0111)) & ~8#$caller_mask))"
  fi
  if [ -n "$mode" ] && ! chmod "$mode" "$pending_file" 2> /dev/null; then
    io_problem "$path" 'preserve file permissions'
    return 1
  fi
  if ! mv -f "$pending_file" "$path" 2> /dev/null; then
    io_problem "$path" 'rename temporary file'
    return 1
  fi
  trap - EXIT
)

# Reads original, start and end, sets before, block, after.
split_block() {
  local line marker phase=before fence='' delimiter suffix
  local fence_pattern='^ {0,3}(`{3,}|~{3,})(.*)$'
  while IFS= read -r line; do
    marker=${line%$'\r'}
    if [[ "$start" != '# '* && "$marker" =~ $fence_pattern ]]; then
      delimiter=${BASH_REMATCH[1]}
      suffix=${BASH_REMATCH[2]}
      if [ -z "$fence" ]; then
        if [[ "$delimiter" = '~'* || "$suffix" != *'`'* ]]; then
          fence=$delimiter
        fi
      elif [[ "$delimiter" = "$fence"* && "$suffix" =~ ^[[:blank:]]*$ ]]; then
        fence=
      fi
    fi
    if [ -n "$fence" ]; then
      marker=
    fi
    if [ "$marker" = "$start" ]; then
      [ "$phase" = before ] || return 1
      phase=block
    elif [ "$marker" = "$end" ] && [ "$phase" != block ]; then
      return 1
    fi
    case "$phase" in
      before) before+="$line"$'\n' ;;
      block) block+="$line"$'\n' ;;
      after) after+="$line"$'\n' ;;
    esac
    if [ "$marker" = "$end" ]; then
      phase=after
    fi
  done <<< "$original"
  # The here-string supplies one extra LF.
  case "$phase" in
    block) return 1 ;;
    before) before=${before%$'\n'} ;;
    after)
      if [ -n "$after" ]; then
        after=${after%$'\n'}
      else
        block=${block%$'\n'}
      fi
      ;;
  esac
}

# Reads original, start and end, sets expected, file_text.
expected_block() {
  local body=${1:-}
  if [ -z "$body" ]; then
    read_text "$root/rules/core.md" || return 1
    body=${file_text%$'\n'}
  fi
  expected="$start"$'\n'"$body"$'\n'"$end"$'\n'
  if [[ "$original" = *$'\r\n'* ]]; then
    expected=${expected//$'\n'/$'\r\n'}
  fi
}

# Count files selectable by the copy traversal before any writes.
count_skill_files() {
  local child
  for child in "$1"/*; do
    skill_candidate "$child" || continue
    if [ -L "$child" ] || { [ ! -d "$child" ] && [ ! -f "$child" ]; }; then
      printf '%s: restore the skill and remove links or special files\n' "$child" >&2
      return 1
    elif [ -d "$child" ]; then
      count_skill_files "$child" || return 1
    else
      matched_files=$((matched_files + 1))
    fi
  done
}

# Reads root, sets skill_files for the whole copy operation.
collect_skill_files() {
  if [ -L "$root/$1" ]; then
    printf '%s: remove the linked skill folder\n' "$1" >&2
    return 1
  fi
  skill_files=$(source_files "$root" skill "$1") || return 1
  skill_files=$'\n'"$skill_files"$'\n'
  [ -e "$root/.git" ] || return 0
  local folder filename counted_path='' expected_files=0 matched_files=0
  local -a folders=("$root/$1")
  if [ "$1" = skills ]; then
    folders=("$root"/skills/kit-*)
  fi
  for folder in "${folders[@]}"; do
    [ -d "$folder" ] || continue
    if ! skill_candidate "$folder" && { [ -f "$folder/SKILL.md" ] || [ "$skill_files" = $'\n\n' ]; }; then
      printf '%s: kit files in %s are not tracked by git in this clone. Track the folder with git add or remove it\n' "$root" "${folder#"$root/"}" >&2
      return 1
    fi
    if skill_candidate "$folder"; then
      count_skill_files "$folder" || return 1
    fi
  done
  while IFS= read -r filename; do
    [ -n "$filename" ] && [ "$filename" != "$counted_path" ] || continue
    counted_path=$filename
    if [ "$1" != skills ] || [[ "$filename" = skills/kit-*/* ]]; then
      expected_files=$((expected_files + 1))
    fi
  done <<< "$skill_files"
  if [ "$matched_files" != "$expected_files" ]; then
    printf '%s: matched %s of %s tracked files, check filename case against git\n' "$root/$1" "$matched_files" "$expected_files" >&2
    return 1
  fi
}

# Directories are represented by the selected files under them.
source_candidate() {
  local relative=${1#"$root/"}
  [[ "$relative" != *$'\n'* ]] &&
    [[ "$2" = *$'\n'"$relative"$'\n'* || "$2" = *$'\n'"$relative/"* ]]
}

skill_candidate() {
  source_candidate "$1" "$skill_files"
}

# Do not follow a replacement symlink during a recursive comparison.
plain_tree() {
  local unusual
  [ -d "$1" ] && [ ! -L "$1" ] || return 1
  unusual=$(find "$1" ! -type f ! -type d -print) || return 1
  [ -z "$unusual" ]
}

# Avoid starting Perl for every vendor file when native SHA-256 is available.
digest() {
  local output
  if type -P sha256sum > /dev/null; then
    output=$(sha256sum) || return 1
  else
    output=$(shasum -a 256) || return 1
  fi
  printf '%s\n' "${output%% *}"
}

# Use the same physical project key for task notes and profile settings.
project_storage() {
  local project_root=$1 path_hash
  [[ "${HOME:-}" = /* && "$HOME" != / ]] || return 1
  project_root=$(cd -P -- "$project_root" && /bin/pwd -P) || return 1
  path_hash=$(printf '%s' "$project_root" | digest) || return 1
  [[ "$path_hash" =~ ^[0-9a-f]{64}$ ]] || return 1
  printf '%s/.kit/projects/%s-%s\n' "$HOME" "${project_root##*/}" "${path_hash:0:16}"
}
