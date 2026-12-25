# shellcheck shell=bash

# Sets selection, seconds and installed before acquiring the lock.
probe_options() {
  local seen=' '
  seconds=900
  installed=0
  while [ "$#" -gt 0 ]; do
    [[ "$seen" != *" $1 "* ]] || usage 2
    seen+="$1 "
    case "$1" in
      --installed) installed=1 ;;
      --target)
        shift
        selection=${1:-}
        [ "$selection" = all ] || tool_facts "$selection" || usage 2
        ;;
      --timeout)
        shift
        seconds=${1:-}
        [[ "$seconds" =~ ^[1-9][0-9]*$ ]] || usage 2
        ;;
      *) usage 2 ;;
    esac
    shift
  done
}

# Reads probe_file under the install lock, sets records.
read_probes() {
  local file_text
  records=
  if ! safe_file "$probe_file"; then
    printf 'Move the link or non-file away from %s\n' "$probe_file" >&2
    return 1
  fi
  if [ -f "$probe_file" ]; then
    read_text "$probe_file" || return 1
    records=$file_text
  fi
}

# Reads target, version and records, updates records only after atomic replacement.
record_probe() {
  local line retained=
  while IFS= read -r line; do
    if [[ -n "$line" && "$line" != "$target"$'\t'* ]]; then
      retained+="$line"$'\n'
    fi
  done <<< "$records"
  retained+="$target"$'\t'"$version"$'\tpass\n'
  write_text "$probe_file" "$retained" || return 1
  records=$retained
}

# Reads target and tool facts.
doctor_flags() {
  local description option commands failed=0
  if [ "$target" = opencode ]; then
    opencode_flags
    return $?
  fi
  if ! description=$("$executable" "${help[@]}" 2>&1); then
    problem "$executable" "cannot read help, check $executable ${help[*]}"
    return 1
  fi
  for option in "${mode[@]}" "$folder_option" "$prompt_option" "$model_option"; do
    [[ "$option" = -* ]] || continue
    if ! help_flag "$description" "$option"; then
      commands='review-cli and probe'
      if [ "$option" = "$model_option" ]; then
        commands=review-cli
      fi
      problem "$executable" "missing flag $option for $commands, install a compatible CLI version"
      failed=1
    fi
  done
  return "$failed"
}

# Reads target, tool facts and records.
doctor_tool() {
  local failed=0 owner recorded _probe_status version previous_version=
  doctor_flags || failed=1
  if ! tool_version; then
    problem "$executable" "cannot read version, check $executable --version"
    return 1
  fi
  while IFS=$'\t' read -r owner recorded _probe_status; do
    if [ "$owner" = "$target" ]; then
      previous_version=$recorded
    fi
  done <<< "$records"
  if [ -z "$previous_version" ]; then
    print_status '%s: not probed yet, run kit probe --target %s\n' "$target" "$target"
  elif [ "$version" != "$previous_version" ]; then
    print_status '%s: version changed from %s to %s, run kit probe --target %s\n' "$target" "$previous_version" "$version" "$target"
  fi
  return "$failed"
}

marker_suffix() {
  local alphabet=abcdefghijklmnopqrstuvwxyz0123456789 suffix=
  while [ "${#suffix}" -lt 6 ]; do
    suffix+=${alphabet:RANDOM%36:1}
  done
  printf '%s' "$suffix"
}

# Reads snapshot and core, sets rule_marker and skill_marker.
project_markers() {
  local expected original='' file_text folder
  rule_marker="KITPROBE-RULE-$(marker_suffix)" && skill_marker="kit-probe-$(marker_suffix)" || return 1
  (clear_git_environment && git init -q --template= "$snapshot") || return 1
  expected_block || return 1
  printf '%s%s\n%s\n' "${expected%"$end"$'\n'}" "- $rule_marker" "$end" > "$snapshot/AGENTS.md" || return 1
  for folder in "$snapshot/.agents/skills/$skill_marker" "$snapshot/.claude/skills/$skill_marker"; do
    mkdir -p "$folder" &&
      printf '%s\n' '---' "name: $skill_marker" 'description: Check skill discovery.' '---' \
        'Report this skill name when asked.' > "$folder/SKILL.md" || return 1
  done
}

# Reads core, sets heading and rule_marker.
installed_marker() {
  local hashes line words
  read -r hashes heading && [[ "$hashes" = "#" && -n "$heading" ]] || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    [[ "$line" = *[![:space:]]* ]] || continue
    read -r -a words <<< "$line" || return 1
    [ "${#words[@]}" -ge 5 ] || return 1
    rule_marker="${words[*]:0:5}"
    return 0
  done
  return 1
}

