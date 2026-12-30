#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/profile-common.bash" || exit 1

has_preset_marker() {
  grep -Fxq $'presets\tprofiles#presets\t-' "$manifest"
}

existing_oxlint_config() {
  local filename before
  for filename in oxlint.config.mts oxlint.config.ts .oxlintrc.jsonc; do
    printf existing > "$filename" && before=$(checksum .) &&
      kit 0 vendor --dry-run --with-tooling --profile frontend . &&
      reported "$filename" && ! reported "would create $PWD/$config" &&
      [ "$before" = "$(checksum .)" ] &&
      kit 0 vendor --with-tooling --profile frontend . && reported "$filename" &&
      kit 0 vendor . && ! reported "$filename" && kit 0 vendor --check . && [ ! -e "$config" ] &&
      [ -f "$web_preset" ] && kit 0 vendor --remove . &&
      printf existing | cmp - "$filename" && rm "$filename" || return 1
  done
}

first_tooling_notice() {
  printf custom > "$config" &&
    kit 0 vendor --profile base . && ! reported "$config exists" &&
    kit 0 vendor --dry-run --with-tooling --profile base . && reported "$config exists and is yours: compare" &&
    kit 0 vendor --with-tooling --profile base . && has_preset_marker &&
    [ "$(grep -Fc "$config exists and is yours: compare" "$log")" = 1 ] &&
    kit 0 vendor --with-tooling --profile base . && has_preset_marker && ! reported "$config exists" &&
    kit 0 vendor . && ! reported "$config exists" && printf custom | cmp - "$config"
}

profile_check existing_oxlint_config "managed presets respect existing Oxlint configs" quick
profile_check first_tooling_notice "first opt-in compares the existing root config once" quick

project_owned_configs() {
  local before
  before=$(checksum .) &&
    kit 0 vendor --dry-run --profile frontend . && ! reported tooling/ && ! reported .oxlintrc.json &&
    [ "$before" = "$(checksum .)" ] &&
    kit 0 vendor --profile frontend . && [ -f "$architecture" ] && [ -f docs/rules/enforced.md ] &&
    [ ! -e tooling ] && [ ! -e "$config" ] &&
    kit 0 vendor --profile service . && kit 0 vendor . && kit 0 vendor --check . &&
    [ ! -e tooling ] && [ ! -e "$config" ] && ! grep -Fq tooling/ "$manifest"
}

workspace_configs() {
  local before
  mkdir -p apps/web/src packages/config tooling/oxlint &&
    printf project > "$base_preset" && printf local > apps/web/tsconfig.json &&
    printf custom > apps/web/src/eslint.config.mjs && printf shared > packages/config/prettier.config.mjs &&
    printf existing > oxlint.config.mts && before=$(checksum apps) &&
    kit 0 vendor --profile frontend --profile service . && kit 0 vendor --check . &&
    [ ! -e "$config" ] && [ ! -e "$web_preset" ] && kit 0 vendor --remove . &&
    [ "$before" = "$(checksum apps)" ] && printf project | cmp - "$base_preset" &&
    printf shared | cmp - packages/config/prettier.config.mjs && printf existing | cmp - oxlint.config.mts
}

managed_upgrade() {
  kit 2 vendor --with-tooling . && reported "vendor --with-tooling --profile" &&
    kit 2 vendor --with-tooling --remove --profile base . &&
    kit 0 vendor --profile base . && [ ! -e tooling ] &&
    kit 0 vendor --with-tooling --profile base . && has_preset_marker && [ -f "$config" ] &&
    kit 0 vendor --profile frontend . && has_preset_marker && [ -f "$web_preset" ] &&
    kit 0 vendor --remove --profile frontend . && has_preset_marker &&
    kit 0 vendor --check . && kit 0 vendor --remove . && [ ! -e tooling ] && [ -f "$config" ] &&
    kit 0 vendor --profile base . && ! has_preset_marker && [ ! -e tooling ]
}

