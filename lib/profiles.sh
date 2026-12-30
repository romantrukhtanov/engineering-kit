# shellcheck shell=bash

global_start='<!-- engineering-kit:profiles:start -->'
project_start='<!-- engineering-kit:project-rules:start -->'
project_end='<!-- engineering-kit:project-rules:end -->'

valid_profile() {
  [[ "$1" =~ ^[a-z0-9-]+$ ]]
}

unknown_profile() {
  printf '%s: unknown or invalid profile, available profiles: %s\n' "$action" "$available_profiles" >&2
  usage 2
}

check_requested_profiles() {
  local name
  for name in $requested_profiles; do
    if [[ " $available_profiles ${1:-} " != *" $name "* ]]; then
      unknown_profile
    fi
  done
}

list_profiles() {
  local folder
  if [ -L "$root/profiles" ]; then
    printf 'profiles: remove the symbolic link\n' >&2 || return 1
    return 1
  fi
  for folder in "$root"/profiles/*; do
    valid_profile "${folder##*/}" && [ ! -L "$folder" ] && [ ! -L "$folder/docs" ] && [ ! -L "$folder/docs/rules" ] && [ -d "$folder/docs/rules" ] &&
      [ ! -L "$folder/AGENTS.section.md" ] && [ -f "$folder/AGENTS.section.md" ] || continue
    printf '%s\n' "${folder##*/}" || return 1
  done
}

# Collect each destination once, including the owners of identical copies.
remember_doc() {
  local name=$1 path=$2 source=$3 policy=$4 position
  for ((position = 0; position < doc_count; position++)); do
    case "${doc_paths[position]}" in
      "$path") ;;
      *) continue ;;
    esac
    if [ "${doc_paths[position]}" = "$path" ]; then
      if [ -d "$source" ] && [ -d "${doc_sources[position]}" ]; then
        if [ "$policy" = rule ]; then
          doc_policies[position]=rule
        fi
        return 0
      fi
      if [ "${doc_policies[position]}" = "$policy" ] && [ -f "$source" ] &&
        [ -f "${doc_sources[position]}" ]; then
        # Base is collected first, even when its copy matches the first specific one.
        if [ "$policy" = starter ] && [ "${doc_owners[position]}" = base ]; then
          doc_sources[position]=$source
          doc_owners[position]=$name
          return 0
        fi
        if cmp -s "$source" "${doc_sources[position]}"; then
          doc_owners[position]+=",$name"
          return 0
        fi
      fi
    fi
    problem "$path" "conflicting profiles: ${doc_owners[position]} and $name"
    return 1
  done
  doc_paths[doc_count]=$path
  doc_sources[doc_count]=$source
  doc_owners[doc_count]=$name
  doc_policies[doc_count]=$policy
  doc_count=$((doc_count + 1))
}

