#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/profile-common.bash" || exit 1

local_only_init() {
  local before
  before=$(checksum .) &&
    kit 0 init --profile oss && [ "$before" = "$(checksum .)" ] &&
    kit 0 profiles --project && reported '/oss/' &&
    kit 0 init --guides --profile library && [ -f CONTRIBUTING.md ] &&
    mv docs/rules/errors.md docs/rules/failures.md && rm CONTRIBUTING.md &&
    before=$(checksum .) && kit 0 init --profile frontend && [ "$before" = "$(checksum .)" ] &&
    kit 0 init < /dev/null && [ "$before" = "$(checksum .)" ] &&
    kit 2 init --guides --guides && kit 2 vendor --guides .
}

private_guides() {
  mkdir -p packages/web && printf '{}' > packages/web/tsconfig.json &&
    printf '{"scripts":{"react":"echo no"},"dependencies":{"express":"1"}}' > package.json &&
    kit 0 init --guides <<< yes && [ ! -e CONTRIBUTING.md ] &&
    ! grep -qi contributing AGENTS.md && [ -f docs/rules/service-boundaries.md ] &&
    [ -f docs/rules/strict-types.md ] && [ ! -e docs/rules/react-components.md ] &&
    [ ! -e docs/rules/web-ui.md ] && grep -qi draft docs/rules/naming.md &&
    kit 0 init --guides --profile oss && [ -f CONTRIBUTING.md ]
}

local_legacy() {
  local before settings
  legacy_instructions 2 > AGENTS.md && before=$(checksum .) &&
    kit 0 init --profile base && [ "$before" = "$(checksum .)" ] &&
    kit 0 profiles --project && reported '/frontend/' &&
    settings=$("$cli" task-dir test) && settings=${settings%/tasks/test}/config.json &&
    printf '{"profiles":["base"]}\n' > "$settings" &&
    kit 0 init --profile service && [ "$before" = "$(checksum .)" ] &&
    kit 0 profiles --project && reported '/service/' && ! reported '/frontend/'
}

guide_inventory() {
  local template destination
  printf '{"dependencies":{"react":"1","typescript":"1"}}' > package.json &&
    kit 0 init --guides --profile oss --profile telegram --profile library --profile frontend || return 1
  for template in "$checkout"/profiles/*/project/*.md; do
    destination=docs/rules/${template##*/}
    if [ "${template##*/}" = CONTRIBUTING.md ]; then
      destination=CONTRIBUTING.md
    fi
    cmp "$template" "$destination" && grep -q '^> Draft' "$destination" || return 1
  done
}

profile_check guide_inventory "every registered guide is reachable and labeled as a draft" quick
profile_check local_only_init "normal init never writes project files or restores deleted pages" quick
profile_check private_guides "contributor template requires oss and stack detection ignores script names" quick

project_guides() {
  local before
  printf '{"dependencies":{"react":"1"},"devDependencies":{"typescript":"1"}}' > package.json &&
    kit 0 init --guides --dry-run --profile library --profile oss && reported 'docs/rules/package-release.md' &&
    [ ! -e docs ] && [ ! -e CONTRIBUTING.md ] &&
    kit 0 init --guides --profile library --profile oss && grep -q 'CONTRIBUTING.md' AGENTS.md &&
    grep -q 'docs/rules' CONTRIBUTING.md && [ -f docs/rules/naming.md ] && [ -f docs/rules/errors.md ] &&
    [ -f docs/rules/strict-types.md ] && [ -f docs/rules/react-components.md ] &&
    [ -f docs/rules/api-contracts.md ] && [ -f docs/rules/package-release.md ] && [ -f docs/rules/contributions.md ] &&
    [ ! -e docs/rules/web-ui.md ] && [ ! -e docs/rules/service-boundaries.md ] &&
    ! grep -Eri 'engineering.kit|kit profiles|\.kit/|kit-' docs AGENTS.md CONTRIBUTING.md &&
    printf personal > docs/rules/naming.md && printf team > CONTRIBUTING.md &&
    before=$(checksum .) && kit 0 init --guides --profile library && [ "$before" = "$(checksum .)" ] &&
    kit 0 init --guides --profile telegram && [ -f docs/rules/service-boundaries.md ] && [ -f docs/rules/bot-updates.md ] &&
    printf personal | cmp - docs/rules/naming.md && printf team | cmp - CONTRIBUTING.md
}

