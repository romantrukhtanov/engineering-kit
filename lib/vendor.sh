# shellcheck shell=bash

enter_working_tree() {
  local path=$1 ancestor toplevel
  if [ "$path" != . ]; then
    case "/$path/" in
      */../* | */./*) return 1 ;;
    esac
  fi
  while [[ "$path" = */ && "$path" != / ]]; do
    path=${path%/}
  done
  ancestor=$path
  while [ -n "$ancestor" ]; do
    [ "$ancestor" != "$HOME" ] || break
    [ ! -L "$ancestor" ] || return 1
    [[ "$ancestor" = */* ]] || break
    ancestor=${ancestor%/*}
  done
  [ -d "$path" ] || return 1
  cd -P "$path" || return 1
  case "$PWD" in
    *$'\n'* | *$'\t'*) return 1 ;;
  esac
  toplevel=$(git -C "$PWD" rev-parse --show-toplevel 2> /dev/null) || return 1
  [ "$PWD" = "$toplevel" ]
}

profile_path() {
  [[ "$1" = docs || "$1" = docs/* || "$1" = tooling || "$1" = tooling/* ]]
}

allowed_vendor_path() {
  local path_status=0 case_sensitive=1
  if shopt -q nocasematch; then
    case_sensitive=0
  fi
  shopt -s nocasematch
  case "/$1/" in
    /docs/architecture.md/* | */.git/* | /.agents/engineering-kit.tsv/*) path_status=1 ;;
    /.agents/engineering-kit-LICENSE/*)
      [ "$1" = .agents/engineering-kit-LICENSE ] || path_status=1
      ;;
  esac
  case "${starter_paths:-}" in
    *$'\n'"$1"$'\n'*) path_status=1 ;;
  esac
  if [ "$case_sensitive" = 1 ]; then
    shopt -u nocasematch
  fi
  return "$path_status"
}

valid_entry() {
  local kind=$1 path=$2 checksum=$3
  local skill_pattern='^\.(agents|claude)/skills/kit-[a-z0-9-]+(/[^/]+)*$'
  allowed_vendor_path "$path" || return 1
  case "/$path/" in
    *//* | */../* | */./*) return 1 ;;
  esac
  case "$kind" in
    presets)
      [ "$path" = profiles#presets ] && [ "$checksum" = - ]
      return $?
      ;;
    profile)
      [[ "$path" = profiles/* ]] && valid_profile "${path#profiles/}" && [[ "$checksum" =~ ^[1-9][0-9]{0,8}$ ]]
      return $?
      ;;
    project)
      [[ "$path" = *#project ]] && valid_entry block "${path%#project}" "$checksum"
      return $?
      ;;
    rule:*)
      [[ "$kind" =~ ^rule:[a-z0-9-]+(,[a-z0-9-]+)*$ && ("$path" = docs/?* || "$path" = tooling/?*) ]] || return 1
      ;;
    folder)
      [ "$checksum" = - ] || return 1
      case "$path" in
        docs | docs/?* | tooling | tooling/?* | .agents | .agents/skills | .claude | .claude/skills) return 0 ;;
      esac
      [[ "$path" =~ $skill_pattern ]]
      return $?
      ;;
    block | created)
      case "$path" in
        AGENTS.md) ;;
        AGENTS.override.md | CLAUDE.md | .claude/CLAUDE.md) [ "$kind" = block ] || return 1 ;;
        *) return 1 ;;
      esac
      ;;
    backup)
      [[ "$path" =~ ^\.agents/\.kit\.[[:alnum:]]{8}$ ]] || return 1
      ;;
    file)
      [ "$path" = .agents/engineering-kit-LICENSE ] ||
        [[ "$path" =~ $skill_pattern && "$path" = */skills/kit-*/* ]] || return 1
      ;;
    *) return 1 ;;
  esac
  [[ "$checksum" =~ ^[0-9a-f]{64}$ ]]
}

# Reads manifest, sets records, recorded_revision.
read_manifest() {
  local file_text line kind path checksum
  safe_file "$manifest" || return 1
  [ -e "$manifest" ] || return 0
  read_text "$manifest" && [[ "$file_text" = *$'\n' ]] || return 1
  recorded_revision=${file_text%%$'\n'*}
  [[ "$recorded_revision" =~ ^revision[[:blank:]](unknown|[0-9a-f]{40}|[0-9a-f]{64})$ ]] || return 1
  file_text=${file_text#*$'\n'}
  while [ -n "$file_text" ]; do
    line=${file_text%%$'\n'*}
    file_text=${file_text#*$'\n'}
    IFS=$'\t' read -r kind path checksum <<< "$line" || return 1
    [ "$line" = "$kind"$'\t'"$path"$'\t'"$checksum" ] && valid_entry "$kind" "$path" "$checksum" || return 1
    [[ "$records" != *$'\t'"$path"$'\t'* ]] || return 1
    case "$kind" in
      profile) recorded_profiles+=" ${path#profiles/}" ;;
      presets) recorded_tooling=1 ;;
      rule:*)
        has_profiles=1
        # Older manifests only recorded the preset files.
        if [[ "$path" = tooling/* ]]; then
          recorded_tooling=1
        fi
        ;;
      project) has_profiles=1 ;;
    esac
    records+="$line"$'\n'
  done
}

# Reads records, sets kind, checksum.
lookup() {
  local entry_kind entry_path entry_checksum
  kind=
  checksum=
  while IFS=$'\t' read -r entry_kind entry_path entry_checksum; do
    if [ "$entry_path" = "$1" ]; then
      kind=$entry_kind
      checksum=$entry_checksum
      break
    fi
  done <<< "$records"
}

# Reads nothing, sets updated_records.
remember() {
  updated_records+="$1"$'\t'"$2"$'\t'"$3"$'\n'
}

# Reads target, sets failed.
conflict() {
  problem "$1" "$2"
  failed=1
}

# Reads target, sets failed.
stale() {
  conflict "$1" 'missing or stale, run kit vendor on this repository'
}

# Reads target, checksum, kind, block_digest, sets failed, updated_records.
check_block() {
  local path=$1
  if [ -z "$kind" ]; then
    conflict "$path" 'unrecorded block, review or delete it by hand'
    return 1
  fi
  if [ -n "$checksum" ] && [ "$block_digest" != "$checksum" ]; then
    conflict "$path" 'modified block kept, save your edits and restore or delete the block'
    remember "$kind" "$path" "$checksum"
    return 1
  fi
}

# Reads path, selected and block text, sets updated_records and queued rules changes.
plan_rules_change() {
  local replacement delete=0
  replacement="$before$expected$outside"
  if [ "$selected" = yes ]; then
    if [ "$expected" != "$block" ]; then
      block_digest=$(printf '%s' "$expected" | digest) || return 1
    fi
    remember "${kind:-block}" "$path" "$block_digest"
  elif [ "$kind" = created ] && [ -z "$replacement" ]; then
    delete=1
  fi
  if [ "$original" != "$replacement" ] || [ "$delete" = 1 ]; then
    if [ "$vendor_mode" = check ]; then
      stale "$path"
      return 0
    fi
    rules_paths[rules_count]=$path
    rules_contents[rules_count]=$replacement
    delete_rules[rules_count]=$delete
    rules_count=$((rules_count + 1))
  fi
}

split_rules() {
  split_block || return 1
  if [ -z "$block" ]; then
    after=$before
    before=
  fi
  if [ "$has_profiles" = 1 ]; then
    split_project
  fi
}

# Reads records and target, sets failed, updated_records and queued rules changes.
plan_rules() {
  local path=$1 selected=$2 kind checksum original='' file_text before='' block='' after='' expected=''
  local rules_issue='check the file contents and permissions'
  local block_digest outside keep_rules_file=0
  local project_block='' project_first=0 project_prefix='' project_suffix=''
  lookup "$path"
  if [ "$vendor_mode" = partial ]; then
    [ -n "$kind" ] || return 0
    selected=yes
  fi
  if [ "$selected" = no ] && [ -z "$kind" ]; then
    return 0
  fi
  if ! safe_file "$path"; then
    problem "$path" 'move the link or non-file away'
    return 1
  fi
  if [ -f "$path" ]; then
    if ! read_rules_file "$path"; then
      problem "$path" "$rules_issue"
      return 1
    fi
  elif [ "$selected" = no ]; then
    return 0
  elif [ "$vendor_mode" = partial ]; then
    if [ "$path" = AGENTS.md ]; then
      stale "$path"
      return 1
    fi
    return 0
  else
    kind=created
  fi
  if ! split_rules; then
    problem "$path" 'damaged markers, use one matching pair per block and keep core and project rules separate'
    return 1
  fi
  if [ "$vendor_mode" = partial ]; then
    expected=$block
  elif [ "$selected" = yes ]; then
    expected_block || return 1
  fi
  if [ -n "$block" ]; then
    block_digest=$(printf '%s' "$block" | digest) || return 1
    if ! check_block "$path"; then
      if [ "$has_profiles" = 1 ]; then
        [ "$vendor_mode" = remove ] || return 1
        lookup "$path#project"
        if [ -n "$kind" ]; then
          remember "$kind" "$path#project" "$checksum"
        fi
      fi
      return 0
    fi
  fi
  outside=$after
  if [ "$has_profiles" = 1 ]; then
    plan_project || return 1
    if [ "$keep_rules_file" = 1 ]; then
      remember "$kind" "$path" "$checksum"
      return 0
    fi
  fi
  if [ "$vendor_mode" = partial ] && [ -z "$block" ]; then
    stale "$path"
    return 1
  fi
  plan_rules_change
}

# The caller defers signals until it records the result of this step.
vendor_step() {
  if [ "$dry_run" = 1 ]; then
    "$@"
  else
    (
      trap '' HUP INT QUIT PIPE TERM
      "$@"
    )
  fi
}

# Called only inside the command substitution that captures the name.
new_backup() {
  trap '' HUP INT QUIT PIPE TERM
  mktemp .agents/.kit.XXXXXXXX 2> /dev/null
}

# Reads manifest and target, sets backup and reported_copies.
backup_file() {
  if [ "$dry_run" = 1 ]; then
    writable_parent "$manifest" || io_problem "$manifest" "write temporary backup for $1"
    return $?
  fi
  if ! backup=$(new_backup); then
    io_problem "$manifest" "write temporary backup for $1"
    return 1
  fi
  local mode
  if ! mode=$(file_mode "$1") || ! cat "$1" > "$backup" 2> /dev/null ||
    ! chmod "$mode" "$backup" 2> /dev/null; then
    io_problem "$backup" "write backup of $1"
    vendor_step remove_file "$backup" || return 1
    return 1
  fi
  reported_copies+=$'\n'"$PWD/$backup"$'\n'
}

# Reads manifest, vendor_mode, target, writes, sets writes, changed.
vendor_write() {
  local path=$1 backup=new
  if [ "$journal" = 1 ] && [ -f "$path" ]; then
    backup_file "$path" || return 1
  fi
  if ! write_text "$PWD/$path" "$2" "${3:-}"; then
    if [ "$backup" != new ]; then
      vendor_step remove_file "$backup" || return 1
    fi
    return 1
  fi
  if [ "$journal" = 1 ]; then
    writes="$backup"$'\t'"$path"$'\n'"$writes"
  fi
  changed=1
}

# Reads records, target, sets failed, changed, writes, updated_records.
vendor_rules() {
  local agents=no override=no claude=no nested=no rules_count=0 position path
  local -a rules_paths rules_contents delete_rules
  if [ "$vendor_mode" != remove ] && [ "$vendor_mode" != partial ]; then
    agents=yes
    if [ -s AGENTS.override.md ]; then
      override=yes
    fi
    if [ -e CLAUDE.md ] || [ -L CLAUDE.md ]; then
      claude=yes
    elif [ -e .claude/CLAUDE.md ] || [ -L .claude/CLAUDE.md ]; then
      nested=yes
    elif [ -f CLAUDE.local.md ]; then
      printf '%s\n' 'vendor: Claude Code will not read the rules in this repository until a CLAUDE.md exists. To fix this, create a CLAUDE.md and run kit vendor again.' >&2 2> /dev/null || return 1
    fi
  fi
  plan_rules AGENTS.md "$agents" && plan_rules AGENTS.override.md "$override" &&
    plan_rules CLAUDE.md "$claude" && plan_rules .claude/CLAUDE.md "$nested" || return 1
  if [ "$vendor_mode" != remove ] && [ "$vendor_mode" != partial ]; then
    vendor_folder .agents || return 1
    vendor_file .agents/engineering-kit-LICENSE "$root/LICENSE" || return 1
  fi
  for ((position = 0; position < rules_count; position++)); do
    path=${rules_paths[position]}
    if [ "${delete_rules[position]}" = 1 ]; then
      retire_file "$path" || return 1
      changed=1
    else
      vendor_write "$path" "${rules_contents[position]}" || return 1
    fi
    rules_diff "$path" "${rules_contents[position]}" || return 1
    if [ "$has_profiles" = 1 ]; then
      start=$project_start end=$project_end rules_diff "$path" "${rules_contents[position]}" || return 1
    fi
  done
}

# Reads records, vendor_mode, interrupted and target, sets failed, changed, writes and updated_records.
vendor_file() {
  local path=$1 source=$2 kind checksum actual='' expected file_kind=${3:-file}
  [ "$interrupted" = 0 ] || return 1
  lookup "$path"
  if [ "$vendor_mode" = update ] && [ "$kind" = folder ]; then
    retire_entries "$path" || return 1
    [[ "$updated_records" != *$'\t'"$path"$'\t'* ]] || return 0
  fi
  if [[ "$kind" = rule:* ]]; then
    kind='file'
  fi
  if ! planned_removal "$path" && { ! safe_file "$path" || { [ -e "$path" ] && [ "$kind" != file ]; }; }; then
    conflict "$path" 'foreign file, folder or link, move it away'
    if [ "$kind" = file ]; then
      remember "$file_kind" "$path" "$checksum"
    fi
    return 0
  fi
  if [ -f "$path" ]; then
    actual=$(digest < "$path") || return 1
    if [ "$actual" != "$checksum" ]; then
      conflict "$path" 'modified copy, save your edits and move it away'
      remember "$file_kind" "$path" "$checksum"
      return 0
    fi
  fi
  expected=$(digest < "$source") || return 1
  if [ "$actual" != "$expected" ]; then
    if [ "$vendor_mode" = check ]; then
      stale "$path"
    else
      vendor_write "$path" '' "$source" || return 1
    fi
  fi
  remember "$file_kind" "$path" "$expected"
}

# Reads records, vendor_mode, interrupted, target and writes, sets failed, changed, writes and updated_records.
vendor_folder() {
  local path=$1 source=${2:-} kind checksum child name
  [ "$interrupted" = 0 ] || return 1
  lookup "$path"
  if [ "$vendor_mode" = update ] && [[ "$kind" = file || "$kind" = rule:* ]]; then
    retire_entries "$path" || return 1
    if [[ "$updated_records" = *$'\t'"$path"$'\t'* ]]; then
      # Profile children are processed separately and need this directory.
      [[ "$kind" != rule:* ]]
      return $?
    fi
  fi
  if ! planned_removal "$path" && { [ -L "$path" ] || { [ -e "$path" ] && [ ! -d "$path" ]; }; }; then
    conflict "$path" 'foreign file or link, move it away'
    return 0
  fi
  if [ ! -d "$path" ]; then
    if [ "$vendor_mode" = check ]; then
      stale "$path"
    else
      if ! make_folder "$path"; then
        # A group signal can kill mkdir after it creates the directory.
        [ "$interrupted" != 0 ] && [ -d "$path" ] && [ ! -L "$path" ] || return 1
      fi
      writes=folder$'\t'"$path"$'\n'"$writes"
      changed=1
    fi
    kind=folder
  elif [ -n "$source" ] && [ "$kind" != folder ]; then
    conflict "$path" 'foreign folder, move it away'
    return 0
  fi
  if [ "$kind" = folder ]; then
    remember folder "$path" -
  fi
  [ -n "$source" ] || return 0
  for child in "$source"/*; do
    skill_candidate "$child" || continue
    name=${child##*/}
    if [ -d "$child" ]; then
      vendor_folder "$path/$name" "$child" || return 1
    else
      vendor_file "$path/$name" "$child" || return 1
    fi
  done
  for child in "$path"/*; do
    if ! skill_candidate "$source/${child##*/}" && [[ "$records" != *$'\t'"$child"$'\t'* ]]; then
      conflict "$child" 'foreign entry, move it out of the kit skill'
    fi
  done
}