# Release exact former rules while refusing aliases, folders and descendants.
protect_starter() {
  local name=$1 path=$2 entry_kind entry_path entry_checksum retained=''
  case "$records" in
    *$'\t'"$path"$'\t'* | *$'\t'"$path/"*)
      while IFS=$'\t' read -r entry_kind entry_path entry_checksum; do
        [ -n "$entry_path" ] || continue
        if [[ "$entry_path" = "$path" || "$entry_path" = "$path/"* ]]; then
          if [ "$entry_path" != "$path" ] || [[ "$entry_kind" != rule:* ]]; then
            problem "$manifest" 'invalid manifest, restore the original regular file'
            return 1
          fi
          released_starters+="$path"$'\n'
          left_starters+="$path"$'\n'
        else
          retained+="$entry_kind"$'\t'"$entry_path"$'\t'"$entry_checksum"$'\n'
        fi
      done <<< "$records"
      records=$retained
      ;;
  esac
  if [[ "$vendor_mode" = remove || "$vendor_mode" = partial ]] &&
    [[ "$recorded_profiles " = *" $name "* && "$selected_profiles " != *" $name "* ]] &&
    [[ "$left_starters" != *$'\n'"$path"$'\n'* ]]; then
    if [[ "$path" = */* ]] && ! safe_folder "$PWD/${path%/*}" "$PWD"; then
      problem "$path" 'unsafe parent folder, check for links'
      return 1
    fi
    if [ -L "$path" ] || [ -e "$path" ]; then
      left_starters+="$path"$'\n'
    fi
  fi
}

report_starters() {
  local path removed status
  while IFS= read -r path; do
    [ -n "$path" ] || continue
    if [[ "$released_starters" = *$'\n'"$path"$'\n'* ]]; then
      print_status 'vendor: %s is now yours, leaving it in place\n' "$path"
    elif [[ "$left_starters" = *$'\n'"$path"$'\n'* ]]; then
      print_status 'vendor: leaving %s in place\n' "$path"
    fi
    [ -n "$removed_rules" ] || continue
    if [[ "$path" = */* ]] && ! safe_folder "$PWD/${path%/*}" "$PWD"; then
      continue
    fi
    [ ! -L "$path" ] && [ -f "$path" ] && [ -r "$path" ] || continue
    while IFS= read -r removed; do
      [ -n "$removed" ] || continue
      status=0
      grep -Fq -- "$removed" "$path" || status=$?
      if [ "$status" = 0 ]; then
        print_status 'vendor: %s still references removed file %s\n' "$path" "$removed"
      elif [ "$status" != 1 ]; then
        return 1
      fi
    done <<< "$removed_rules"
  done <<< "$starter_paths"
}

# A tracked directory is represented by its descendants in the index.
profile_candidate() {
  local child=$1 relative=${1#"$root/profiles/$name/"}
  if [ "$use_index" = 1 ]; then
    source_candidate "$child" "$tracked"
    return $?
  fi
  if [ ! -L "$child" ] && [ -d "$child" ]; then
    source_filename "$relative"
    return $?
  fi
  profile_filename "$relative"
}

mixed_service_workspace() {
  local profile profiles=${1-$selected_profiles}
  [[ "$profiles " = *' service '* ]] || return 1
  for profile in $profiles; do
    case "$profile" in
      base | oss | service | telegram) continue ;;
      *) return 0 ;;
    esac
  done
  return 1
}