guide_safety() {
  local before
  mkdir docs && ln -s .. docs/rules && before=$(checksum .) &&
    kit 1 init --guides --profile frontend && [ "$before" = "$(checksum .)" ] &&
    [ ! -e ../naming.md ] && [ ! -e "$HOME/.kit" ] && rm docs/rules &&
    ln -s missing CONTRIBUTING.md && kit 1 init --guides --profile oss && [ ! -e docs/rules ]
}

existing_contribution_guide() {
  mkdir docs && printf team > docs/CONTRIBUTING.md &&
    kit 0 init --guides --profile library && [ ! -e CONTRIBUTING.md ] &&
    grep -Fq 'docs/CONTRIBUTING.md' AGENTS.md && printf team | cmp - docs/CONTRIBUTING.md &&
    mkdir other other/.github && printf team > other/.github/CONTRIBUTING.md &&
    kit 0 init --guides --profile oss other && [ ! -e other/CONTRIBUTING.md ] &&
    grep -Fq '.github/CONTRIBUTING.md' other/AGENTS.md &&
    mkdir lower && printf team > lower/contributing.rst &&
    kit 0 init --guides --profile oss lower && grep -q 'contributing.rst' lower/AGENTS.md &&
    [ ! -e lower/CONTRIBUTING.md ] &&
    ln -s docs/CONTRIBUTING.md CONTRIBUTING.md &&
    kit 0 init --guides --profile base && [ -L CONTRIBUTING.md ] && printf team | cmp - CONTRIBUTING.md
}

guide_rollback() {
  local before
  cat > ../fail-link.bash << 'FAIL'
ln() {
  if [ "${!#}" = docs/rules/errors.md ]; then
    return 1
  fi
  command ln "$@"
}
FAIL
  before=$(checksum .) && BASH_ENV="$PWD/../fail-link.bash" kit 1 init --guides --profile library &&
    reported 'docs/rules/errors.md' && [ "$before" = "$(checksum .)" ] && [ ! -e "$HOME/.kit" ]
}

guide_cleanup_failure() {
  cat > ../fail-cleanup.bash << 'FAIL'
ln() {
  if [ "${!#}" = docs/rules/errors.md ]; then
    return 1
  fi
  command ln "$@"
}
rm() {
  if [ "${!#}" = docs/architecture.md ]; then
    return 1
  fi
  command rm "$@"
}
FAIL
  BASH_ENV="$PWD/../fail-cleanup.bash" kit 1 init --guides --profile oss &&
    reported 'cleanup incomplete' && reported 'could not roll back docs/architecture.md' && [ -f "$architecture" ] &&
    [ ! -e CONTRIBUTING.md ] && [ ! -e docs/rules ] && [ -z "$(find . -name '.kit.*')" ]
}

interrupted_guides() {
  local before
  cat > ../interrupt.bash << 'SIGNAL'
ln() {
  command ln "$@" || return 1
  if [ "${!#}" = docs/rules/naming.md ]; then
    /bin/sh -c 'kill -TERM "$PPID"'
  fi
}
SIGNAL
  before=$(checksum .) && BASH_ENV="$PWD/../interrupt.bash" kit 1 init --guides --profile oss &&
    [ "$before" = "$(checksum .)" ] && [ ! -e "$HOME/.kit" ]
}

manifest_detection() {
  cat > package.json << 'MANIFEST'
{
  "scripts": {
    "react": "echo \"typescript\""
  },
  "examples": [{"dependencies":{"koa":"1"}}],
  "peerDependencies": {
    "vue": "3"
  }
}
MANIFEST
  printf 'awk() { return 1; }\n' > ../no-awk.bash &&
    BASH_ENV="$PWD/../no-awk.bash" kit 1 init --profile base && reported 'cannot inspect package manifest' &&
    ln -s .. docs && kit 0 init <<< yes && reported 'profiles base frontend' &&
    ! reported 'frontend service' && rm docs &&
    kit 0 init --guides --profile frontend && [ -f docs/rules/web-ui.md ] &&
    [ ! -e docs/rules/react-components.md ] && [ ! -e docs/rules/strict-types.md ]
}

profile_check interrupted_guides "termination during publication rolls guides back" quick
profile_check manifest_detection "manifest detection checks dependency sections and reports failures" quick
profile_check guide_cleanup_failure "rollback continues after one page cannot be removed" quick
profile_check existing_contribution_guide "reuse existing contributor guides" quick
profile_check guide_rollback "a failed link rolls back all new pages" quick
profile_check project_guides "project guides follow the stack and stay project-owned" quick
profile_check guide_safety "linked guide locations prevent all writes" quick