# Reads records, target, sets failed, changed, writes, updated_records.
vendor_skills() {
  local folder source
  if [ "$vendor_mode" = remove ] || [ "$vendor_mode" = partial ]; then
    return 0
  fi
  for folder in .agents .claude; do
    if [ "$folder" != .agents ]; then
      vendor_folder "$folder" || return 1
    fi
    vendor_folder "$folder/skills" || return 1
    for source in "$root"/skills/kit-*; do
      skill_candidate "$source" || continue
      vendor_folder "$folder/skills/${source##*/}" "$source" || return 1
    done
  done
}

# Reads target, vendor_mode and writes, sets writes and reported_copies.
retire_file() {
  local path=$1 backup
  if [ "$dry_run" = 1 ] || [ "$journal" = 0 ]; then
    vendor_step remove_file "$path"
    return $?
  fi
  if ! backup=$(new_backup); then
    io_problem "$path" 'create retirement backup'
    return 1
  fi
  if ! vendor_step mv -f "$path" "$backup" 2> /dev/null; then
    vendor_step remove_file "$backup" || return 1
    io_problem "$path" 'back up retired file'
    return 1
  fi
  reported_copies+=$'\n'"$PWD/$backup"$'\n'
  writes="$backup"$'\t'"$path"$'\n'"$writes"
}