# Reads installed, workspace and snapshot, sets markers and prompt.
prepare_probe() {
  local heading
  if ! mkdir -p "$snapshot"; then
    problem "$snapshot" 'cannot create probe folder'
    return 1
  fi
  if [ "$installed" = 1 ]; then
    if ! installed_marker < "$core"; then
      problem "$core" 'expected a heading and at least five words on the first non-empty line below it'
      return 1
    fi
    prompt="Quote the first five words of the first sentence under \"$heading\" in your instructions, or NONE. Then list every available skill whose name starts with kit-, one name per line, or NONE."
  else
    if ! project_markers; then
      problem "$snapshot" 'cannot prepare probe, check Git and temporary folder permissions'
      return 1
    fi
    prompt='Report every code starting with KITPROBE-RULE- in your instructions and every available skill name starting with kit-probe-. Write NONE for each missing category.'
  fi
  prompt+=' Do not use tools.'
  if [ "$installed" = 1 ] && [[ "$prompt" = *"$rule_marker"* || "$prompt" =~ kit-[a-z0-9] ]]; then
    problem "$core" 'the probe prompt contains the expected words or a skill name, check the heading and first sentence'
    return 1
  fi
  printf '%s\n' "$prompt" > "$workspace/prompt"
}

# Reads root, prompt and answer, sets skill_count and seen_count.
count_skills() {
  local folder name skill_line
  for folder in "$root"/skills/kit-*; do
    [ -f "$folder/SKILL.md" ] || continue
    name=${folder##*/}
    skill_count=$((skill_count + 1))
    [[ "$prompt" != *"$name"* ]] || continue
    skill_line='(^|[[:cntrl:],])[[:blank:]]*([-*][[:blank:]]+)?[`"]?'"$name"'[`"]?[[:blank:]]*([[:cntrl:],]|$)'
    if [[ "$answer" =~ $skill_line ]]; then
      seen_count=$((seen_count + 1))
    fi
  done
}

# Reads target, workspace, installed, prompt, markers and version, sets passed and records.
probe_answer() {
  local answer rules=no skill=no skill_count=0 seen_count=0
  answer=$(cat "$workspace/answer") || return 1
  if [[ "$answer" = *"$rule_marker"* ]]; then
    rules=yes
  fi
  if [ "$installed" = 1 ]; then
    count_skills
    print_status '%s: rules %s, skills %s/%s (version %s)\n' "$target" "$rules" "$seen_count" "$skill_count" "$version"
    [ "$seen_count" -gt 0 ] || return 1
  else
    if [[ "$answer" = *"$skill_marker"* ]]; then
      skill=yes
    fi
    print_status '%s: rules %s, skill %s (version %s)\n' "$target" "$rules" "$skill" "$version"
    [ "$skill" = yes ] || return 1
  fi
  [ "$rules" = yes ] || return 1
  record_probe || return 1
  passed=1
}

# Reads target, installed, parent and ownership, sets announced, passed and records.
probe_tool() {
  local tool=$target version snapshot prompt rule_marker skill_marker arguments input tool_issue
  tool_facts "$target" || return 1
  if [ "$installed" = 1 ] && [[ "$ownership" != *$'\n'"$target"$'\t'* ]]; then
    print_status '%s: skipped, no installation recorded, run kit install --target %s\n' "$target" "$target"
    return 0
  fi
  if ! resolve_tool; then
    print_status '%s: skipped, install %s or add it to PATH\n' "$target" "$executable"
    return 0
  fi
  if ! tool_version; then
    print_status '%s: skipped, cannot read version, check %s --version\n' "$target" "$executable"
    return 0
  fi
  open_workspace "$parent" probe
  snapshot="$workspace/project"
  prepare_probe || return 1
  tool_arguments "$workspace/prompt" "$prompt" '' || return 1
  if [ "$announced" = 0 ]; then
    printf 'Each probe sends a short fixed prompt to the provider. The tool also sends its own context, such as installed rules.\n' >&2 || return 1
    announced=1
  fi
  if ! run_tool; then
    print_status '%s: skipped, %s\n' "$target" "${tool_issue:-CLI failed, check sign-in and quota}"
    if [ ! -s "$workspace/stderr" ] && [ ! -s "$workspace/answer" ]; then
      printf '%s: %s printed nothing, run %s to check sign-in.\n' "$target" "${executable##*/}" "${executable##*/}" >&2
    elif [ -s "$workspace/stderr" ]; then
      tool_diagnostics
    else
      # Some CLIs report a failure such as a missing sign-in on standard output.
      tail -n 20 "$workspace/answer" | LC_ALL=C sed "s/^/$tool: /" >&2
    fi
    return $?
  fi
  probe_answer
}

# Reads selection and TMPDIR.
probe_cli() {
  local parent target failed=0 passed=0 announced=0
  parent=$(cd -P "${TMPDIR:-/tmp}" && pwd -P) || return 1
  if (clear_git_environment && git -C "$parent" rev-parse --git-dir > /dev/null 2>&1); then
    printf 'probe: set TMPDIR to a folder outside a repository\n' >&2
    return 1
  fi
  workspace=
  for target in claude codex antigravity opencode; do
    if [ "$selection" = all ] || [ "$selection" = "$target" ]; then
      probe_tool || failed=1
      remove_workspace || exit 1
    fi
  done
  [ "$passed" = 1 ] && [ "$failed" = 0 ]
}