init_replaced() {
  local scenario
  cat > ../prompt.bash << 'PROMPT'
read() {
  builtin read "$@" || return 1
  if [ "${!#}" = answer ]; then
    case "$prompt_change" in
      replace) mv "$PWD" "$PWD.old" && mkdir "$PWD" && printf mine > "$PWD/AGENTS.md" ;;
      override) printf mine > AGENTS.override.md ;;
      manifest) mkdir .agents && touch .agents/engineering-kit.tsv ;;
      edit) printf mine > AGENTS.md ;;
    esac
  fi
}
PROMPT
  for scenario in replace override manifest edit; do
    mkdir "$scenario" && BASH_ENV="$PWD/../prompt.bash" prompt_change="$scenario" kit 1 init "$@" "$scenario" <<< yes &&
      [ ! -e "$scenario/docs" ] || return 1
  done
  printf mine | cmp - replace/AGENTS.md && printf mine | cmp - edit/AGENTS.md && [ ! -e replace.old/docs ]
}

init_rollback() {
  local before
  cat > ../failure.bash << 'FAIL'
mv() {
  case "${!#}" in
    *AGENTS.md) return 1 ;;
  esac
  command mv "$@"
}
FAIL
  legacy_instructions 2 > AGENTS.md && cp AGENTS.md ../original && before=$(checksum .) && BASH_ENV="$PWD/../failure.bash" kit 1 init --guides --profile base &&
    [ ! -e docs ] && [ "$before" = "$(checksum .)" ] && cmp ../original AGENTS.md && kit 0 profiles --project && [ ! -s "$log" ] &&
    printf mine > AGENTS.md && kit 0 init --guides --profile base && legacy_instructions 2 > AGENTS.md &&
    BASH_ENV="$PWD/../failure.bash" kit 1 init --guides --profile frontend &&
    kit 0 profiles --project && ! reported '/frontend/' && reported '/base/' &&
    rm "$architecture" && before=$(checksum .) &&
    mv "$checkout/profiles/base/starter/$architecture" ../outside &&
    kit 1 init --guides --profile base && reported 'architecture.md' && [ "$before" = "$(checksum .)" ]
}

init_edges() {
  local before
  mkdir home && ln -s "$PWD/home" alias && HOME="$PWD/alias" kit 1 init --guides --profile base home &&
    printf '{"main":"index.js","dependencies":{"express":"1"}}' > package.json &&
    printf yes | kit 0 init --guides && reported 'profiles base service' &&
    printf '%s' "$(cat AGENTS.md)" > ../trimmed && cp ../trimmed AGENTS.md &&
    kit 0 init --guides --profile service && cmp AGENTS.md ../trimmed &&
    kit 0 init --guides --profile frontend && reported 'base frontend service' &&
    mkdir nested && git init -q nested && before=$(checksum nested) &&
    kit 1 vendor nested && [ "$before" = "$(checksum nested)" ]
}

init_markers() {
  printf '~~~md\n%s\n%s\n~~~\n' "$start" "$end" > AGENTS.md &&
    kit 0 init --guides --dry-run --profile frontend && reported 'profiles base frontend' &&
    printf '~~~md\n<!-- engineering-kit:profiles:start -->\n~~~\n' > AGENTS.md &&
    kit 0 vendor --profile library . && mkdir app && kit 1 init --profile frontend app &&
    [ ! -e app/AGENTS.md ] && kit 0 vendor --remove . &&
    printf personal > AGENTS.override.md && kit 1 init --profile library && reported 'non-empty AGENTS.override.md'
}

legacy_instructions() {
  printf '%s\n' '<!-- engineering-kit:profiles:start -->' 'Profiles: base frontend' "<!-- profile-format: $1 -->"
  cat << 'LEGACY'
Read `docs/architecture.md` for scope and exceptions. Use `kit profiles --path` or `~/.local/share/engineering-kit/profiles` to locate the installed profiles.
Read each selected profile’s `AGENTS.section.md` and resolve its rule links relative to that profile. If unavailable, report the missing profiles.
LEGACY
  if [ "$1" = 2 ]; then
    printf '%s\n' 'Use the project root for docs/architecture.md. Look for shared rule references in the base profile when absent locally.'
  fi
  printf '%s\n' '<!-- engineering-kit:profiles:end -->'
}