legacy_presets() {
  kit 0 vendor --with-tooling --profile base . && has_preset_marker &&
    grep -v '^presets[[:space:]]' "$manifest" > ../legacy && mv ../legacy "$manifest" &&
    printf update >> "$checkout/profiles/base/$base_preset" &&
    kit 1 vendor --check . && reported "$base_preset: missing or stale" &&
    kit 0 vendor . && has_preset_marker && cmp "$checkout/profiles/base/$base_preset" "$base_preset" &&
    kit 0 vendor --check . && kit 0 vendor --remove . && [ ! -e tooling ]
}

profile_check legacy_presets "older manifests keep managed presets on refresh" quick
profile_check project_owned_configs "fresh profiles leave tooling to the project" quick
profile_check workspace_configs "workspace configs and foreign presets stay untouched" quick
profile_check managed_upgrade "opt-in persists across ordinary refreshes" quick

profile_presets() {
  local source="$checkout/profiles/base/$base_preset"
  mv "$checkout/profiles/base/tooling" ../presets && kit 0 vendor --with-tooling --profile base . && has_preset_marker &&
    ! grep -Fq tooling/ "$manifest" && mv ../presets "$checkout/profiles/base/tooling" &&
    kit 1 vendor --check . && reported "$base_preset: missing or stale" &&
    kit 0 vendor . && cmp "$source" "$base_preset" &&
    grep -Eq $'^rule:base\ttooling/oxlint/base[.]json\t[0-9a-f]{64}$' "$manifest" &&
    printf change >> "$source" && kit 1 vendor --check . && reported "$base_preset: missing or stale" &&
    kit 0 vendor . && cmp "$source" "$base_preset" &&
    kit 0 vendor --profile frontend . && cmp "$checkout/profiles/frontend/$web_preset" "$web_preset" &&
    kit 0 vendor --remove --profile frontend . && [ ! -e "$web_preset" ] && kit 0 vendor --check . &&
    printf mine > "$base_preset" && kit 1 vendor . && reported "$base_preset: modified copy" &&
    kit 1 vendor --remove . && reported "$base_preset: modified copy kept" && printf mine | cmp - "$base_preset" &&
    [ ! -e tooling/typescript ] && cp "$source" "$base_preset" && kit 0 vendor --remove . && [ ! -e tooling ]
}

preset_conflicts() {
  local before conflicting="$checkout/profiles/frontend/$base_preset"
  mkdir -p tooling/oxlint && printf mine > "$base_preset" && before=$(checksum .) &&
    kit 1 vendor --with-tooling --profile base . && reported "$base_preset: foreign" && [ "$before" = "$(checksum .)" ] &&
    mv tooling ../outside && ln -s ../outside tooling && before=$(checksum .) &&
    kit 1 vendor --with-tooling --profile base . && [ "$before" = "$(checksum .)" ] && printf mine | cmp - ../outside/oxlint/base.json && rm tooling &&
    printf conflict > "$conflicting" && before=$(checksum .) && kit 1 vendor --with-tooling --profile frontend . &&
    reported "$base_preset: conflicting profiles" && [ "$before" = "$(checksum .)" ]
}

starter_files() {
  local folder="$checkout/profiles/base" tree
  for tree in starter tooling; do
    mkdir -p "$folder/$tree/.cache" &&
      touch "$folder/$tree/.cache/note" "$folder/$tree/.DS_Store" "$folder/$tree/x~" \
        "$folder/$tree/n.swp" "$folder/$tree/x.tmp" || return 1
  done
  mkdir -p "$folder/starter/local/sub" && printf mine > "$folder/starter/local/sub/config.json" &&
    printf initial > "$folder/starter/owned.md" && mkdir owned.md && ln -s missing "$config" &&
    kit 0 vendor --with-tooling --profile base . && [ -d owned.md ] && [ -L "$config" ] && rm "$config" &&
    kit 0 vendor --check . && kit 0 vendor . && cmp "$folder/starter/$config" "$config" &&
    ! grep -Eq 'oxlintrc|architecture.md|local|owned' "$manifest" &&
    [ ! -e .cache ] && [ ! -e tooling/.cache ] && [ ! -e .DS_Store ] && [ ! -e tooling/.DS_Store ] &&
    [ ! -e x~ ] && [ ! -e tooling/x~ ] && [ ! -e n.swp ] && [ ! -e tooling/n.swp ] &&
    [ ! -e x.tmp ] && [ ! -e tooling/x.tmp ] && printf changed > "$config" &&
    printf changed > "$folder/starter/local/sub/config.json" && kit 0 vendor . && kit 0 vendor --check . &&
    kit 0 vendor --remove . && reported "vendor: leaving $config in place" &&
    reported 'vendor: leaving local/sub/config.json in place' && printf changed | cmp - "$config" &&
    printf mine | cmp - local/sub/config.json
}