# Reads target, vendor_mode and writes, sets failed, changed, writes and updated_records.
remove_copy() {
  local path=$1 checksum=$2 actual file_kind=$3
  if ! safe_file "$path"; then
    conflict "$path" 'foreign folder or link, move it away'
    remember "$file_kind" "$path" "$checksum"
  elif [ -f "$path" ]; then
    actual=$(digest < "$path") || return 1
    if [ "$actual" != "$checksum" ]; then
      conflict "$path" 'modified copy kept, save your edits and restore or delete the file'
      remember "$file_kind" "$path" "$checksum"
    else
      retire_file "$path" || return 1
      if [[ "$vendor_mode" = partial && "$file_kind" = rule:* ]]; then
        removed_rules+="$path"$'\n'
      fi
      changed=1
    fi
  fi
}

# Reads records, vendor_mode, interrupted and updated_records, sets retired, empty_folders and updated_records.
retire_entries() {
  local scope=${1:-} kind path checksum active=$updated_records
  local kept_docs=''
  if [ "$vendor_mode" = partial ]; then
    kept_docs=$(remaining_docs) || return 1
  fi
  empty_folders=
  while IFS=$'\t' read -r kind path checksum; do
    [ "$interrupted" = 0 ] || return 1
    case "$kind" in
      folder | file | backup | rule:*) ;;
      *) continue ;;
    esac
    if [ "$vendor_mode" = partial ]; then
      if keep_profile_entry; then
        continue
      fi
    elif [ -n "$scope" ]; then
      [[ "$path" = "$scope" || "$path" = "$scope/"* ]] || continue
      retired+="$path"$'\n'
    elif [ "$vendor_mode" != remove ]; then
      if [[ $'\n'"$retired" = *$'\n'"$path"$'\n'* ]]; then
        continue
      fi
      if [[ "$updated_records" = *$'\t'"$path"$'\t'* ]]; then
        continue
      fi
      if [ "$vendor_mode" = check ]; then
        stale "$path"
        continue
      fi
      if ! profile_path "$path" && skill_candidate "$root/${path#*/}"; then
        remember "$kind" "$path" "$checksum"
        continue
      fi
    fi
    if [[ "$path" = */* ]] && ! safe_folder "$PWD/${path%/*}" "$PWD"; then
      conflict "$path" 'unsafe parent folder, check for links'
      remember "$kind" "$path" "$checksum"
    elif [[ "$kind" = file || "$kind" = backup || "$kind" = rule:* ]]; then
      remove_copy "$path" "$checksum" "$kind" || return 1
    elif [ -L "$path" ] || { [ -e "$path" ] && [ ! -d "$path" ]; }; then
      conflict "$path" 'foreign file or link, move it away'
      remember folder "$path" -
    elif [ -d "$path" ]; then
      empty_folders="$path"$'\n'"$empty_folders"
    fi
  done <<< "$records"
  prune_folders "$scope" "$active"
}

# Reads target, sets nothing.
remove_folder() {
  if [ "$dry_run" = 1 ]; then
    if ! writable_parent "$1"; then
      io_problem "$1" 'remove folder'
      return 1
    fi
    plan_change remove "$1"
    return $?
  fi
  vendor_step rmdir "$1" 2> /dev/null || io_problem "$1" 'remove folder'
}

# Reads empty_folders, vendor_mode, target, writes and updated_records, sets writes, changed and updated_records.
prune_folders() {
  local scope=$1 active=$2 folder mode
  while IFS= read -r folder; do
    [ -n "$folder" ] || continue
    if empty_folder "$folder"; then
      if [ "$journal" = 1 ]; then
        if ! mode=$(file_mode "$folder"); then
          io_problem "$folder" 'read folder permissions'
          return 1
        fi
      fi
      remove_folder "$folder" || return 1
      if [ "$journal" = 1 ]; then
        writes="restore:$mode"$'\t'"$folder"$'\n'"$writes"
      fi
      changed=1
    elif [[ "$updated_records" = *$'\t'"$folder/"* ]] ||
      { [ "$vendor_mode" = remove ] && [ "$folder" = .agents ] && [ -n "$updated_records" ]; }; then
      # Keep owned parents before their children so a retry can prune them in reverse.
      updated_records="$active"$'folder\t'"$folder"$'\t-\n'"${updated_records#"$active"}"
    elif [ -n "$scope" ]; then
      conflict "$folder" 'move foreign entries away before replacing the folder'
      remember folder "$folder" -
    elif [[ "$folder" = */skills/kit-* ]]; then
      printf 'vendor: %s: kept nonempty folder after retiring skill files\n' "$folder" >&2
    fi
  done <<< "$empty_folders"
}

