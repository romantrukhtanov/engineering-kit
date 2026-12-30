# shellcheck shell=bash

# Track object depth so script names and nested metadata cannot imply dependencies.
manifest_keys() {
  awk '
    {
      while (match($0, /"([^"\\]|\\.)*"|[][{}:,]|true|false|null|[-+.0-9eE]+/)) {
        token = substr($0, RSTART, RLENGTH)
        $0 = substr($0, RSTART + RLENGTH)
        if (token == "{" || token == "[") {
          if (depth == 1) section = key
          depth++
        } else if (token == "}" || token == "]") {
          depth--
        } else if (token == ":") {
          key = substr(last, 2, length(last) - 2)
          if (depth == 1) print "field:" key
          if (depth == 2 && section ~ /^(dependencies|devDependencies|peerDependencies|optionalDependencies)$/) print "dep:" key
          if (depth == 2 && section == "scripts") print "script:" key
        } else if (depth == 1 && key == "private" && last == ":" && token == "true") {
          print "private"
        }
        last = token
      }
    }
  ' "$1"
}

inspect_package() {
  local folder=$1 manifest="$1/package.json" dependency web=0 missing='' tools='' keys
  [ -d "$folder" ] && [ ! -L "$folder" ] || return 0
  if [ -f "$folder/tsconfig.json" ]; then
    has_typescript=1
  fi
  [ -f "$manifest" ] && [ ! -L "$manifest" ] || return 0
  if ! keys=$(manifest_keys "$manifest"); then
    problem "$manifest" 'cannot inspect package manifest'
    return 1
  fi
  if grep -Eq '^dep:(react|react-dom|next|vue|svelte|@angular/core)$' <<< "$keys"; then
    web=1
    detected+=' frontend'
  fi
  if grep -Eq '^dep:(express|fastify|@nestjs/core|koa|hono)$' <<< "$keys"; then
    detected+=' service'
  fi
  if grep -Eq '^dep:(grammy|telegraf|node-telegram-bot-api)$' <<< "$keys"; then
    detected+=' service telegram'
  fi
  if grep -Eq '^field:(exports|publishConfig|types)$' <<< "$keys" && ! grep -Fxq private <<< "$keys"; then
    detected+=' library'
  fi
  if grep -Eq '^dep:(react|react-dom)$' <<< "$keys"; then
    has_react=1
  fi
  if grep -Fxq dep:typescript <<< "$keys"; then
    has_typescript=1
  fi
  for dependency in typescript eslint oxlint prettier; do
    if grep -Fxq "dep:$dependency" <<< "$keys"; then
      tools+=" $dependency"
    fi
  done
  if [ ! -f "$folder/tsconfig.json" ] && { [ "$web" = 1 ] || grep -Fxq dep:typescript <<< "$keys"; }; then
    missing+=' tsconfig.json'
  fi
  for dependency in lint typecheck test build; do
    if ! grep -Fxq "script:$dependency" <<< "$keys"; then
      missing+=" $dependency"
    fi
  done
  if [ -n "$tools$missing" ]; then
    print_status 'init: %s%s%s\n' "$folder" "${tools:+ declares$tools}" "${missing:+ check coverage for$missing}"
  fi
}

# Recognize the two previously shipped instruction formats only.
legacy_profile_block() {
  local body="Profiles: $1" format=${2:-2}
  body+=$'\n'"<!-- profile-format: $format -->"
  body+=$'\nRead `docs/architecture.md` for scope and exceptions. Use `kit profiles --path` or `~/.local/share/engineering-kit/profiles` to locate the installed profiles.'
  body+=$'\nRead each selected profile’s `AGENTS.section.md` and resolve its rule links relative to that profile. If unavailable, report the missing profiles.'
  if [ "$format" = 2 ]; then
    body+=$'\nUse the project root for docs/architecture.md. Look for shared rule references in the base profile when absent locally.'
  fi
  expected_block "$body"
}

check_init_paths() {
  local destination
  if [ ! . -ef "$PWD" ]; then
    problem path 'project moved during setup, retry init'
    return 1
  fi
  if [ "$create_guides" = 1 ] && ! safe_folder "$PWD/docs/rules" "$PWD"; then
    problem docs/rules 'expected ordinary directories without symlinks'
    return 1
  fi
  for destination in AGENTS.md "$architecture"; do
    if [ "$create_guides" = 0 ] && [ "$destination" = "$architecture" ]; then
      continue
    fi
    if ! safe_file "$destination"; then
      problem "$destination" 'expected a regular file without symlinks'
      return 1
    fi
  done
  if [ -s AGENTS.override.md ]; then
    problem path 'non-empty AGENTS.override.md takes precedence. Keep standalone mode or consolidate instructions into AGENTS.md first'
    return 1
  fi
  check_profile_mode init
}