specific_starter() {
  local before frontend="$checkout/profiles/frontend/starter/$config"
  before=$(checksum .) && kit 0 vendor --with-tooling --dry-run --profile frontend . &&
    reported "would create $PWD/$config" && [ "$before" = "$(checksum .)" ] &&
    kit 0 vendor --with-tooling --profile frontend . && cmp "$frontend" "$config" &&
    ! grep -Fq "$config" "$manifest" && kit 0 vendor --dry-run . && ! reported 'exists and is yours' &&
    kit 0 vendor . && ! reported 'exists and is yours' &&
    kit 0 vendor --remove --profile frontend . && [ ! -e "$web_preset" ] && cmp "$frontend" "$config" &&
    grep -Fxq "vendor: $config still references removed file $web_preset" "$log"
}

lint_starter() {
  kit 0 vendor --with-tooling "${selection[@]}" . &&
    printf '{\n  "extends": [%s]\n}\n' "$presets" | cmp - "$config" &&
    kit 0 vendor . && reported unchanged
}

check_lint_starter() {
  local presets=$1
  shift
  local selection=("$@")
  profile_check lint_starter "root lint for $*" quick
}

mixed_lint_config() {
  local warning='keep only the base preset at the root and move the service preset'
  kit 0 vendor --with-tooling --profile "$first_profile" . && cp "$config" ../original &&
    kit 0 vendor --profile "$second_profile" . && cmp ../original "$config" &&
    reported "$config exists and is yours: compare" || return 1
  if [ "$first_profile" = service ]; then
    reported "$config mentions tooling/oxlint/service.json" && reported "$warning"
  else
    ! reported "$warning"
  fi
}

added_telegram() {
  kit 0 vendor --with-tooling --profile service . &&
    printf '{"extends":["./tooling/oxlint/service.json"]}\n' > "$config" && cp "$config" ../original &&
    kit 0 vendor --profile telegram . && cmp ../original "$config" &&
    ! reported "$config exists and is yours" && ! reported "$config mentions tooling/oxlint/service.json"
}

check_mixed_lint() {
  local first_profile=$1 second_profile=$2
  profile_check mixed_lint_config "$1 then $2 reports the existing root and warns only for a service preset" quick
}

added_mixed_profiles() {
  local original="$checkout/profiles/service/starter/$config"
  cp "$original" "$config" && kit 0 vendor --with-tooling --profile library . && cmp "$original" "$config" &&
    kit 0 vendor --profile service --profile frontend . && cmp "$original" "$config" &&
    reported "$config exists and is yours: compare" && reported "$config mentions tooling/oxlint/service.json" &&
    kit 0 vendor --profile service --profile frontend . && cmp "$original" "$config" &&
    ! reported "$config exists and is yours" && ! reported "$config mentions"
}

added_frontend() {
  local original="$checkout/profiles/service/starter/$config"
  cp "$original" "$config" && kit 0 vendor --with-tooling --profile library --profile service . && cmp "$original" "$config" &&
    kit 0 vendor --profile frontend . && cmp "$original" "$config" &&
    reported "$config exists and is yours: compare" && reported "$config mentions tooling/oxlint/service.json"
}