# Reads writes, records, updated_records, sets updated_records.
keep_completed() {
  local kind path checksum planned=$updated_records
  updated_records=
  while IFS=$'\t' read -r kind path checksum; do
    # Only rules are planned ahead. Keep parent folders before their children.
    if [ "$kind" = folder ] || [ "$kind" = file ] || [[ "$writes" = *$'\t'"$path"$'\n'* ]]; then
      remember "$kind" "$path" "$checksum"
    fi
  done <<< "$planned"
  while IFS=$'\t' read -r kind path checksum; do
    if [ -n "$path" ] && [[ "$updated_records" != *$'\t'"$path"$'\t'* ]]; then
      remember "$kind" "$path" "$checksum"
    fi
  done <<< "$records"
}

# Reads writes and target, sets rolled_back on preview rollback.
finish_writes() {
  local outcome=$1 backup path cleanup_failed=0
  if [ "$dry_run" = 1 ]; then
    if [ "$outcome" = rollback ]; then
      rolled_back=1
      change_count=0
    fi
    return 0
  fi
  while IFS=$'\t' read -r backup path; do
    [ -n "$path" ] || continue
    if [ "$outcome" = rollback ]; then
      case "$backup" in
        folder) remove_folder "$path" || cleanup_failed=1 ;;
        new)
          if ! vendor_step rm -f "$path" 2> /dev/null; then
            io_problem "$path" 'remove file'
            cleanup_failed=1
          fi
          ;;
        restore:*)
          if ! vendor_step mkdir -m "${backup#restore:}" "$path" 2> /dev/null; then
            io_problem "$path" 'restore retired folder'
            cleanup_failed=1
          fi
          ;;
        *)
          if ! vendor_step mv -f "$backup" "$path" 2> /dev/null; then
            io_problem "$path" "restore from $backup"
            cleanup_failed=1
          fi
          ;;
      esac
    elif [[ "$backup" = .agents/* ]]; then
      vendor_step remove_file "$backup" || cleanup_failed=1
    fi
  done <<< "$writes"
  if [ "$outcome" = rollback ] && [ "$cleanup_failed" = 1 ]; then
    rollback_failed=1
  fi
  return "$cleanup_failed"
}

# Leave a retryable manifest until every retired copy has been unlinked.
record_retirements() {
  local updated_records='' backup path checksum
  [ "$dry_run" = 0 ] && [ "$journal" = 1 ] || return 0
  if [[ $'\n'"$empty_folders" = *$'\n.agents\n'* ]]; then
    remember folder .agents -
  fi
  while IFS=$'\t' read -r backup path; do
    [ -n "$path" ] && [[ "$backup" = .agents/* ]] || continue
    checksum=$(digest < "$backup") || return 1
    remember backup "$backup" "$checksum"
  done <<< "$writes"
  atomic_write "$PWD/$manifest" "$recorded_revision"$'\n'"$updated_records"
}

remove_manifest() {
  remove_file "$manifest" || return 1
  if [[ $'\n'"$empty_folders" = *$'\n.agents\n'* ]]; then
    if empty_folder .agents && ! remove_folder .agents; then
      write_text "$PWD/$manifest" "$recorded_revision"$'\nfolder\t.agents\t-\n' || return 1
      return 1
    fi
  fi
}

# Reads manifest, records, recorded_revision, updated_records, revision, empty_folders, target, sets failed, changed.
finish_manifest() {
  if [ "$vendor_mode" = remove ] && [ -z "$updated_records" ]; then
    if ! record_retirements; then
      finish_writes rollback
      return 1
    fi
    finish_writes keep && vendor_step remove_manifest || return 1
    changed=1
    return 0
  elif [ "$recorded_revision" != "$revision" ] || [ "$records" != "$updated_records" ] ||
    { [ "$vendor_mode" != check ] && [ "$released_starters" != $'\n' ]; }; then
    if [ "$vendor_mode" = check ]; then
      stale "$manifest"
    else
      if ! write_text "$PWD/$manifest" "$revision"$'\n'"$updated_records"; then
        finish_writes rollback
        return 1
      fi
      changed=1
    fi
  fi
  finish_writes keep
}

# Reads target, sets revision.
kit_sources() {
  local source head=unknown
  if ! safe_file "$root/LICENSE" || [ ! -f "$root/LICENSE" ] || [ ! -r "$root/LICENSE" ]; then
    problem "$root/LICENSE" 'restore the kit LICENSE as a readable regular file and run kit vendor again'
    return 1
  fi
  if [ -e "$root/.git" ]; then
    head=$(git -C "$root" rev-parse --verify -q HEAD) || {
      [ "$?" = 1 ] || return 1
      head=unknown
    }
  fi
  revision=$'revision\t'"$head"
  [ -d "$root/skills" ] && [ -r "$root/skills" ] || return 1
  collect_skill_files skills || return 1
  for source in "$root"/skills/kit-*; do
    if ! valid_entry folder ".agents/skills/${source##*/}" - || ! plain_tree "$source"; then
      problem "$source" 'check the skill name and remove links or special files'
      return 1
    fi
  done
}