profile_check local_legacy "default init imports legacy selection without editing the project" quick

init_upgrade() {
  local version
  for version in 1 2; do
    mkdir "$version" && legacy_instructions "$version" > "$version/AGENTS.md" &&
      printf 'User notes\n' >> "$version/AGENTS.md" && cp "$version/AGENTS.md" ../original &&
      kit 0 init --guides --dry-run --profile base "$version" && reported 'base frontend' &&
      cmp ../original "$version/AGENTS.md" && kit 0 init --guides --profile base "$version" &&
      printf 'User notes\n' | cmp - "$version/AGENTS.md" &&
      kit 0 profiles --project "$version" && reported '/frontend/AGENTS.section.md' &&
      kit 0 init --guides --profile frontend --dry-run "$version" && reported 'Nothing would change' || return 1
  done
}

private_profiles() {
  local settings before
  kit 0 profiles --project && [ ! -s "$log" ] && [ ! -e "$HOME/.kit" ] &&
    kit 0 init --dry-run --profile frontend && [ ! -e "$HOME/.kit" ] &&
    kit 0 init --guides --profile frontend && ! grep -Ei 'engineering.kit|profile|\.kit/' AGENTS.md "$architecture" &&
    settings=$("$cli" task-dir test) && settings=${settings%/tasks/test}/config.json &&
    [ "$(permission_bits "$settings")" = '-rw-------' ] && grep -Fq '"frontend"' "$settings" &&
    mkdir src && (cd src && kit 0 profiles --project && reported '/frontend/AGENTS.section.md') &&
    before=$(checksum .) && printf '{"profiles":["../outside"]}' > "$settings" &&
    kit 1 init --profile service && kit 1 profiles --project && [ "$before" = "$(checksum .)" ] &&
    mv "$settings" ../outside && ln -s "$PWD/../outside" "$settings" &&
    kit 1 init --profile service && kit 1 profiles --project && [ "$before" = "$(checksum .)" ]
}

selection_location() {
  local installed="$HOME/.local/share/engineering-kit"
  mkdir -p "$HOME/.local/share" Example && cp -R "$checkout" "$installed" &&
    "$installed/bin/kit" init --profile base Example > "$log" && reported 'PATH' || return 1
  if [ Example -ef example ]; then
    kit 0 profiles --project example && reported '/base/AGENTS.section.md' || return 1
  fi
  kit 0 profiles --project Example && reported '/base/AGENTS.section.md'
}

profile_check selection_location "default clone warns about PATH and resolves alternate case" quick
profile_check private_profiles "private profiles share the task key and reject untrusted settings" quick

init_messages() {
  ln -s missing AGENTS.md && kit 1 init --guides --profile base && reported 'AGENTS.md: expected' &&
    rm AGENTS.md && kit 0 init --guides --profile base && reported 'created AGENTS.md' &&
    reported 'created docs/architecture.md' && kit 0 init --guides < /dev/null && reported 'unchanged' &&
    kit 0 init --guides --profile library && reported 'config.json'
}

profile_check init_messages "init explains links and skips confirmation on a no-op" quick
profile_check init_upgrade "init upgrades an intact legacy block once" quick
init_replaced_guides() {
  init_replaced --guides
}

profile_check init_replaced_guides "guide mode rechecks project identity and conflicts" quick
profile_check init_replaced "init rechecks project identity and conflicts after confirmation" quick
profile_check init_rollback "failed instructions write rolls back new guides and selection" quick
profile_check init_edges "init handles aliases, EOF and nested modes" quick
profile_check init_markers "mode guards ignore examples and explain overrides" quick

global_init() {
  local before
  printf 'Project rules\r\n' > AGENTS.md && before=$(checksum .) &&
    kit 0 init --guides --dry-run --profile frontend && reported "would create" && [ "$before" = "$(checksum .)" ] &&
    kit 0 init --guides --profile frontend && reported 'profiles base frontend' &&
    printf 'Project rules\r\n' | cmp - AGENTS.md && kit 0 profiles --project && reported '/frontend/AGENTS.section.md' &&
    [ -f "$architecture" ] && [ -f docs/rules/web-ui.md ] && [ ! -e docs/rules/code.md ] && [ ! -e tooling ] &&
    [ ! -e .agents ] && [ ! -e .claude ] && [ ! -e "$config" ] &&
    printf mine > "$architecture" && before=$(checksum .) &&
    kit 0 init --guides --profile frontend . && [ "$before" = "$(checksum .)" ] &&
    kit 0 init --guides --profile telegram && reported 'profiles base frontend service telegram' &&
    printf mine | cmp - "$architecture" && kit 1 vendor . && [ ! -e "$manifest" ]
}

