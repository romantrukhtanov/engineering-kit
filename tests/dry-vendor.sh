#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/dry-common.bash" || exit 1

# Reads repository and sandbox.
dry_vendor() {
  local skill="$repository/.agents/skills/kit-review/SKILL.md" extra="$clone/skills/kit-review/extra"
  printf old > "$extra" && git -C "$clone" add skills || return 1
  compare_run 0 vendor --remove "$repository" && compare_run 0 vendor "$repository" &&
    grep -q '^@@ ' "$sandbox/preview" && compare_run 0 vendor "$repository" &&
    rm "$extra" && mkdir "$extra" && printf nested > "$extra/note" &&
    git -C "$clone" add -A skills && compare_run 0 vendor "$repository" &&
    mv "$extra" "$sandbox/old" && printf new > "$extra" &&
    git -C "$clone" add -A skills && compare_run 0 vendor "$repository" &&
    rm "$skill" && compare_run 0 vendor "$repository" && rm "$skill" && compare_run 0 vendor --remove "$repository" &&
    kit 0 vendor "$repository" && compare_run 0 vendor --remove "$repository" &&
    kit 0 vendor "$repository" && printf mine >> "$skill" && compare_run 1 vendor "$repository" &&
    compare_run 1 vendor --remove "$repository" && rm "$skill" && compare_run 0 vendor --remove "$repository"
}

private_preview() {
  local config="$XDG_CONFIG_HOME/opencode/opencode.json" command_name
  printf '{"apiKey":"synthetic-private","instructions":["private-path"]}\n' > "$config" &&
    printf 'adjacent-private\n' > "$CODEX_HOME/AGENTS.md" &&
    printf 'adjacent-private\n' > "$repository/AGENTS.md" || return 1
  for command_name in install uninstall update uninstall vendor vendor; do
    case "$command_name" in
      vendor)
        set -- "$repository"
        if [ -e "$repository/.agents" ]; then
          set -- --remove "$repository"
        fi
        ;;
      *) set -- --target opencode ;;
    esac
    kit 0 "$command_name" --dry-run "$@" && ! grep -Eq 'synthetic-private|adjacent-private|private-path' "$log" || return 1
    if [ "$command_name" != vendor ] && type -P jq > /dev/null; then
      if [ "$command_name" = uninstall ]; then
        reported "- instructions: $clone/rules/core.md" || return 1
      else
        reported "+ instructions: $clone/rules/core.md" || return 1
      fi
    fi
    kit 0 "$command_name" "$@" && ! grep -Eq 'synthetic-private|adjacent-private|private-path' "$log" || return 1
  done
  kit 0 install --dry-run --target codex && ! reported adjacent-private &&
    kit 0 install --target codex && ! reported adjacent-private &&
    kit 0 uninstall --dry-run && ! reported adjacent-private && kit 0 uninstall && ! reported adjacent-private
}

check private_preview 'preview and apply keep user content private'
check dry_vendor 'dry-run vendor and removal match all repository changes and kept edits'

# Keep just one skill for the copy and migration checks.
skill_fixture() {
  mv "$clone/skills" "$HOME/originals" && mkdir "$clone/skills" &&
    mv "$HOME/originals/kit-review" "$clone/skills/" &&
    mkdir "$source/assets" && printf 'binary\0asset' > "$source/assets/icon.bin" &&
    git -C "$clone" add -A skills
}