matching_root_starter() {
  local original="$checkout/profiles/base/starter/$config"
  cp "$original" "$config" && kit 0 vendor --with-tooling --profile base . &&
    kit 0 vendor --profile service --profile frontend . && cmp "$original" "$config" &&
    ! reported "$config exists and is yours"
}

unchanged_root_starter() {
  printf mine > "$config" && kit 0 vendor --with-tooling --profile service --profile frontend . &&
    kit 0 vendor --profile oss . && ! reported "$config exists and is yours" &&
    kit 0 vendor --profile library . && ! reported "$config exists and is yours" && printf mine | cmp - "$config"
}

service_comment() {
  local preset=tooling/oxlint/service.json
  printf '// never extend %s\n{}\n' "$preset" > "$config" &&
    kit 0 vendor --with-tooling --profile service . && kit 0 vendor --profile frontend . &&
    reported "$config mentions $preset" && kit 0 vendor . && ! reported "$config mentions" &&
    kit 0 vendor --profile oss . && ! reported "$config mentions"
}

unreadable_config() {
  kit 0 vendor --with-tooling --profile service . && cp "$config" ../original && chmod 000 "$config" &&
    kit 0 vendor --profile frontend . && ! reported 'Permission denied' &&
    reported "$config exists and is yours: compare" && ! reported "$config mentions" &&
    chmod 600 "$config" && cmp ../original "$config"
}

remove_unreadable_config() {
  kit 0 vendor --with-tooling --profile service . && cp "$config" ../original && chmod 000 "$config" &&
    kit 0 vendor --remove --profile service . && ! reported 'grep:' && ! reported 'still references' &&
    reported "vendor: leaving $config in place" && [ ! -e tooling/oxlint/service.json ] &&
    [ ! -r "$config" ] && chmod 600 "$config" && cmp ../original "$config"
}

existing_lint_config() {
  printf '{ "extends": ["./custom.json"] }' > ../original && cp ../original "$config" &&
    kit 0 vendor --with-tooling --profile service . && cmp ../original "$config" &&
    kit 0 vendor --profile frontend . && cmp ../original "$config"
}

later_starter() {
  local before base="$checkout/profiles/base/starter/$config" notice kit_folder
  kit_folder=$(cd "$checkout" && pwd -P) || return 1
  notice="$config exists and is yours: compare it with the starter for the selected profiles at $kit_folder/profiles/frontend/starter/$config"
  before=$(checksum .) && kit 0 vendor --with-tooling --dry-run --profile library . &&
    reported "would create $PWD/$config" && [ "$before" = "$(checksum .)" ] &&
    kit 0 vendor --with-tooling --profile library . && cmp "$base" "$config" && before=$(checksum .) &&
    kit 0 vendor --dry-run --profile frontend . && [ "$(grep -Fxc "$notice" "$log")" = 1 ] &&
    [ "$before" = "$(checksum .)" ] && kit 0 vendor --profile frontend . &&
    [ "$(grep -Fxc "$notice" "$log")" = 1 ] && cmp "$base" "$config" && ! grep -Fq "$config" "$manifest" &&
    kit 0 vendor --profile frontend . && ! reported 'exists and is yours' &&
    kit 0 vendor --remove --profile frontend . && ! reported 'still references' &&
    printf '%s\n' "$api" >> "$config" && kit 0 vendor --remove --profile library . &&
    grep -Fxq "vendor: $config still references removed file $api" "$log"
}

shared_starter() {
  local before library="$checkout/profiles/library/starter"
  mkdir -p "$library" && cp "$checkout/profiles/base/starter/$config" "$library/" && before=$(checksum .) &&
    kit 1 vendor --with-tooling --dry-run --profile library --profile frontend . && reported "$config: conflicting profiles: frontend and library" &&
    kit 1 vendor --with-tooling --profile frontend --profile library . && reported "$config: conflicting profiles: frontend and library" &&
    [ "$before" = "$(checksum .)" ] && cp "$checkout/profiles/frontend/starter/$config" "$library/" &&
    kit 0 vendor --with-tooling --dry-run --profile library --profile frontend . && [ "$before" = "$(checksum .)" ] &&
    kit 0 vendor --with-tooling --profile library --profile frontend . && cmp "$library/$config" "$config"
}