suggest_profiles() {
  mkdir -p 'plain folder/apps/web' 'plain folder/apps/api' &&
    printf '{"dependencies":{"react":"1"}}' > 'plain folder/apps/web/package.json' &&
    printf '{"dependencies":{"express":"1"}}' > 'plain folder/apps/api/package.json' &&
    kit 0 init 'plain folder' <<< n && reported 'base frontend service' && [ ! -e 'plain folder/AGENTS.md' ] &&
    kit 1 init 'plain folder' < /dev/null && [ ! -e 'plain folder/docs' ] &&
    kit 0 init --guides 'plain folder' <<< yes && reported 'tsconfig.json' &&
    kit 0 profiles --project 'plain folder' && reported '/frontend/AGENTS.section.md' && reported '/service/AGENTS.section.md' &&
    [ ! -e 'plain folder/.git' ] && [ ! -e 'plain folder/package.json' ]
}

init_conflicts() {
  local before
  kit 2 init --guides --profile nonexistent && kit 2 init --guides --with-tooling && kit 1 init --guides missing &&
    ln -s .. docs && kit 1 init --guides --profile base && [ ! -e AGENTS.md ] && rm docs &&
    ln -s ../outside AGENTS.md && kit 1 init --guides --profile base && [ ! -e ../outside ] && rm AGENTS.md &&
    kit 0 vendor --profile library . && before=$(checksum .) && kit 1 init --guides --profile frontend &&
    [ "$before" = "$(checksum .)" ] && kit 0 vendor --remove . &&
    kit 0 init --guides --profile library && reported 'profiles base library'
}

init_modes() {
  umask 027
  printf '{"private":true,"main":"index.js","dependencies":{"koa":"1"}}' > package.json &&
    kit 0 init --guides <<< yes && reported 'profiles base service' &&
    [ "$(permission_bits AGENTS.md)" = '-rw-r-----' ] &&
    [ "$(permission_bits "$architecture")" = '-rw-r-----' ] &&
    kit 0 profiles --path && reported '/profiles' &&
    kit 2 init --guides --profile xyz && reported 'init: unknown' &&
    printf 'custom\r\n' >> AGENTS.md && kit 0 init --guides --profile service &&
    grep -Fq custom AGENTS.md &&
    legacy_instructions 2 | sed 's/Read each/My notes/' > ../modified && cp ../modified AGENTS.md &&
    kit 1 init --guides --profile frontend && cmp ../modified AGENTS.md
}

profile_check init_modes "init honors permissions and protects custom text" quick
profile_check global_init "init keeps shared rules outside the project" quick
profile_check suggest_profiles "init suggests workspace profiles and waits for confirmation" quick
profile_check init_conflicts "init protects existing files and standalone installs" quick

one_profile() {
  kit 0 vendor --profile library "$PWD" && cmp "$api" "$checkout/profiles/library/$api" &&
    cmp docs/rules/code.md "$checkout/profiles/base/docs/rules/code.md" &&
    cmp "$architecture" "$(architecture_source)" && [ ! -e "$open_source" ] &&
    grep -Fxq "$project_start" AGENTS.md && kit 0 vendor --check "$PWD"
}

profile_order() {
  local rules_file
  printf mine > CLAUDE.md && printf override > AGENTS.override.md && printf tail > AGENTS.md &&
    kit 0 vendor --profile oss --profile library --profile oss . || return 1
  {
    printf '%s\n' "$start" && cat "$checkout/rules/core.md" &&
      printf '%s\n%s\n' "$end" "$project_start" &&
      cat "$checkout/profiles/base/AGENTS.section.md" && printf '\n' &&
      cat "$checkout/profiles/library/AGENTS.section.md" && printf '\n' &&
      cat "$checkout/profiles/oss/AGENTS.section.md" && printf '%s\n' "$project_end"
  } > ../blocks || return 1
  { cat ../blocks && printf tail; } | cmp - AGENTS.md &&
    { cat ../blocks && printf mine; } | cmp - CLAUDE.md &&
    { cat ../blocks && printf override; } | cmp - AGENTS.override.md &&
    kit 0 vendor --remove --profile library . && kit 0 vendor --check . || return 1
  for rules_file in AGENTS.md CLAUDE.md AGENTS.override.md; do
    grep -Fq $'project\t'"$rules_file#project"$'\t' "$manifest" &&
      grep -Fq "$open_source" "$rules_file" && ! grep -Fq "$api" "$rules_file" || return 1
  done
  kit 0 vendor --remove --profile base --profile oss . &&
    ! grep -Fq "$project_start" AGENTS.md CLAUDE.md AGENTS.override.md &&
    ! grep -q '^project' "$manifest" &&
    kit 0 vendor --remove . && printf tail | cmp - AGENTS.md &&
    printf mine | cmp - CLAUDE.md && printf override | cmp - AGENTS.override.md
}

