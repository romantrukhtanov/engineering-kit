# shellcheck shell=bash

# Reads host_folder, sets executable, config and skills_dir.
read_host_config() {
  local file_text line setting data_env='' default_dir=''
  local folder_pattern='^[a-zA-Z0-9._-]+(/[a-zA-Z0-9._-]+)*$'
  [ -f "$host_folder/host.conf" ] && read_text "$host_folder/host.conf" || return 1
  while IFS= read -r line; do
    line=${line%$'\r'}
    setting=${line#*=}
    case "$line" in
      '' | '#'*) continue ;;
      program=*)
        [ -z "$executable" ] && [[ "$setting" =~ ^[a-zA-Z0-9_][a-zA-Z0-9._-]*$ ]] || return 1
        executable=$setting
        ;;
      data_env=*)
        [ -z "$data_env" ] && [[ "$setting" =~ ^[A-Z_][A-Z0-9_]*$ ]] || return 1
        data_env=$setting
        ;;
      default_dir=* | skills_dir=*)
        [[ "$setting" =~ $folder_pattern && "/$setting/" != */../* && "/$setting/" != */./* ]] || return 1
        if [[ "$line" = default_dir=* ]]; then
          [ -z "$default_dir" ] || return 1
          default_dir=$setting
        else
          [ -z "$skills_dir" ] || return 1
          skills_dir=$setting
        fi
        ;;
      *) return 1 ;;
    esac
  done <<< "$file_text"
  [ -n "$executable" ] || return 1
  if [ -n "$data_env$default_dir$skills_dir" ]; then
    [ -n "$data_env" ] && [ -n "$default_dir" ] && [ -n "$skills_dir" ] || return 1
    config=${!data_env:-$HOME/$default_dir}
  fi
}

# Reads target, host_skill, source_folder, skills, skill_kind and ownership, sets ownership.
host_tool_skill() {
  local skill_issue='' recorded_core='' skill_files=''
  if [ "$skill_kind" = copy ] && [ "$action" != uninstall ]; then
    collect_skill_files "$source_folder/$host_skill" || return 1
  fi
  if ! safe_folder "$skills"; then
    problem "$skills" "unsafe skills folder, $folder_issue"
    return 1
  fi
  if ! manage_skill "$skills/$host_skill"; then
    [ -z "$skill_issue" ] || problem "$skills/$host_skill" "$skill_issue"
    return 1
  fi
}

# Reads target, action and ownership, sets ownership.
host_in_tools() {
  local owner skill_kind path skills source_folder="hosts/$target" host_skill="kit-host-$target"
  local installed=$'\n' failed=0
  if [ "$action" != uninstall ]; then
    while IFS=$'\t' read -r owner skill_kind path; do
      case "$owner:$skill_kind" in
        claude:link | codex:link | antigravity:copy | opencode:link) ;;
        *) continue ;;
      esac
      skills=${path%/*}
      [[ "$installed" != *$'\n'"$skills"$'\n'* ]] || continue
      installed+="$skills"$'\n'
      host_tool_skill || failed=1
    done <<< "$ownership"
    if [ "$action" = install ] && [ "$installed" = $'\n' ]; then
      problem "$host_skill" "no tool installed. Install a tool first (e.g. kit install --target codex), then run kit install --target $target"
      return 1
    fi
  fi
  if [ "$action" != install ]; then
    while IFS=$'\t' read -r owner skill_kind path; do
      [ "$owner" = "$target" ] && [ "${path##*/}" = "$host_skill" ] || continue
      [ "$skill_kind" = link ] || [ "$skill_kind" = copy ] || continue
      skills=${path%/*}
      if [ "$action" = uninstall ]; then
        host_tool_skill || failed=1
      elif [[ "$installed" != *$'\n'"$skills"$'\n'* ]] && { [ -e "$path" ] || [ -L "$path" ]; }; then
        print_status '%s: %s: the kit is no longer installed here. Remove this leftover skill\n' "$target" "$path"
      fi
    done <<< "$ownership"
  fi
  return "$failed"
}

# Reads host_folder, target, selection and ownership, sets ownership.
manage_host() {
  local executable='' config='' skills_dir='' manifest="$host_folder/kit-host-$target/SKILL.md"
  if ! [[ "$target" =~ ^[a-z0-9]+(-[a-z0-9]+)*$ ]] || ! read_host_config; then
    problem "$host_folder/host.conf" 'missing or invalid host.conf, restore the adapter configuration'
    return 1
  fi
  if [ ! -f "$manifest" ]; then
    problem "$manifest" 'missing host skill, restore the adapter folder'
    return 1
  fi
  if [ "$action" = uninstall ] && [[ "$ownership" != *$'\n'"$target"$'\t'* ]]; then
    print_status '%s: nothing recorded\n' "$target"
    return 0
  fi
  if [ -n "$config" ]; then
    manage_target "$config" "$config/AGENTS.md" "$config/$skills_dir" link none
  elif [ "$action" != uninstall ] && [ "$selection" = all ] && ! type -P "$executable" > /dev/null; then
    print_status '%s: skipped, %s not found on PATH\n' "$target" "$executable"
  else
    host_in_tools
  fi
}