# Reads manifest and target, sets repository, records and recorded_revision.
check_vendor_repository() {
  local folder folder_issue
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
  if ! enter_working_tree "$1"; then
    problem path 'pass the real path of the repository root without symlinks, dot components, tabs or newlines'
    return 1
  fi
  repository=$PWD
  shopt -s dotglob nullglob
  for folder in .agents/skills .claude/skills; do
    if ! safe_folder "$repository/$folder" "$repository"; then
      problem "$folder" 'move the link or non-directory away'
      return 1
    fi
  done
  if [ "$vendor_mode" = update ]; then
    check_profile_mode vendor || return 1
  fi
  if ! read_manifest; then
    problem "$manifest" 'invalid manifest, restore the original regular file'
    return 1
  fi
}

# Reads vendor_mode and interrupted, sets nothing.
vendor_transaction() {
  local target=vendor repository skill_files='' manifest=.agents/engineering-kit.tsv
  local records='' recorded_revision='' revision='' updated_records='' empty_folders='' writes='' retired='' failed=0 changed=0
  local recorded_tooling=0 managed_tooling=$requested_tooling
  local recorded_profiles='' selected_profiles='' has_profiles=0 journal=0 project_body='' doc_count=0
  local -a doc_paths doc_sources doc_owners doc_policies
  local left_starters=$'\n' removed_rules=''
  local ordered_paths='' starter_paths=$'\n' released_starters=$'\n'
  check_vendor_repository "$1" || return 1
  if [ "$recorded_tooling" = 1 ]; then
    managed_tooling=1
  fi
  if [ -n "$recorded_profiles$requested_profiles" ]; then
    has_profiles=1
  fi
  if [ "$vendor_mode" = update ] || [ "$has_profiles" = 1 ]; then
    journal=1
  fi
  if [ "$vendor_mode" = remove ]; then
    check_requested_profiles "$recorded_profiles"
    if [ ! -e "$manifest" ]; then
      print_status 'vendor: nothing recorded\n'
      return 0
    fi
    revision=$recorded_revision
  else
    kit_sources || return 1
    if [ "$vendor_mode" = update ] && [ ! -e "$manifest" ] && [ -d .agents ] && [ ! -w .agents ]; then
      io_problem "$manifest" 'write manifest'
      return 1
    fi
  fi
  prepare_profiles || return 1
  if [ "$vendor_mode" = partial ] && [ "$recorded_profiles" = "$selected_profiles" ] && [[ "$records" != *rule:* ]]; then
    print_status 'vendor: no profiles recorded\n'
    return 0
  fi
  if ! vendor_rules || ! vendor_skills || ! vendor_docs || ! retire_entries || [ "$interrupted" != 0 ]; then
    [ -n "$writes" ] || return 1
    if [ "$has_profiles" = 1 ] || [ "$interrupted" != 0 ] || [ -n "$retired" ]; then
      finish_writes rollback
      return 1
    fi
    keep_completed
    finish_manifest
    return 1
  fi
  finish_manifest || return 1
  if [ "$vendor_mode" = remove ] && [ -n "$updated_records" ]; then
    problem "$manifest" 'restore or delete the kept entries, then run kit vendor --remove again to finish'
    return 1
  fi
  if [ "$failed" = 0 ]; then
    report_starters || return 1
    local profile notice_file parent_profile
    for profile in $available_profiles; do
      [[ "$vendor_mode" != check && "$selected_profiles " = *" $profile "* ]] || continue
      notice_file="$root/profiles/$profile/builds-on"
      [ -f "$notice_file" ] && [ ! -L "$notice_file" ] && [ -r "$notice_file" ] || continue
      parent_profile=$(< "$notice_file") || continue
      if valid_profile "$parent_profile" && [[ "$selected_profiles " != *" $parent_profile "* ]]; then
        print_status 'vendor: the %s profile builds on %s: add --profile %s\n' "$profile" "$parent_profile" "$parent_profile"
      fi
    done
  fi
  if [ "$changed" = 1 ]; then
    [ "$dry_run" = 0 ] || return "$failed"
    print_status 'vendor: updated %s\n' "$repository"
  elif [ "$failed" = 0 ]; then
    print_status 'vendor: unchanged %s\n' "$repository"
  fi
  return "$failed"
}

vendor() {
  local interrupted=0 status rolled_back=0 rollback_failed=0
  # Defer signals until the current rename and its journal entry are complete.
  trap 'interrupted=129' HUP
  trap 'interrupted=130' INT
  trap 'interrupted=131' QUIT
  trap 'trap "" PIPE; interrupted=141' PIPE
  trap 'interrupted=143' TERM
  if [ "$dry_run" = 1 ]; then
    vendor_transaction "$1" > "$scratch/vendor"
    status=$?
    if [ "$rolled_back" = 0 ]; then
      cat "$scratch/vendor" || status=1
    fi
  else
    vendor_transaction "$1"
    status=$?
  fi
  trap - HUP INT QUIT PIPE TERM
  [ "$rollback_failed" = 0 ] || return 1
  if [ "$interrupted" != 0 ]; then
    return "$interrupted"
  fi
  return "$status"
}
