#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/profile-common.bash" || exit 1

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
