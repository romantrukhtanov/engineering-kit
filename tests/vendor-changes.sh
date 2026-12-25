#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/vendor-common.bash" || exit 1

# Reads checkout, manifest, license and review, sets nothing.
caller_modes() {
  local path
  umask 027
  chmod 600 "$checkout/LICENSE" && chmod 755 "$checkout/skills/kit-review/SKILL.md" &&
    kit 0 vendor . || return 1
  for path in AGENTS.md "$manifest" "$license"; do
    [ "$(permission_bits "$path")" = '-rw-r-----' ] || return 1
  done
  for path in .agents .claude/skills "${review%/*}"; do
    [ "$(permission_bits "$path")" = 'drwxr-x---' ] || return 1
  done
  [ "$(permission_bits "$review")" = '-rwxr-x---' ] || return 1
  chmod 600 "$review" && printf updated >> "$checkout/skills/kit-review/SKILL.md" &&
    kit 0 vendor . && [ "$(permission_bits "$review")" = '-rw-------' ]
}

# Reads checkout, manifest and review, sets nothing.
retired_edit() {
  local path="${review%/*}/extras/note"
  mkdir "$checkout/skills/kit-review/extras" && printf original > "$checkout/skills/kit-review/extras/note" &&
    kit 0 vendor . && printf mine > "$path" && mv "$checkout/skills/kit-review" ../retired &&
    kit 1 vendor . && reported "$path" && printf mine | cmp - "$path" &&
    kit 1 vendor --check . && reported "$path" && grep -Fq "$path" "$manifest" &&
    grep -Fxq $'folder\t'"${path%/*}"$'\t-' "$manifest" &&
    grep -Fxq $'folder\t'"${review%/*}"$'\t-' "$manifest" &&
    rm "$path" && kit 0 vendor . && [ ! -e "${review%/*}" ] && kit 0 vendor --check .
}

# Reads checkout and manifest, sets nothing.
retired_rollback() {
  local before
  cat > ../fail.sh << 'SH' || return 1
mv() {
  case "${!#}" in
    */engineering-kit.tsv) return 1 ;;
  esac
  command mv "$@"
}
SH
  kit 0 vendor . && before=$(checksum .) && mv "$checkout/skills/kit-review" ../retired &&
    BASH_ENV="$PWD/../fail.sh" kit 1 vendor . && vendor_error "$manifest" rename &&
    [ "$(checksum .)" = "$before" ] && kit 0 vendor . && kit 0 vendor --check .
}

interrupted_update() {
  local signal_number
  local -a interrupt_launch kit_launch
  interrupt_command INT QUIT TERM HUP || return 0
  kit_launch=("${interrupt_launch[@]}")
  cat > ../interrupt.sh << 'SH' || return 1
# Reads signal_number, sets nothing.
mv() {
  command mv "$@" || return 1
  case "${!#}" in
    */AGENTS.md)
      kill -"$signal_number" "$$" || return 1
      # Simulate terminal delivery to the writer subshell as well.
      "$BASH" -c 'kill -"$signal_number" "$PPID"' ;;
  esac
}
SH
  for signal_number in 15 1 2 3; do
    BASH_ENV="$PWD/../interrupt.sh" signal_number="$signal_number" kit "$((128 + signal_number))" vendor . &&
      kit 0 vendor . && kit 0 vendor --check . && kit 0 vendor --remove . || return 1
  done
}

real_root() {
  local path
  git init -q ../other && mkdir ../other/sub && ln -s ../other/sub escape && ln -s .. alias || return 1
  for path in escape/.. alias/other "$PWD/." "$PWD/./" "$PWD/../repo"; do
    kit 1 vendor "$path" && reported 'real path of the repository root' &&
      [ ! -e ../other/AGENTS.md ] && [ ! -e AGENTS.md ] || return 1
  done
  kit 0 vendor "$PWD/"
}

# Reads manifest and start, sets nothing.
codex_override() {
  local override=AGENTS.override.md
  kit 0 vendor . && [ ! -e "$override" ] && : > "$override" && kit 0 vendor . &&
    [ ! -s "$override" ] && printf mine > "$override" && kit 1 vendor --check . &&
    reported "$override" && kit 0 vendor . && grep -Fxq "$start" "$override" &&
    grep -Fq $'block\tAGENTS.override.md\t' "$manifest" && kit 0 vendor --check . &&
    kit 0 vendor --remove . && printf mine | cmp - "$override"
}

# Reads log, sets nothing.
private_claude() {
  local notice='Claude Code will not read the rules in this repository until a CLAUDE.md exists'
  printf private > CLAUDE.local.md && kit 0 vendor . &&
    [ "$(grep -Fc "$notice" "$log")" = 1 ] && reported 'create a CLAUDE.md' && reported 'run kit vendor again' &&
    kit 0 vendor --check . && [ "$(grep -Fc "$notice" "$log")" = 1 ] &&
    printf private | cmp - CLAUDE.local.md && : > CLAUDE.md && kit 0 vendor . &&
    ! reported "$notice" && cmp AGENTS.md CLAUDE.md
}

# Reads checkout and review, sets nothing.
changed_type() {
  local source="$checkout/skills/kit-review/extra" path="${review%/*}/extra"
  printf old > "$source" && kit 0 vendor . && rm "$source" && mkdir "$source" &&
    printf child > "$source/note" && kit 1 vendor --check . &&
    printf mine > "$path" && kit 1 vendor . && printf mine | cmp - "$path" &&
    printf old > "$path" && kit 0 vendor . &&
    cmp "$source/note" "$path/note" && kit 0 vendor --check . &&
    mv "$source" ../old && printf new > "$source" && kit 1 vendor --check . &&
    printf mine > "$path/note" && kit 1 vendor . && printf mine | cmp - "$path/note" &&
    printf child > "$path/note" && kit 0 vendor . && cmp "$source" "$path" && kit 0 vendor --check .
}

trusted_root() {
  export GIT_TEST_ASSUME_DIFFERENT_OWNER=1 GIT_CONFIG_GLOBAL="$HOME/trust"
  git config --global safe.directory "$PWD" && git rev-parse --show-toplevel > /dev/null &&
    kit 0 vendor . && kit 0 vendor --check .
}

check caller_modes 'new files and folders honor caller umask'
check retired_edit 'retired edits keep all parent records until removed'
check retired_rollback 'failed manifest restores retired files and folders'
check interrupted_update 'signal after rules rename allows a clean retry'
check real_root 'reject linked ancestors and dot components'
check codex_override 'existing nonempty Codex override gets a managed block'
check private_claude 'private Claude rules get one notice and no edits'
check changed_type 'retire owned files and folders before type changes'
check trusted_root 'vendor respects global safe.directory'
[ "$failures" -eq 0 ]
