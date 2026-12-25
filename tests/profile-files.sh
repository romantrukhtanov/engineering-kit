#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/profile-common.bash" || exit 1

profile_allowlist() {
  local folder="$checkout/profiles/base" path
  local junk=(.npmrc .pnpmfile.cjs .env .envrc .mcp.json .gitignore .gitmodules docs/CLAUDE.md
    ._.oxlintrc.json x.swo x.orig x.bak sub/.oxlintrc.json tmp.swp/a.json .cache/note.md)
  if [ "$indexed" = yes ]; then
    git clone -q --no-checkout --no-hardlinks "$root" ../snapshot && mv ../snapshot/.git "$checkout/" &&
      touch "$folder/starter/staged.md" && git -C "$checkout" add -f profiles skills || return 1
  fi
  for path in "${junk[@]}"; do
    { [[ "$path" != */* ]] || mkdir -p "$folder/starter/${path%/*}"; } || return 1
  done
  for path in "${junk[@]}"; do
    printf '*\n' > "$folder/starter/$path" || return 1
  done
  touch "$folder/tooling/evil.sh" "$folder/$base_preset.orig" "$folder/docs/script.json" || return 1
  if [ "$indexed" = yes ]; then
    touch "$folder/docs/draft.md" "$folder/tooling/new.json" "$folder/starter/ignored.json" || return 1
  fi
  kit 0 vendor --with-tooling --profile base . && cmp "$config" "$folder/starter/$config" || return 1
  for path in "${junk[@]}" tooling/evil.sh "$base_preset.orig" docs/script.json docs/draft.md tooling/new.json ignored.json; do
    [ ! -e "$path" ] || return 1
  done
  if [ "$indexed" = yes ]; then
    [ -f staged.md ] && git -C "$checkout" add -f profiles/base/tooling/evil.sh &&
      kit 1 vendor . && reported profiles/base/tooling/evil.sh || return 1
  fi
}

unrelated_starter() {
  local starter="$checkout/profiles/frontend/starter"
  ln -s missing "$starter/.#oxlintrc.json" && ln -s missing "$starter/broken.md" &&
    kit 0 vendor . && kit 0 vendor --check . && kit 0 vendor --remove . &&
    kit 0 vendor --profile base . && kit 0 vendor --check . && kit 0 vendor --remove . &&
    kit 1 vendor --profile frontend . && rm "$starter/broken.md" &&
    kit 0 vendor --profile frontend . && kit 0 vendor --check . && kit 0 vendor --remove .
}

starter_transition() {
  local folder="$checkout/profiles/base" page=docs/rules/bootstrap.md mode
  for mode in refresh remove; do
    kit 0 vendor --profile base . && grep -Fq "$page" "$manifest" &&
      mkdir -p "$folder/starter/docs/rules" && mv "$folder/$page" "$folder/starter/$page" || return 1
    if [ "$mode" = refresh ]; then
      printf mine > "$page" || return 1
    fi
    cp "$page" ../expected && cp "$manifest" ../original &&
      kit 0 vendor --check . && reported "$page is now yours" && cmp "$manifest" ../original || return 1
    if [ "$mode" = refresh ]; then
      kit 0 vendor . && reported "$page is now yours" && ! grep -Fq "$page" "$manifest" &&
        kit 0 vendor --check . && kit 0 vendor --remove . || return 1
    else
      kit 0 vendor --remove . && reported "$page is now yours" || return 1
    fi
    cmp "$page" ../expected && rm "$page" && mv "$folder/starter/$page" "$folder/$page" || return 1
  done
}

profile_source_noise() {
  local library_docs="$checkout/profiles/library/docs"
  cp -R "$checkout/profiles/library" "$checkout/profiles/.hidden" &&
    mkdir -p "$library_docs/.cache/.empty" "$library_docs/rules/.empty" "$library_docs/empty" "$library_docs/old~" &&
    touch "$library_docs/.DS_Store" "$library_docs/rules/draft~" "$library_docs/.cache/note" "$library_docs/old~/note" &&
    kit 0 profiles && ! reported .hidden &&
    kit 0 vendor --dry-run --profile library . && ! grep -E '/(\.cache|\.empty|empty|old~|\.DS_Store|draft~)' "$log" &&
    kit 0 vendor --profile library . && [ -f "$api" ] &&
    [ ! -e docs/.cache ] && [ ! -e docs/rules/.empty ] && [ ! -e docs/empty ] &&
    [ ! -e docs/.DS_Store ] && [ ! -e docs/rules/draft~ ] && [ ! -e docs/old~ ] &&
    ! grep -E '/(\.cache|\.empty|empty|old~|\.DS_Store|draft~)' "$manifest" &&
    kit 0 vendor --check . && kit 0 vendor --remove --profile library . && kit 0 vendor --check .
}

protected_paths() {
  local path checksum_text before
  kit 0 vendor --profile base . && cp "$manifest" ../original &&
    cp docs/rules/code.md "$architecture" &&
    checksum_text=$(awk -F '\t' '$2=="docs/rules/code.md" {print $3}' "$manifest") &&
    [ -n "$checksum_text" ] || return 1
  for path in docs/../../escape profiles/INVALID other.md#project docs/Architecture.md docs/.GiT/config tooling/.GiT/config tooling/../escape tooling//file tooling/./file .agents/Engineering-kit.tsv .agents/engineering-kit-license; do
    cp ../original "$manifest" || return 1
    case "$path" in
      profiles/*) printf 'profile\t%s\t1\n' "$path" ;;
      *#project) printf 'project\t%s\t%s\n' "$path" "$checksum_text" ;;
      docs/* | tooling/*) printf 'rule:base\t%s\t%s\n' "$path" "$checksum_text" ;;
      *) printf 'file\t%s\t%s\n' "$path" "$checksum_text" ;;
    esac >> "$manifest" || return 1
    before=$(checksum .) && kit 1 vendor --remove . && reported 'invalid manifest' &&
      [ "$before" = "$(checksum .)" ] || return 1
  done
  cp ../original "$manifest" && mv "$(architecture_source)" ../starter &&
    mv ../starter "$checkout/profiles/base/docs/Architecture.md" && before=$(checksum .) &&
    kit 1 vendor . && reported 'reserved path' && [ "$before" = "$(checksum .)" ]
}

profile_conflict() {
  local name before
  for name in alpha beta; do
    mkdir -p "$checkout/profiles/$name/docs/rules" &&
      printf '%s\n' "$name" > "$checkout/profiles/$name/AGENTS.section.md" &&
      printf '%s\n' "$name" > "$checkout/profiles/$name/docs/rules/shared.md" || return 1
  done
  before=$(checksum .) && kit 1 vendor --profile alpha --profile beta . &&
    reported alpha && reported beta && reported docs/rules/shared.md && [ "$before" = "$(checksum .)" ] &&
    printf 'alpha\n' > "$checkout/profiles/beta/docs/rules/shared.md" &&
    printf first > "$checkout/profiles/beta/docs/rules/first.md" &&
    kit 0 vendor --profile alpha --profile beta . && kit 0 vendor --remove --profile alpha . &&
    printf 'alpha\n' | cmp - docs/rules/shared.md && kit 0 vendor --check .
}

foreign_profile() {
  local before
  mkdir -p docs/rules && printf mine > "$api" && before=$(checksum .) &&
    kit 1 vendor --profile library . && reported "$api" && [ "$before" = "$(checksum .)" ] &&
    rm "$api" && ln -s missing "$api" && before=$(checksum .) &&
    kit 1 vendor --profile library . && reported "$api: foreign" && [ "$before" = "$(checksum .)" ] &&
    mv docs ../outside && ln -s ../outside docs && before=$(checksum .) &&
    kit 1 vendor --profile base . && [ "$before" = "$(checksum .)" ] && [ ! -e "../outside/$architecture" ]
}

edited_profile() {
  local source="$checkout/profiles/oss/$open_source" before
  kit 0 vendor --profile oss . && printf mine > "$open_source" && kit 1 vendor . &&
    reported "$open_source" && kit 1 vendor --remove . && reported "$open_source" &&
    printf mine | cmp - "$open_source" && grep -Fq "$open_source" "$manifest" &&
    rm "$open_source" && kit 0 vendor --remove . && [ ! -e "$manifest" ] &&
    kit 0 vendor --profile oss . && printf mine > "$open_source" && before=$(checksum .) &&
    mv "$source" ../page && mkdir -p "$source/nested" && mv ../page "$source/nested/new.md" &&
    kit 1 vendor . && printf 'vendor: %s: modified copy kept, save your edits and restore or delete the file\n' "$open_source" | cmp - "$log" &&
    [ "$before" = "$(checksum .)" ]
}

profile_refresh() {
  : > CLAUDE.md && printf override > AGENTS.override.md && kit 0 vendor --profile oss . &&
    printf change >> "$checkout/profiles/oss/$open_source" &&
    printf 'new section\n' >> "$checkout/profiles/oss/AGENTS.section.md" &&
    kit 1 vendor --check . && reported "$open_source" && reported 'AGENTS.md: missing or stale' &&
    reported 'CLAUDE.md: missing or stale' && reported 'AGENTS.override.md: missing or stale' &&
    kit 0 vendor . && grep -Fxq 'new section' AGENTS.md && cmp "$checkout/profiles/oss/$open_source" "$open_source" &&
    grep -Fxq 'new section' CLAUDE.md && grep -Fxq 'new section' AGENTS.override.md &&
    rm "$open_source" && kit 1 vendor --check . && reported "$open_source" && [ ! -e "$open_source" ]
}

indexed=no
profile_check profile_allowlist 'archive profiles install only permitted names' quick
indexed=yes
profile_check profile_allowlist 'git profiles install only tracked permitted names' quick
profile_check unrelated_starter 'unused profiles and junk links do not block vendor' quick
profile_check starter_transition 'a former rule becomes project-owned without losing edits' quick
profile_check protected_paths 'reject mixed-case aliases of protected paths'
profile_check profile_source_noise 'profiles ignore hidden entries, backups and empty folders' quick
profile_check profile_conflict 'conflicting and identical shared files'
profile_check foreign_profile 'foreign file and linked parent stop all writes'
profile_check edited_profile 'edited rules survive refresh and removal'
profile_check profile_refresh 'plain refresh, stale and missing profile files'
[ "$failures" = 0 ]