unchanged_agents() {
  if [ "$agents_present" = 1 ]; then
    [ -f AGENTS.md ] && printf '%s' "$original" | cmp -s - AGENTS.md
  else
    [ ! -e AGENTS.md ] && [ ! -L AGENTS.md ]
  fi
}

write_selection() (
  local target=selection
  umask 077
  write_text "$storage/config.json" "$1"
)

plan_page() {
  local destination=$1 template=$2
  if [ "$destination" != "$architecture" ] && [ -f "$destination" ]; then
    return 0
  fi
  if ! safe_file "$destination"; then
    problem "$destination" 'expected a regular file'
    return 1
  fi
  [ ! -e "$destination" ] || return 0
  if ! safe_folder "${template%/*}" "$root" || ! safe_file "$template" || [ ! -s "$template" ] || [ ! -r "$template" ]; then
    problem "$template" 'restore the missing or unreadable project template'
    return 1
  fi
  page_paths[page_count]=$destination
  page_sources[page_count]=$template
  page_count=$((page_count + 1))
}

find_contribution_guide() (
  local directory candidate
  shopt -s nocasematch
  for directory in .github . docs; do
    [ ! -L "$directory" ] || continue
    for candidate in "$directory"/*; do
      case "${candidate##*/}" in
        CONTRIBUTING | CONTRIBUTING.md | CONTRIBUTING.markdown | CONTRIBUTING.rst | CONTRIBUTING.txt)
          if [ -f "$candidate" ]; then
            printf '%s\n' "${candidate#./}"
            return 0
          fi
          ;;
      esac
    done
  done
  return 0
)

plan_guides() {
  local profile topic topics
  plan_page "$architecture" "$starter" || return 1
  contribution_guide=$(find_contribution_guide) || return 1
  if [ -z "$contribution_guide" ] && [[ " $selected " = *' oss '* ]]; then
    contribution_guide=CONTRIBUTING.md
    plan_page "$contribution_guide" "$root/profiles/base/project/CONTRIBUTING.md" || return 1
  fi
  for profile in $selected; do
    case "$profile" in
      base)
        topics='naming errors module-boundaries verification'
        if [ "$has_typescript" = 1 ]; then
          topics+=' strict-types'
        fi
        if [ "$has_react" = 1 ]; then
          topics+=' react-components'
        fi
        ;;
      frontend) topics='web-ui' ;;
      library) topics='api-contracts package-release' ;;
      oss) topics=contributions ;;
      service) topics=service-boundaries ;;
      telegram) topics=bot-updates ;;
      *) continue ;;
    esac
    for topic in $topics; do
      plan_page "docs/rules/$topic.md" "$root/profiles/$profile/project/$topic.md" || return 1
    done
  done
}

# Keep the staged links until all writes succeed.
finish_pages() {
  trap '' HUP INT QUIT PIPE TERM
  local position destination pending cleanup_status=0
  if [ -n "$page_folder" ]; then
    for ((position = 0; position < page_count; position++)); do
      pending="$page_folder/$position"
      destination=${page_paths[position]}
      if [ "$committed" = 0 ] && [ ! -L docs ] && [ ! -L docs/rules ] &&
        [ ! -L "$destination" ] && [ "$pending" -ef "$destination" ] &&
        cmp -s "${page_sources[position]}" "$destination"; then
        if ! rm -f "$destination"; then
          printf 'init: could not roll back %s\n' "$destination" >&2
          cleanup_status=1
        fi
      fi
      if ! rm -f "$pending"; then
        printf 'init: could not clean up %s\n' "$pending" >&2
        cleanup_status=1
      fi
    done
    rmdir "$page_folder" || cleanup_status=1
  fi
  if [ "$committed" = 0 ] && [ ! -L docs ]; then
    if [ "$made_rules" = 1 ]; then
      rmdir docs/rules 2> /dev/null || :
    fi
    if [ "$made_docs" = 1 ]; then
      rmdir docs 2> /dev/null || :
    fi
  fi
  if [ "$cleanup_status" != 0 ]; then
    problem path 'cleanup incomplete, inspect the reported files'
    return 1
  fi
}