starter_safety() {
  local before path folder="$checkout/profiles/base/starter" checksum_text
  mkdir -p "$folder/local" ../outside && touch "$folder/local/file.md" && ln -s ../outside local &&
    before=$(checksum .) && kit 1 vendor --profile base . && [ ! -e ../outside/file.md ] &&
    [ "$before" = "$(checksum .)" ] && rm local && before=$(checksum .) || return 1
  for path in .Git/config .agents/engineering-kit.tsv .agents/engineering-kit-LICENSE AGENTS.md tooling/.git/config; do
    { [[ "$path" != */* ]] || mkdir -p "$folder/${path%/*}"; } && touch "$folder/$path" &&
      kit 1 vendor --profile base . && reported 'reserved path' && [ "$before" = "$(checksum .)" ] &&
      rm -r "${folder:?}/${path%%/*}" || return 1
  done
  mkdir "$checkout/profiles/base/tooling/.git" &&
    kit 1 vendor --with-tooling --profile base . && reported 'reserved path' && [ "$before" = "$(checksum .)" ] &&
    rmdir "$checkout/profiles/base/tooling/.git" || return 1
  mkdir "$folder/tooling" && cp "$checkout/profiles/base/$base_preset" "$folder/tooling/private.json" &&
    kit 0 vendor --with-tooling --profile base . &&
    checksum_text=$(awk -F '\t' -v path="$base_preset" '$2==path {print $3}' "$manifest") &&
    [ -n "$checksum_text" ] && printf 'rule:base\ttooling/PRIVATE.json\t%s\n' "$checksum_text" >> "$manifest" &&
    before=$(checksum .) && kit 1 vendor --remove . && reported 'invalid manifest' && [ "$before" = "$(checksum .)" ]
}

preset_rollback() {
  local before
  cat > ../fail-tooling.sh << 'FAIL' || return 1
mv() {
  case "${!#}" in
    */tooling/typescript/base.json) return 1 ;;
  esac
  command mv "$@"
}
FAIL
  before=$(checksum .) && BASH_ENV="$PWD/../fail-tooling.sh" kit 1 vendor --with-tooling --profile base . &&
    reported tooling/typescript/base.json && [ "$before" = "$(checksum .)" ]
}

starter_page() {
  local folder="$checkout/profiles/base"
  if [ -f "$folder/$architecture" ]; then
    mkdir -p "$folder/starter/docs" && mv "$folder/$architecture" "$folder/starter/$architecture" || return 1
  fi
  kit 0 vendor --profile base . && cmp "$folder/starter/$architecture" "$architecture" && printf mine > "$architecture" &&
    kit 0 vendor --check . && kit 0 vendor . && ! reported 'exists and is yours' && printf mine | cmp - "$architecture" &&
    kit 0 vendor --remove . && reported "$architecture" && printf mine | cmp - "$architecture" &&
    [ ! -e "$manifest" ] && [ ! -e AGENTS.md ] && [ ! -e docs/rules ] &&
    kit 0 vendor --profile base . && printf mine | cmp - "$architecture" &&
    rm "$architecture" && kit 0 vendor --check . && mkdir "$architecture" &&
    kit 0 vendor . && [ -d "$architecture" ] && rmdir "$architecture" &&
    printf mine > ../target && ln -s "$PWD/../target" "$architecture" && kit 0 vendor . &&
    [ -L "$architecture" ] && printf mine | cmp - ../target
}

telegram_notice='vendor: the telegram profile builds on service: add --profile service'

telegram_alone() {
  kit 0 vendor --dry-run --profile telegram . && reported "$telegram_notice" && [ ! -e "$manifest" ] &&
    kit 0 vendor --profile telegram . && [ "$(grep -Fxc "$telegram_notice" "$log")" = 1 ] &&
    [ -f docs/rules/telegram.md ] && [ ! -e builds-on ] && ! grep -Fq builds-on "$manifest" &&
    kit 0 vendor --check . && ! reported "$telegram_notice" &&
    kit 0 vendor . && reported "$telegram_notice" &&
    kit 0 vendor --profile service . && ! reported "$telegram_notice"
}

telegram_later() {
  kit 0 vendor --profile base . && ! reported "$telegram_notice" &&
    kit 0 vendor --profile telegram . && reported "$telegram_notice" &&
    kit 0 vendor --remove --profile telegram . && ! reported "$telegram_notice"
}

telegram_with_service() {
  kit 0 vendor --profile service --profile telegram . && ! reported "$telegram_notice" &&
    kit 0 vendor --remove --dry-run --profile service . && reported "$telegram_notice" &&
    kit 0 vendor --remove --profile service . && reported "$telegram_notice" &&
    kit 0 vendor --check . && ! reported "$telegram_notice"
}

telegram_before_service() {
  kit 0 vendor --profile telegram --profile service . && ! reported "$telegram_notice"
}

telegram_after_service() {
  kit 0 vendor --profile service . &&
    kit 0 vendor --profile telegram . && ! reported "$telegram_notice"
}

profile_check telegram_alone "telegram alone suggests service except during checks" quick
profile_check telegram_later "adding telegram later suggests service until removal" quick
profile_check telegram_with_service "removing service leaves telegram and suggests service" quick
profile_check telegram_before_service "service selected after telegram needs no notice" quick
profile_check telegram_after_service "recorded service needs no notice when adding telegram" quick
profile_check profile_presets "presets migrate, refresh and survive edits" quick
profile_check preset_conflicts "foreign, linked and conflicting presets stop all writes" quick
profile_check starter_files "starter dot files belong to the project and junk stays out" quick
profile_check specific_starter "frontend supplies its own starter" quick
base_lint='"./tooling/oxlint/base.json"'
service_lint="$base_lint, "'"./tooling/oxlint/service.json"'
check_lint_starter "$service_lint" --profile service
check_lint_starter "$service_lint" --profile service --profile oss
check_lint_starter "$base_lint" --profile service --profile frontend
check_lint_starter "$base_lint" --profile service --profile library
check_lint_starter "$base_lint" --profile telegram
check_lint_starter "$service_lint" --profile service --profile telegram
check_lint_starter "$service_lint" --profile telegram --profile service
check_lint_starter "$service_lint" --profile service --profile telegram --profile oss
check_lint_starter "$service_lint" --profile oss --profile telegram --profile service
for part in frontend library; do
  check_lint_starter "$base_lint" --profile service --profile telegram --profile "$part"
  check_lint_starter "$base_lint" --profile "$part" --profile telegram --profile service
done
profile_check added_telegram "adding telegram preserves a custom service root without notices" quick
check_lint_starter "$base_lint, "'"./tooling/oxlint/frontend.json"' --profile frontend --profile library
check_mixed_lint service frontend
check_mixed_lint frontend service
profile_check added_mixed_profiles "adding service and frontend together reports the existing root once" quick
profile_check added_frontend "adding frontend to library and service reports the existing root" quick
profile_check matching_root_starter "a matching mixed root starter needs no notice" quick
profile_check unchanged_root_starter "extra profiles keep the mixed root starter" quick
profile_check service_comment "a service preset in a comment is mentioned once" quick
profile_check unreadable_config "unreadable root config produces no grep error" quick
profile_check remove_unreadable_config "removing service leaves an unreadable root config alone" quick
profile_check existing_lint_config "existing root lint config stays byte-identical" quick
profile_check later_starter "adding frontend preserves the library starter and reports its replacement once" quick
profile_check shared_starter "only identical non-base starters can share a path" quick
profile_check starter_safety "starter parents, reserved names and manifest aliases" quick
profile_check preset_rollback "a failed preset write rolls back starters and rules" quick
profile_check starter_page 'architecture belongs to the project'
[ "$failures" = 0 ]