skill_noise() {
  local source="$clone/skills/kit-review" path folder before after
  local installed="$HOME/.gemini/config/skills/kit-review"
  local adapter=hosts/paseo/kit-host-paseo
  local snapshot="$XDG_STATE_HOME/engineering-kit/backups/antigravity$installed/installed"
  local junk=(.DS_Store .cache/note file~ x.orig x.bak x.swp x.swo x.tmp sub.tmp/note
    assets/.private assets/old~/note $'tab\tname' $'line\nname')
  skill_fixture || return 1
  if [ "$1" = archive ]; then
    mv "$clone/.git" "$HOME/index" || return 1
  else
    printf 'ignored.bin\n' >> "$clone/.git/info/exclude" || return 1
    junk+=(ignored.bin assets/untracked.js)
  fi
  for path in "${junk[@]}"; do
    if [[ "$path" = */* ]]; then
      mkdir -p "$source/${path%/*}" || return 1
    fi
    printf 'noise' > "$source/$path" || return 1
  done
  touch "$clone/$adapter/.DS_Store" && kit 0 vendor "$repository" && kit 0 install --target antigravity &&
    kit 0 install --target codex && kit 0 doctor --target codex && kit 0 install --target paseo &&
    [ -f "$HOME/.agents/skills/kit-host-paseo/.DS_Store" ] &&
    [ ! -e "${installed%/*}/kit-host-paseo/.DS_Store" ] && kit 0 doctor --target paseo || return 1
  for folder in "$repository"/.{agents,claude}/skills/kit-review "$installed" "$snapshot"; do
    cmp "$source/assets/icon.bin" "$folder/assets/icon.bin" || return 1
    for path in "${junk[@]}"; do
      [ ! -e "$folder/$path" ] || return 1
    done
    [ ! -e "$folder/.cache" ] && [ ! -e "$folder/sub.tmp" ] || return 1
  done
  before=$(checksum "$repository" && checksum "$snapshot") || return 1
  for path in "${junk[@]}"; do
    rm "$source/$path" || return 1
  done
  touch "$source/new.bak" && kit 0 vendor --check "$repository" &&
    kit 0 doctor --target antigravity && kit 0 vendor "$repository" && reported unchanged &&
    kit 0 install --target antigravity && reported "unchanged $installed" &&
    after=$(checksum "$repository" && checksum "$snapshot") && [ "$before" = "$after" ] || return 1
  printf mine > "$installed/new.bak" && printf mine > "$repository/.agents/skills/kit-review/new.bak" &&
    kit 1 install --target antigravity && reported 'modified Antigravity copy' &&
    kit 1 vendor "$repository" && reported 'new.bak: foreign' &&
    printf mine | cmp - "$installed/new.bak" && printf mine | cmp - "$repository/.agents/skills/kit-review/new.bak"
}

indexed_skills() {
  skill_noise index
}

archive_skills() {
  skill_noise archive
}

linked_skill_folder() {
  local source="$clone/skills/kit-review" initial
  local advice='skills/kit-review/assets: restore the skill and remove links or special files'
  skill_fixture && mv "$source/assets" "$HOME/assets" && ln -s "$HOME/assets" "$source/assets" &&
    initial=$(checksum && checksum "$repository") &&
    kit 1 vendor "$repository" && reported "$advice" &&
    kit 1 vendor --check "$repository" && reported "$advice" &&
    kit 1 install --target antigravity && reported "$advice" &&
    [ "$initial" = "$(checksum && checksum "$repository")" ]
}

unmerged_skill() {
  local path=skills/kit-review/SKILL.md blob
  blob=$(git -C "$clone" rev-parse "HEAD:$path") &&
    printf '0 %s\t%s\n100644 %s 1\t%s\n100644 %s 2\t%s\n100644 %s 3\t%s\n' \
      "$blob" "$path" "$blob" "$path" "$blob" "$path" "$blob" "$path" |
    git -C "$clone" update-index --index-info &&
    [ "$(git -C "$clone" ls-files -- "$path" | grep -Fxc "$path")" = 3 ] &&
    kit 0 vendor "$repository" && kit 0 vendor --check "$repository"
}

tracked_skill_noise() {
  local source="$clone/skills/kit-review" bad=skills/kit-review/assets/old.bak
  skill_fixture && touch "$clone/$bad" && git -C "$clone" add -f "$bad" &&
    kit 1 vendor "$repository" && reported "$bad" && kit 1 install --target antigravity &&
    reported "$bad" && (cd "$clone" && copy_checker) || return 1
  "$BASH" "$clone/scripts/check.sh" > "$log" 2>&1
  [ "$?" = 1 ] && reported "$bad"
}

legacy_skills() {
  local source="$clone/skills/kit-review" destination
  local installed="$HOME/.gemini/config/skills/kit-review"
  local snapshot="$XDG_STATE_HOME/engineering-kit/backups/antigravity$installed/installed"
  local manifest="$repository/.agents/engineering-kit.tsv"
  skill_fixture && touch "$source/.DS_Store" && kit 0 vendor "$repository" &&
    kit 0 install --target antigravity || return 1
  for destination in .{agents,claude}/skills/kit-review/.DS_Store; do
    touch "$repository/$destination" &&
      printf 'file\t%s\t%s\n' "$destination" e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855 >> "$manifest" || return 1
  done
  touch "$snapshot/.DS_Store" && printf mine > "$installed/.DS_Store" &&
    kit 1 install --target antigravity && reported 'modified Antigravity copy' &&
    printf mine | cmp - "$installed/.DS_Store" && : > "$installed/.DS_Store" &&
    printf mine > "$repository/$destination" && kit 1 vendor "$repository" &&
    reported "$destination: modified copy kept" && printf mine | cmp - "$repository/$destination" &&
    : > "$repository/$destination" &&
    compare_run 0 vendor "$repository" && ! grep -Fq .DS_Store "$manifest" &&
    [ ! -e "$repository/.agents/skills/kit-review/.DS_Store" ] &&
    [ ! -e "$repository/.claude/skills/kit-review/.DS_Store" ] &&
    compare_run 0 install --target antigravity && [ ! -e "$snapshot/.DS_Store" ] &&
    [ ! -e "$installed/.DS_Store" ] && kit 0 vendor --check "$repository" && kit 0 doctor --target antigravity
}

missing_skill_index() {
  local snapshot="$sandbox/installed"
  kit 0 vendor "$repository" && cp -R "$repository" "$snapshot" &&
    git -C "$clone" rm -q --cached -r skills &&
    kit 1 vendor "$repository" && reported "$clone" && reported 'not tracked by git' &&
    diff -r "$snapshot" "$repository" && kit 1 vendor --check "$repository" &&
    reported 'not tracked by git' && diff -r "$snapshot" "$repository" &&
    git -C "$clone" add skills/kit-review && kit 1 vendor "$repository" &&
    reported 'not tracked by git' && reported 'git add' && reported 'or remove' && ! reported kit-review && diff -r "$snapshot" "$repository"
}

empty_clone_index() {
  local initial
  git -C "$clone" rm -q --cached -r . && initial=$(checksum "$repository") &&
    kit 1 vendor "$repository" && reported "$clone" && reported 'not tracked by git' &&
    [ "$initial" = "$(checksum "$repository")" ]
}

missing_copy_sources() {
  local initial
  git -C "$clone" rm -q --cached -r skills hosts &&
    kit 1 install --target antigravity && reported 'not tracked by git' &&
    [ -z "$(ls -A "$HOME/.gemini")" ] && git -C "$clone" add skills &&
    kit 0 install --target codex && kit 0 install --target antigravity &&
    initial=$(checksum) && kit 1 install --target paseo && reported 'not tracked by git' &&
    [ "$initial" = "$(checksum)" ]
}

skill_case() {
  local folder="$clone/skills/kit-review" initial
  mkdir "$clone/skills/kit-empty" && kit 0 vendor "$repository" && ! reported kit-empty &&
    initial=$(checksum "$repository") && mv "$folder/SKILL.md" "$folder/skill.md" &&
    kit 1 vendor --check "$repository" && reported skills &&
    kit 1 vendor "$repository" && reported skills && [ "$initial" = "$(checksum "$repository")" ]
}

empty_skill_folders() {
  local initial
  kit 0 vendor "$repository" && initial=$(checksum "$repository") &&
    git -C "$clone" rm -q --cached -r skills && rm "$clone"/skills/kit-*/SKILL.md &&
    kit 1 vendor "$repository" && reported 'not tracked by git' &&
    [ "$initial" = "$(checksum "$repository")" ]
}

check empty_skill_folders 'empty skill index without descriptors preserves installed copies'
check skill_case 'skill filename case must match the index'
check missing_skill_index 'empty or incomplete skill index preserves installed files and manifest'
check empty_clone_index 'empty clone index stops first vendor before writes'
missing_git() {
  local initial
  cat > "$sandbox/no-git" << 'SH' || return 1
type() {
  [[ ${!#} != git ]] && builtin type "$@"
}
SH
  touch "$clone/skills/kit-review/private" && initial=$(checksum) &&
    BASH_ENV="$sandbox/no-git" kit 1 install --target antigravity && reported 'git is required' &&
    [ "$initial" = "$(checksum)" ]
}

check missing_git 'checkout without git refuses copies before writes'
check missing_copy_sources 'missing indexed skills stop tool and adapter installs before writes'
check indexed_skills 'skill copies follow the index and keep user extras'
check archive_skills 'skill copies filter archive noise and keep user extras'
check linked_skill_folder 'linked skill subfolder stops copies with a path and remedy'
check unmerged_skill 'merge stages count as one tracked skill path'
check tracked_skill_noise 'tracked skill noise fails vendor, install and checks by name'
check legacy_skills 'dry-run and refresh retire only recorded skill noise'
[ "$failures" = 0 ]