nested_blocks() {
  local nested=.claude/CLAUDE.md
  mkdir .claude && printf 'private\r\n' > "$nested" && : > AGENTS.override.md &&
    kit 0 vendor --profile oss . && [ ! -s AGENTS.override.md ] && [ ! -e CLAUDE.md ] &&
    grep -Fxq "$start"$'\r' "$nested" && grep -Fxq "$project_start"$'\r' "$nested" &&
    grep -Fq "($open_source)" "$nested" && grep -Fq "$nested#project" "$manifest" &&
    printf 'updated section\n' >> "$checkout/profiles/oss/AGENTS.section.md" &&
    kit 1 vendor --check . && reported "$nested: missing or stale" &&
    kit 0 vendor . && grep -Fxq $'updated section\r' "$nested" &&
    { printf 'above\r\n' && awk '/project-rules:start/ {print "between\r"} {print}' "$nested" && printf tail; } > ../edited &&
    cp ../edited "$nested" && kit 0 vendor . && cmp ../edited "$nested" && kit 0 vendor --check . &&
    kit 0 vendor --remove --profile oss . && ! grep -Fq "$open_source" "$nested" &&
    grep -Fq docs/rules/code.md "$nested" && kit 0 vendor --check . &&
    kit 0 vendor --remove . && printf 'above\r\nbetween\r\nprivate\r\ntail' | cmp - "$nested"
}

switch_rules_file() {
  mkdir .claude && printf own > .claude/CLAUDE.md && printf override > AGENTS.override.md &&
    kit 0 vendor --profile base . && : > CLAUDE.md && kit 0 vendor . && cmp AGENTS.md CLAUDE.md &&
    printf own | cmp - .claude/CLAUDE.md && ! grep -Fq .claude/CLAUDE.md "$manifest" &&
    kit 0 vendor --check . && kit 0 vendor --remove . && [ ! -e AGENTS.md ] &&
    [ -f CLAUDE.md ] && [ ! -s CLAUDE.md ] && printf override | cmp - AGENTS.override.md
}

profile_usage() {
  local name folder expected_profiles=()
  for folder in "$checkout"/profiles/*/; do
    folder=${folder%/}
    expected_profiles+=("${folder##*/}")
  done
  kit 0 profiles && printf '%s\n' "${expected_profiles[@]}" | cmp - "$log" || return 1
  for name in base frontend library oss service; do
    grep -Fxq "$name" "$log" || return 1
  done
  kit 0 help && reported 'kit profiles' && reported '--profile <name>' &&
    kit 2 profiles extra && kit 2 vendor --profile base --check . && kit 2 vendor --profile ||
    return 1
  for name in unknown ../base BASE a.b '' 'two words'; do
    kit 2 vendor --profile "$name" . && grep -Fxq "vendor: unknown or invalid profile, available profiles: ${expected_profiles[*]}" "$log" || return 1
  done
  mv "$checkout/profiles" ../sources && ln -s ../sources "$checkout/profiles" &&
    kit 1 vendor . && reported 'profiles: remove the symbolic link' && rm "$checkout/profiles" &&
    mv ../sources "$checkout/profiles" &&
    ln -s repo ../alias && kit 1 vendor --profile base ../alias && reported 'real path' && [ ! -e AGENTS.md ]
}