collect_docs() {
  local name=$1 folder=$2 prefix=$3 policy=$4 child path parent
  if [ "$use_index" = 1 ] && [[ "$tracked" != *$'\n'"${folder#"$root/"}/"* ]]; then
    return 0
  fi
  if [ -L "$folder" ]; then
    problem "$folder" 'restore the profile and remove links or special files'
    return 1
  fi
  for child in "$folder"/*; do
    path=$prefix${child##*/}
    case "$path" in
      .git | */.git | .agents | .claude | tooling/.agents | -* | AGENTS.md | AGENTS.override.md | CLAUDE.md | CLAUDE.local.md)
        problem "$path" 'reserved path, rename the profile entry'
        return 1
        ;;
    esac
    shopt -u nocasematch
    if ! profile_candidate "$child"; then
      shopt -s nocasematch
      continue
    fi
    shopt -s nocasematch
    if [ -L "$child" ] || { [ ! -d "$child" ] && [ ! -f "$child" ]; }; then
      problem "$child" 'restore the profile and remove links or special files'
      return 1
    fi
    if [ -d "$child" ]; then
      collect_docs "$name" "$child" "$path/" "$policy" || return 1
      continue
    fi
    if [ "$policy" = starter ]; then
      if [ "$path" = .oxlintrc.json ] && [ "$managed_tooling" = 0 ]; then
        continue
      fi
      protect_starter "$name" "$path" || return 1
      if [[ "$starter_paths" != *$'\n'"$path"$'\n'* ]]; then
        starter_paths+="$path"$'\n'
      fi
    fi
    [ "$install_profile" = 1 ] || continue
    if [ "$policy" = starter ] && [ "$path" = .oxlintrc.json ] && [ "$name" != base ] && mixed_service_workspace; then
      continue
    fi
    remember_doc "$name" "$path" "$child" "$policy" || return 1
    parent=$path
    while [[ "$parent" = */* ]]; do
      parent=${parent%/*}
      child=${child%/*}
      remember_doc "$name" "$parent" "$child" "$policy" || return 1
    done
  done
}

# Check case aliases on every platform before inspecting destinations.
collect_profiles() {
  local name folder install_profile
  local tracked='' use_index=0
  if [ -e "$root/.git" ]; then
    use_index=1
  fi
  local profile_order=" $available_profiles "
  if [[ "$profile_order" = *" base "* ]]; then
    profile_order="base ${profile_order/ base / }"
  fi
  for name in $profile_order; do
    [[ "$selected_profiles $recorded_profiles " = *" $name "* ]] || continue
    folder="$root/profiles/$name"
    if [ "$use_index" = 1 ]; then
      tracked=$(source_files "$root" profile "profiles/$name") || return 1
      tracked=$'\n'"$tracked"$'\n'
      if [[ "$tracked" != *$'\n'"profiles/$name/AGENTS.section.md"$'\n'* ]]; then
        problem "$folder/AGENTS.section.md" 'restore the tracked profile section'
        return 1
      fi
    fi
    install_profile=0
    if [[ "$vendor_mode" != remove && "$vendor_mode" != partial && "$selected_profiles " = *" $name "* ]]; then
      install_profile=1
      load_profile "$name" || return 1
      if [ "$managed_tooling" = 1 ]; then
        collect_docs "$name" "$folder/tooling" tooling/ rule || return 1
      fi
      collect_docs "$name" "$folder/docs" docs/ rule || return 1
    fi
    collect_docs "$name" "$folder/starter" '' starter || return 1
  done
}

# Validate parents before inspecting their children.
check_docs() {
  local position path kind checksum source
  [ "$doc_count" -gt 0 ] || return 0
  for ((position = 0; position < doc_count; position++)); do
    ordered_paths+="${doc_paths[position]}"$'\t'"$position"$'\n'
  done
  ordered_paths=$(printf '%s' "$ordered_paths" | sort) || return 1
  while IFS=$'\t' read -r path position; do
    source=${doc_sources[position]}
    if [ "${doc_policies[position]}" = rule ] && ! allowed_vendor_path "$path"; then
      problem "$path" 'reserved path, rename the profile entry'
      return 1
    fi
    lookup "$path"
    if [ -d "$source" ]; then
      if [ ! -L "$path" ] && { [ ! -e "$path" ] || [ -d "$path" ] || [[ "$kind" = rule:* ]]; }; then
        continue
      fi
    elif [ "${doc_policies[position]}" = starter ]; then
      continue
    elif safe_file "$path" && { [ ! -e "$path" ] || [[ "$kind" = rule:* ]]; }; then
      continue
    elif [ "$kind" = folder ] && [ ! -L "$path" ] && [ -d "$path" ]; then
      continue
    fi
    problem "$path" 'foreign file, folder or link, move it away'
    return 1
  done <<< "$ordered_paths"
}

new_starter_owner() {
  local owner
  if [ "$2" = .oxlintrc.json ] && [ "$recorded_tooling" = 0 ]; then
    return 0
  fi
  for owner in ${1//,/ }; do
    if [[ "$recorded_profiles " != *" $owner "* ]]; then
      return 0
    fi
  done
  return 1
}

existing_oxlint_config() {
  local lint_config
  for lint_config in oxlint.config.mts oxlint.config.ts .oxlintrc.jsonc; do
    if [ -e "$lint_config" ] || [ -L "$lint_config" ]; then
      if new_starter_owner "$1" .oxlintrc.json; then
        print_status 'vendor: keeping %s, apply the presets from tooling/oxlint/ in that config instead of creating .oxlintrc.json\n' "$lint_config"
      fi
      return 0
    fi
  done
  return 1
}

# Starter-only folders share the journal but stay out of the manifest.
vendor_docs() {
  local position path source owners
  [ "$doc_count" -gt 0 ] || return 0
  while IFS=$'\t' read -r path position; do
    source=${doc_sources[position]}
    if [ "${doc_policies[position]}" = starter ]; then
      [ "$vendor_mode" = update ] && [ ! -L "$path" ] || continue
      owners=${doc_owners[position]}
      if [ "$path" = .oxlintrc.json ] && mixed_service_workspace &&
        { ! mixed_service_workspace "$recorded_profiles" || [[ "$selected_profiles " = *' frontend '* && "$recorded_profiles " != *' frontend '* ]]; }; then
        owners=$selected_profiles
      fi
      if [ ! -e "$path" ]; then
        if [ "$path" = .oxlintrc.json ] && existing_oxlint_config "$owners"; then
          continue
        fi
        if [ -d "$source" ]; then
          updated_records='' vendor_folder "$path" || return 1
        else
          vendor_write "$path" '' "$source" || return 1
        fi
      elif new_starter_owner "$owners" "$path" && [[ "$released_starters" != *$'\n'"$path"$'\n'* ]] &&
        [ -f "$source" ] && [ -f "$path" ] && ! cmp -s "$source" "$path"; then
        print_status '%s exists and is yours: compare it with the starter for the selected profiles at %s\n' "$path" "$source"
        if [ "$path" = .oxlintrc.json ] && mixed_service_workspace && [ -r "$path" ] &&
          grep -Fq 'tooling/oxlint/service.json' "$path"; then
          print_status '%s mentions tooling/oxlint/service.json: keep only the base preset at the root and move the service preset into the service folder.\n' "$path"
        fi
      fi
    elif [ -d "$source" ]; then
      vendor_folder "$path" || return 1
    else
      vendor_file "$path" "$source" "rule:${doc_owners[position]}" || return 1
    fi
  done <<< "$ordered_paths"
}

# Profile lengths count bytes before conversion to the repository's line endings.
append_section() {
  local name=$1 section=$2
  if [ -n "$project_body" ]; then
    project_body+=$'\n\n'
  fi
  project_body+="$section"
  remember profile "profiles/$name" "${#section}"
}

load_profile() {
  local name=$1 folder="$root/profiles/$1" file_text
  if ! read_text "$folder/AGENTS.section.md" || [[ ! "$file_text" =~ [^[:space:]] ]]; then
    problem "$folder" 'restore the profile and remove links or special files'
    return 1
  fi
  file_text=${file_text//$'\r\n'/$'\n'}
  append_section "$name" "${file_text%$'\n'}"
}

# Filter an installed block without refreshing any surviving section.
keep_sections() {
  local body=$1 kind name length section
  [ -n "$body" ] || return 1
  body=${body//$'\r\n'/$'\n'}
  body=${body#"$project_start"$'\n'}
  body=${body%"$project_end"$'\n'}
  while IFS=$'\t' read -r kind name length; do
    [ "$kind" = profile ] || continue
    name=${name#profiles/}
    [ "${#body}" -gt "$length" ] || return 1
    section=${body:0:length}
    body=${body:length}
    if [ "$body" != $'\n' ]; then
      [[ "$body" = $'\n\n'* ]] || return 1
      body=${body#$'\n\n'}
    fi
    if [[ " $selected_profiles " = *" $name "* ]]; then
      append_section "$name" "$section"
    fi
  done <<< "$records"
  [ "$body" = $'\n' ]
}

prepare_profiles() {
  local name
  if [ "$vendor_mode" = remove ]; then
    if [ -n "$requested_profiles" ]; then
      vendor_mode=partial
      for name in $recorded_profiles; do
        if [[ "$requested_profiles " != *" $name "* ]]; then
          selected_profiles+=" $name"
        fi
      done
      if [ -n "$selected_profiles" ] && [[ "$selected_profiles " != *' base '* ]]; then
        problem base 'remove the other profiles first'
        return 1
      fi
    fi
  elif [ -n "$recorded_profiles$requested_profiles" ]; then
    selected_profiles="$recorded_profiles$requested_profiles base"
    for name in $selected_profiles; do
      if [[ " $available_profiles " != *" $name "* ]]; then
        problem "$name" "missing profile, run kit vendor --remove --profile $name <path>"
        return 1
      fi
    done
  fi
  if [ "$managed_tooling" = 1 ] && [ -n "$selected_profiles" ]; then
    remember presets profiles#presets -
  fi
  local collection_status=0
  shopt -s nocasematch
  collect_profiles || collection_status=1
  shopt -u nocasematch
  [ "$collection_status" = 0 ] && check_docs
}

# Split the same original twice so neither block can hide the other's markers.
split_project() {
  local start=$project_start end=$project_end core_before=$before core_after=$after
  local before='' block='' after=''
  split_block || return 1
  project_block=$block
  if [ -z "$block" ]; then
    return 0
  fi
  if [[ "$core_before" = "$before$block"* ]]; then
    project_first=1
    project_prefix=$before
    project_suffix=${core_before#"$before$block"}
  elif [[ "$core_after" = *"$block$after" ]]; then
    project_prefix=${core_after%"$block$after"}
    project_suffix=$after
  else
    return 1
  fi
}

plan_project() {
  local start=$project_start end=$project_end block=$project_block
  local expected='' kind checksum block_digest
  lookup "$path#project"
  if [ -n "$block" ]; then
    block_digest=$(printf '%s' "$block" | digest) || return 1
    if ! check_block "$path#project"; then
      [ "$vendor_mode" = remove ] || return 1
      keep_rules_file=1
      return 0
    fi
  fi
  # Rebuild the shared body once from the first verified copy.
  if [ "$vendor_mode" = partial ] && [ -n "$selected_profiles" ] && [ -z "$project_body" ]; then
    if ! keep_sections "$block"; then
      problem "$path" 'cannot separate profile sections, restore the original project block and manifest'
      return 1
    fi
  fi
  if [ "$selected" = yes ] && [ -n "$project_body" ]; then
    expected_block "$project_body" || return 1
    block_digest=$(printf '%s' "$expected" | digest) || return 1
    remember project "$path#project" "$block_digest"
  fi
  if [ "$project_first" = 1 ]; then
    before="$project_prefix$expected$project_suffix"
  elif [ -n "$block" ]; then
    outside="$project_prefix$expected$project_suffix"
  else
    outside="$expected$outside"
  fi
}

# Keep unrelated records and shared files during selective removal.
keep_profile_entry() {
  local owner owners='' names=${kind#rule:}
  case "$kind" in
    rule:*)
      for owner in ${names//,/ }; do
        if [[ "$requested_profiles " != *" $owner "* ]]; then
          owners+="${owners:+,}$owner"
        fi
      done
      [ -n "$owners" ] || return 1
      remember "rule:$owners" "$path" "$checksum"
      ;;
    folder)
      if profile_path "$path"; then
        [ -n "$selected_profiles" ] || return 1
        [[ "$kept_docs" = *$'\t'"$path/"* ]] || return 1
      fi
      remember folder "$path" -
      ;;
    *) remember "$kind" "$path" "$checksum" ;;
  esac
}

remaining_docs() {
  local kind path checksum updated_records=''
  while IFS=$'\t' read -r kind path checksum; do
    [[ "$kind" = rule:* ]] || continue
    keep_profile_entry || continue
  done <<< "$records"
  printf '%s' "$updated_records"
}

# Only real markers outside fenced examples select a mode.
check_profile_mode() {
  local mode=$1 folder=$PWD path storage file_text original start end before block after marker
  while [ "$folder" != / ] && [ ! "$folder" -ef "$HOME" ]; do
    if [ "$mode" = vendor ] && [ -d "$HOME/.kit/projects" ]; then
      storage=$(project_storage "$folder") || return 1
      if [ -e "$storage/config.json" ] || [ -L "$storage/config.json" ]; then
        problem "$storage/config.json" 'private profiles already selected, detach before vendoring'
        return 1
      fi
    fi
    path="$folder/AGENTS.md"
    if [ "$mode" = init ] && { [ -e "$folder/.agents/engineering-kit.tsv" ] || [ -L "$folder/.agents/engineering-kit.tsv" ]; }; then
      problem "$folder" 'standalone kit detected, migrate before running init'
      return 1
    fi
    if [ -f "$path" ] && [ ! -L "$path" ]; then
      if ! read_text "$path"; then
        problem "$path" 'cannot check profile mode'
        return 1
      fi
      original=$file_text
      for marker in profiles project-rules core; do
        if [ "$mode" = init ]; then
          [ "$marker" != profiles ] || continue
        else
          [ "$marker" = profiles ] || continue
        fi
        case "$marker" in
          profiles) start=$global_start end='<!-- engineering-kit:profiles:end -->' ;;
          project-rules) start=$project_start end=$project_end ;;
          core) start='<!-- engineering-kit:start -->' end='<!-- engineering-kit:end -->' ;;
        esac
        before='' block='' after=''
        if ! split_block || [ -n "$block" ]; then
          problem "$path" 'conflicting profile mode, check the instructions before switching modes'
          return 1
        fi
      done
    fi
    folder=${folder%/*}
    [ -n "$folder" ] || break
  done
}

# Accept only a single JSON array of simple profile names.
read_selection() {
  local storage=$1 folder_issue file_text profile names
  local pattern='^[[:space:]]*\{[[:space:]]*"profiles"[[:space:]]*:[[:space:]]*\[[[:space:]]*("[a-z0-9-]+"([[:space:]]*,[[:space:]]*"[a-z0-9-]+")*)[[:space:]]*\][[:space:]]*\}[[:space:]]*$'
  selection_text='' stored_profiles=''
  selection_issue="unsafe settings path"
  safe_folder "$storage" "$HOME" && safe_file "$storage/config.json" || return 1
  [ -e "$storage/config.json" ] || return 0
  selection_issue="expected a JSON object with one profiles array"
  read_text "$storage/config.json" && [[ "$file_text" =~ $pattern ]] || return 1
  names=${BASH_REMATCH[1]//\"/}
  for profile in ${names//,/ }; do
    selection_issue="unknown profile $profile"
    [[ " $available_profiles " = *" $profile "* ]] || return 1
    stored_profiles+="${stored_profiles:+ }$profile"
  done
  selection_issue="include the base profile"
  [[ " $stored_profiles " = *' base '* ]] || return 1
  selection_issue='telegram requires service'
  if [[ " $stored_profiles " = *' telegram '* && " $stored_profiles " != *' service '* ]]; then
    return 1
  fi
  selection_text=$file_text
}

project_profiles() (
  local folder storage selection_text stored_profiles selection_issue profile target=profiles
  cd -P -- "$1" || exit 1
  folder=$PWD
  while [ -n "$folder" ] && [ "$folder" != / ] && [ ! "$folder" -ef "$HOME" ]; do
    [ ! -e "$folder/.agents/engineering-kit.tsv" ] || return 0
    storage=$(project_storage "$folder") || return 1
    if ! read_selection "$storage"; then
      problem "$storage/config.json" "$selection_issue"
      return 1
    fi
    if [ -n "$stored_profiles" ]; then
      for profile in $stored_profiles; do
        printf '%s/profiles/%s/AGENTS.section.md\n' "$root" "$profile" || return 1
      done
      return 0
    fi
    [ ! -e "$folder/.git" ] || break
    folder=${folder%/*}
  done
  return 0
)