publish_init() (
  local page_folder='' made_docs=0 made_rules=0 committed=0
  local position destination pending page_mode
  trap 'finish_pages || exit 1' EXIT
  trap 'exit 1' HUP INT QUIT PIPE TERM
  if [ "$page_count" -gt 0 ]; then
    page_folder=$(mktemp -d ./.kit.XXXXXXXX) || exit 1
    printf -v page_mode '%o' "$((0666 & ~8#$caller_mask))"
    if [ ! -d docs ]; then
      mkdir docs || exit 1
      made_docs=1
    fi
    for ((position = 0; position < page_count; position++)); do
      destination=${page_paths[position]}
      pending="$page_folder/$position"
      [ . -ef "$PWD" ] || exit 1
      safe_folder "$PWD/docs/rules" "$PWD" || exit 1
      if [[ "$destination" = docs/rules/* ]] && [ ! -d docs/rules ]; then
        mkdir docs/rules || exit 1
        made_rules=1
      fi
      cat "${page_sources[position]}" > "$pending" && chmod "$page_mode" "$pending" || exit 1
      if ! safe_folder "$PWD/docs/rules" "$PWD" || [ -e "$destination" ] ||
        [ -L "$destination" ] || ! ln "$pending" "$destination"; then
        problem "$destination" 'cannot create the page with a hard link. Check permissions and concurrent changes'
        exit 1
      fi
    done
  fi
  check_init_paths && unchanged_agents || exit 1
  trap '' HUP INT QUIT PIPE TERM
  if ! read_selection "$storage" || [ "$selection_text" != "$initial_text" ]; then
    problem "$storage/config.json" 'selection changed during setup'
    exit 1
  fi
  if [ "$update_selection" = 1 ]; then
    write_selection "$config_text" || exit 1
  fi
  if [ "$instructions" != "$original" ] && ! write_text ./AGENTS.md "$instructions"; then
    if [ "$update_selection" = 1 ] && read_selection "$storage" && [ "$selection_text" = "$config_text" ]; then
      if [ -n "$initial_text" ]; then
        write_selection "$initial_text" || exit 1
      else
        remove_file "$storage/config.json" || exit 1
      fi
    fi
    exit 1
  fi
  committed=1
  for ((position = 0; position < page_count; position++)); do
    print_status 'init: created %s\n' "${page_paths[position]}"
  done
  if [ "$update_selection" = 1 ]; then
    print_status 'init: saved %s/config.json\n' "$storage"
  fi
  if [ "$instructions" != "$original" ]; then
    if [ "$agents_present" = 1 ]; then
      print_status 'init: updated AGENTS.md\n'
    else
      print_status 'init: created AGENTS.md\n'
    fi
  fi
)

init_project() {
  local storage stored_profiles selection_issue selection_text initial_text config_text update_selection=0
  local format=2 normalized expected_text instructions executable
  local contribution_guide=''
  local has_react=0 has_typescript=0 page_count=0 position
  local -a page_paths page_sources
  local target=init folder_issue file_text agents_present=0 original='' before='' after='' block='' expected=''
  local start=$global_start end='<!-- engineering-kit:profiles:end -->'
  local requested_explicitly=$requested_profiles folder package detected='' previous='' selected=base profile answer
  local architecture=docs/architecture.md starter="$root/profiles/base/starter/docs/architecture.md"
  cd -P -- "$1" || return 1
  if [[ "$PWD" = / || . -ef "$HOME" || . -ef "$root" || "$PWD" = *$'\n'* || "$PWD" = *$'\t'* ]]; then
    problem path 'choose a project folder'
    return 1
  fi
  check_init_paths || return 1
  executable=$(type -P kit || :)
  if [ ! "$executable" -ef "$root/bin/kit" ]; then
    print_status 'init: add %s/bin to PATH so agents can locate the selected profiles\n' "$root"
  fi
  if [ -f CLAUDE.md ] && [ ! CLAUDE.md -ef AGENTS.md ] && ! grep -Fq 'AGENTS.md' CLAUDE.md; then
    print_status 'init: check that Claude reads AGENTS.md. Consider importing @AGENTS.md in CLAUDE.md\n'
  fi
  if [ -f AGENTS.md ]; then
    agents_present=1
    if ! read_text AGENTS.md; then
      problem AGENTS.md 'cannot read instructions'
      return 1
    fi
    original=$file_text
    if ! split_block; then
      problem AGENTS.md 'check file permissions and profile markers'
      return 1
    fi
  fi
  if [ -n "$block" ]; then
    previous=${block#*$'\nProfiles: '}
    previous=${previous%%$'\n'*}
    previous=${previous%$'\r'}
    normalized=${block//$'\r\n'/$'\n'}
    if [[ "$normalized" = *$'\n<!-- profile-format: 1 -->\n'* ]]; then
      format=1
    fi
    legacy_profile_block "$previous" "$format" || return 1
    expected_text=${expected//$'\r\n'/$'\n'}
    if [[ ! "$previous" =~ ^base(\ [a-z0-9-]+)*$ || "${normalized%$'\n'}" != "${expected_text%$'\n'}" ]]; then
      problem AGENTS.md 'unexpected profile block, save custom text outside the markers and remove the block before retrying'
      return 1
    fi
  fi
  storage=$(project_storage "$PWD") || return 1
  if ! read_selection "$storage"; then
    problem "$storage/config.json" "$selection_issue"
    return 1
  fi
  initial_text=$selection_text
  inspect_package . || return 1
  for folder in apps packages; do
    [ -d "$folder" ] && [ ! -L "$folder" ] || continue
    for package in "$folder"/*; do
      inspect_package "$package" || return 1
    done
  done
  if [ -z "$requested_profiles" ]; then
    requested_profiles=$detected
  fi
  local choices=" ${stored_profiles:-$previous}$requested_profiles "
  if [[ "$choices" = *' telegram '* ]]; then
    choices+='service '
  fi
  for profile in base $choices; do
    if [[ " $available_profiles " != *" $profile "* ]]; then
      problem "$profile" 'missing profile in this installation'
      return 1
    fi
  done
  for profile in $available_profiles; do
    if [ "$profile" != base ] && [[ "$choices" = *" $profile "* ]]; then
      selected+=" $profile"
    fi
  done
  print_status 'init: profiles %s\n' "$selected"
  if [ "$stored_profiles" != "$selected" ]; then
    update_selection=1
    config_text='{"profiles": ["'${selected// /\", \"}'"]}'$'\n'
  fi
  instructions=$original
  if [ "$create_guides" = 1 ]; then
    local leftover
    for leftover in ./.kit.????????; do
      if [ -d "$leftover" ] && [ ! -L "$leftover" ]; then
        print_status 'init: possible interrupted setup, inspect %s before cleanup\n' "$leftover"
      fi
    done
    plan_guides || return 1
    instructions="$before$after"
    if [ -z "$instructions" ] && { [ "$agents_present" = 0 ] || [ -n "$block" ]; }; then
      instructions=$'# Development\n\n'
      if [ -n "$contribution_guide" ]; then
        instructions+="Read \`$contribution_guide\` for contribution instructions. "
      fi
      instructions+=$'See `docs/architecture.md` and the relevant guides in `docs/rules/`. Follow any additional `AGENTS.md` files along the path to the code you change.\n'
    fi
    if [ "$page_count" -gt 0 ] && [ ! -w . ]; then
      problem path 'guide creation requires a writable project root'
      return 1
    fi
  fi
  if [ "$instructions" != "$original" ] && [ "$agents_present" = 1 ] && [ ! -w AGENTS.md ]; then
    problem AGENTS.md 'cannot migrate read-only profile block'
    return 1
  fi
  if [ "$update_selection" = 0 ] && [ "$instructions" = "$original" ] && [ "$page_count" = 0 ]; then
    print_status 'init: unchanged\n'
    return 0
  fi
  if [ -z "$requested_explicitly" ] && [ "$dry_run" = 0 ]; then
    print_status 'Pass --profile to choose explicitly. Apply these profiles? [y/N] '
    if ! IFS= read -r answer && [ -z "$answer" ]; then
      problem profiles 'pass --profile for non-interactive use'
      return 1
    fi
    case "$answer" in
      y | Y | yes | Yes | YES) ;;
      *) return 0 ;;
    esac
  fi
  check_init_paths || return 1
  if ! unchanged_agents; then
    problem path 'project files changed during setup, retry init'
    return 1
  fi
  if [ "$dry_run" = 1 ]; then
    for ((position = 0; position < page_count; position++)); do
      write_text "$PWD/${page_paths[position]}" '' "${page_sources[position]}" || return 1
    done
    if [ "$update_selection" = 1 ]; then
      write_text "$storage/config.json" "$config_text" || return 1
    fi
    if [ "$instructions" != "$original" ]; then
      write_text "$PWD/AGENTS.md" "$instructions" && rules_diff AGENTS.md "$instructions" || return 1
    fi
  elif ! publish_init; then
    problem path 'could not finish setup, check permissions and concurrent changes'
    return 1
  fi
  if [ "$page_count" -gt 0 ]; then
    print_status 'init: adapt new drafts to project conventions and verify commands before committing.\n'
  fi
}