project_edits() {
  local before
  printf 'private-tail\r\n' > AGENTS.md && kit 0 vendor --profile library . &&
    cp AGENTS.md ../original && printf '%s\n' "$project_start" >> AGENTS.md && before=$(checksum .) &&
    kit 1 vendor --remove . && reported 'damaged markers' && ! reported 'vendor: leaving' &&
    [ "$before" = "$(checksum .)" ] && cp ../original AGENTS.md &&
    grep -Fxq "$project_start"$'\r' AGENTS.md && kit 0 vendor --remove --profile library . &&
    kit 0 vendor --check . && cp AGENTS.md ../saved &&
    sed 's/^## Project rules/## private-edits/' ../saved > AGENTS.md && before=$(checksum .) &&
    kit 1 vendor --dry-run . && reported 'modified block kept' && ! reported private-edits &&
    kit 1 vendor . && [ "$before" = "$(checksum .)" ] && kit 1 vendor --remove . &&
    [ ! -e "$review" ] && [ ! -e docs/rules/code.md ] && grep -Fq private-edits AGENTS.md && cp ../saved AGENTS.md && kit 0 vendor --remove . &&
    printf 'private-tail\r\n' | cmp - AGENTS.md
}

old_manifest() {
  kit 0 vendor . && ! grep -q '^profile' "$manifest" && kit 0 vendor --check . &&
    kit 0 vendor --remove --profile base . && grep -Fxq 'vendor: no profiles recorded' "$log" &&
    { printf 'above\n' && cat AGENTS.md; } > ../expected && cp ../expected AGENTS.md &&
    kit 0 vendor . && cmp ../expected AGENTS.md && kit 0 vendor --check . &&
    kit 0 vendor --profile oss . && kit 0 vendor --profile library . &&
    [ -f "$open_source" ] && [ -f "$api" ] && kit 0 vendor --check .
}

remove_profile() {
  local before
  kit 0 vendor --profile library --profile oss . && before=$(checksum .) &&
    kit 1 vendor --remove --profile base . && reported base && [ "$before" = "$(checksum .)" ] &&
    printf changed >> "$checkout/profiles/oss/$open_source" &&
    printf 'new section\n' >> "$checkout/profiles/oss/AGENTS.section.md" &&
    kit 0 vendor --remove --profile library . && [ ! -e "$api" ] && ! grep -Fq "$api" AGENTS.md &&
    grep -Fq "$open_source" AGENTS.md && ! grep -Fq 'new section' AGENTS.md &&
    ! grep -Fq changed "$open_source" &&
    kit 0 vendor --remove --profile oss --profile base . && [ ! -e "$open_source" ] &&
    [ -f "$review" ] && [ -f "$second_review" ] && [ -f "$license" ] && ! grep -Fq "$project_start" AGENTS.md && kit 0 vendor --check .
}

dropped_profile() {
  local before advice='kit vendor --remove --profile library'
  printf 'tail\r\n' > AGENTS.md && kit 0 vendor --profile library --profile oss . &&
    mv "$checkout/profiles/library" ../retired && cp "$manifest" ../original &&
    before=$(checksum .) && kit 1 vendor . && reported "$advice" &&
    kit 1 vendor --check . && reported "$advice" && kit 2 vendor --remove --profile unknown . &&
    kit 2 vendor --remove --profile ../library . && kit 0 vendor --dry-run --remove --profile library . &&
    [ "$before" = "$(checksum .)" ] && cp AGENTS.md ../saved &&
    sed 's/^## Project rules/## edited/' ../saved > AGENTS.md && before=$(checksum .) &&
    kit 1 vendor --remove --profile library . && reported 'modified block kept' &&
    [ "$before" = "$(checksum .)" ] && cp ../saved AGENTS.md &&
    awk -F '\t' 'BEGIN {OFS=FS} $2=="profiles/library" {$3=1} {print}' ../original > "$manifest" &&
    before=$(checksum .) && kit 1 vendor --remove --profile library . &&
    reported 'cannot separate profile sections' && [ "$before" = "$(checksum .)" ] &&
    cp ../original "$manifest" && kit 0 vendor --profile library --remove . &&
    [ ! -e "$api" ] && ! grep -Fq "$api" AGENTS.md && grep -Fq "$open_source" AGENTS.md &&
    grep -Fxq $'tail\r' AGENTS.md && ! grep -Fq library "$manifest" && kit 0 vendor --check .
}

swapped_blocks() {
  local cycle rules_file
  touch CLAUDE.md && kit 0 vendor --profile base . || return 1
  {
    printf 'above\n' && sed -n '/project-rules:start/,/project-rules:end/p' AGENTS.md &&
      printf 'between\n' && sed -n '/engineering-kit:start/,/engineering-kit:end/p' AGENTS.md &&
      printf below
  } > ../swapped || return 1
  cp ../swapped AGENTS.md && cp ../swapped CLAUDE.md && kit 0 vendor --check . || return 1
  for ((cycle = 0; cycle < 10; cycle++)); do
    kit 0 vendor . && kit 0 vendor --profile library . && kit 0 vendor --check . &&
      kit 0 vendor --remove --profile library . && cmp ../swapped AGENTS.md &&
      cmp ../swapped CLAUDE.md || return 1
  done
  kit 0 vendor --check . && kit 0 vendor --remove . || return 1
  for rules_file in AGENTS.md CLAUDE.md; do
    printf 'above\nbetween\nbelow' | cmp - "$rules_file" || return 1
  done
}

missing_core() {
  local layout initial
  for layout in surrounded alone; do
    printf 'above\r\n' > AGENTS.md && cp AGENTS.md CLAUDE.md && kit 0 vendor --profile base . &&
      sed -n '/engineering-kit:start/,/engineering-kit:end/p' AGENTS.md > ../core &&
      sed -n '/project-rules:start/,/project-rules:end/p' AGENTS.md > ../project || return 1
    if [ "$layout" = surrounded ]; then
      printf 'above\r\nbelow' > ../user &&
        { printf 'above\r\n' && cat ../project && printf below; } > ../missing || return 1
    else
      : > ../user && cp ../project ../missing || return 1
    fi
    cp ../missing AGENTS.md && cp ../missing CLAUDE.md && initial=$(checksum .) &&
      kit 1 vendor --check . && [ "$initial" = "$(checksum .)" ] &&
      kit 1 vendor --remove --profile base . && [ "$initial" = "$(checksum .)" ] &&
      kit 0 vendor . && cat ../core ../missing > ../restored &&
      cmp ../restored AGENTS.md && cmp ../restored CLAUDE.md &&
      kit 0 vendor . && reported unchanged && kit 0 vendor --check . &&
      cp ../missing AGENTS.md && cp ../missing CLAUDE.md && kit 0 vendor --remove . &&
      cmp ../user AGENTS.md && cmp ../user CLAUDE.md && [ ! -e "$manifest" ] || return 1
  done
}

damaged_blocks() {
  local markers initial
  kit 0 vendor --profile base . || return 1
  for markers in "$project_start" "$project_start|$project_end|$project_start|$project_end" \
    "$start|$project_start|$project_end|$end" "$project_start|$start|$end|$project_end" \
    "$start|$project_start|$end|$project_end"; do
    printf '%s\n' "$markers" | tr '|' '\n' > AGENTS.md && initial=$(checksum .) &&
      kit 1 vendor . && reported 'damaged markers' && kit 1 vendor --check . && reported 'damaged markers' &&
      kit 1 vendor --remove --profile base . && reported 'damaged markers' &&
      kit 1 vendor --remove . && reported 'damaged markers' && [ "$initial" = "$(checksum .)" ] || return 1
  done
}

# Reads open_source and log, sets nothing.
old_profile_copy() {
  local foreign=.agents/.kit.ABCDEFGH
  kit 0 vendor --profile oss . && printf mine > "$foreign" &&
    touch -t 200001010000 "$open_source" "$foreign" &&
    kit 0 vendor --remove --profile oss . && [ ! -e "$open_source" ] &&
    [ "$(grep -F 'Cannot verify temporary file' "$log")" = "Cannot verify temporary file, leaving $PWD/$foreign" ] &&
    printf mine | cmp - "$foreign"
}

profile_check old_profile_copy 'only foreign old copies are reported during profile removal' quick
profile_check swapped_blocks 'swapped blocks preserve all user text through ten profile cycles'
profile_check missing_core 'missing core preserves project position on refresh and user text on removal'
profile_check damaged_blocks 'incomplete, duplicate, nested and overlapping markers prevent writes'
profile_check dropped_profile 'remove a recorded profile without its sources'
profile_check project_edits 'edited project block stays private and can be restored'
profile_check one_profile 'profile includes base in a path with spaces' quick
profile_check profile_order 'both ordered blocks in every selected file and partial removal'
profile_check nested_blocks 'nested rules refresh, preserve CRLF and keep root-relative links'
profile_check switch_rules_file 'both blocks follow the preferred rules file'
profile_check profile_usage 'profile list, usage and unsafe names or roots'
profile_check old_manifest 'old record accepts additive profiles'
profile_check remove_profile 'partial removal keeps unrelated files and protects base'
[ "$failures" = 0 ]
