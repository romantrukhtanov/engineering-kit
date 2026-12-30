#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/profile-common.bash" || exit 1

# Send the signal from the active child, including the interval before rm unlinks.
signal_operation() {
  local operation=$1 total position signal_number destination vendor_pid status round
  local original="$PWD/../$operation-original" trial="$sandbox/trial"
  shift
  cp -Rp . "$original" && printf '0\n' > "$counter" &&
    BASH_ENV="$PWD/../signals.sh" kit 0 vendor "$@" . && read -r total < "$counter" || return 1
  for ((round = 0; round < rounds; round++)); do
    for destination in process group; do
      for signal_number in 15 2; do
        position=$((1 + round * (total - 1) / 14))
        if [ "$rounds" = 1 ]; then
          position=$((total / 3))
          if [ "$destination" = group ]; then
            position=$((total - 1))
          fi
        fi
        cp -Rp "$original" "$trial" && printf '0\n' > "$counter" || return 1
        set -m || return 1
        BASH_ENV="$PWD/../signals.sh" inject_at=$position recipient=$destination signum=$signal_number \
          "${interrupt_launch[@]}" vendor "$@" "$trial" > "$log" 2>&1 &
        vendor_pid=$!
        set +m
        status=0
        wait "$vendor_pid" 2> /dev/null || status=$?
        attempts=$((attempts + 1))
        if [ "$status" != "$((128 + signal_number))" ] ||
          { ! diff -r "$original" "$trial" > /dev/null && ! diff -r . "$trial" > /dev/null; }; then
          printf '%s %s %s step %s/%s exit %s\n' "$operation" "$destination" "$signal_number" "$position" "$total" "$status" >&2
          cat "$log" >&2 || return 1
          broken=$((broken + 1))
        fi
        rm -rf "$trial" || return 1
      done
    done
  done
}

profile_signals() {
  local rounds=1 attempts=0 broken=0
  local -a interrupt_launch
  interrupt_command INT TERM || return 0
  if [ "${KIT_PROFILE_STRESS:-}" = 1 ]; then
    rounds=15
  fi
  export counter="$PWD/../counter"
  cat > ../signals.sh << 'SIGNALS' || return 1
file_step() {
  local step recipient_pid=$$
  read -r step < "$counter" || return 1
  step=$((step + 1))
  printf '%s\n' "$step" > "$counter" || return 1
  if [ "$step" != "${inject_at:-0}" ]; then
    command "$@"
    return $?
  fi
  if [ "$recipient" = group ]; then
    recipient_pid=-$$
  fi
  BASH_ENV='' "$BASH" -c '
    if [ "$1" = rm ]; then
      kill -"$signum" -- "$0" && exec "$@"
    else
      "$@" && kill -"$signum" -- "$0"
    fi
  ' "$recipient_pid" "$@"
}
mkdir() { file_step mkdir "$@"; }
rmdir() { file_step rmdir "$@"; }
mktemp() { file_step mktemp "$@"; }
mv() { file_step mv "$@"; }
rm() { file_step rm "$@"; }
SIGNALS
  printf tail > AGENTS.md && signal_operation install --with-tooling --profile library &&
    printf change >> "$checkout/profiles/library/$api" &&
    printf change >> "$checkout/profiles/base/$base_preset" &&
    printf 'extra\n' >> "$checkout/profiles/library/AGENTS.section.md" &&
    signal_operation refresh && signal_operation add --profile oss &&
    signal_operation partial --remove --profile oss && signal_operation full --remove || return 1
  printf 'Bash %s profile signals: %s failures in %s runs\n' "$BASH_VERSION" "$broken" "$attempts"
  [ "$broken" = 0 ]
}

cleanup_retry() {
  cat > ../fail-cleanup.sh << 'FAIL' || return 1
rm() {
  case "${!#}" in
    .agents/.kit.*) return 1 ;;
  esac
  command rm "$@"
}
FAIL
  cat > ../backup.sh << 'SH' || return 1
cp() {
  [ "$1" != -p ] || return 1
  command cp "$@"
}
SH
  mkdir .agents && printf mine > .agents/.kit.12345678 && printf tail > AGENTS.md &&
    BASH_ENV="$PWD/../backup.sh" kit 0 vendor --profile library . &&
    BASH_ENV="$PWD/../fail-cleanup.sh" kit 1 vendor --remove . &&
    reported 'cannot remove file' && [ -f "$manifest" ] && kit 0 vendor --remove . &&
    printf tail | cmp - AGENTS.md && printf mine | cmp - .agents/.kit.12345678 &&
    find .agents -type f > ../remaining && printf '.agents/.kit.12345678\n' | cmp - ../remaining
}

profile_rollback() {
  local before
  cat > ../fail.sh << 'FAIL' || return 1
mv() {
  [ "$2" != docs/rules/modules.md ] || return 1
  case "${!#}" in
    */docs/rules/modules.md|*/engineering-kit.tsv) return 1 ;;
  esac
  command mv "$@"
}
FAIL
  printf tail > AGENTS.md && chmod 640 AGENTS.md && before=$(checksum .) &&
    BASH_ENV="$PWD/../fail.sh" kit 1 vendor --profile library . && reported modules.md &&
    [ "$(permission_bits AGENTS.md)" = '-rw-r-----' ] &&
    [ "$(checksum .)" = "$before" ] && kit 0 vendor --profile library . && before=$(checksum .) &&
    BASH_ENV="$PWD/../fail.sh" kit 1 vendor --remove --profile library . &&
    reported "$manifest" && [ "$(checksum .)" = "$before" ] &&
    BASH_ENV="$PWD/../fail.sh" kit 1 vendor --remove . && reported modules.md &&
    [ "$(checksum .)" = "$before" ]
}

profile_check cleanup_retry 'failed backup cleanup keeps a record for retry'
profile_check profile_signals 'profile transactions survive process and group signals'
profile_check profile_rollback 'failed copy and manifest rename roll back profiles'

. "$root/tests/dry-common.bash" || exit 1
preview_fixture() {
  mv "$clone/skills" "$sandbox/skills-$case_number" && mkdir "$clone/skills" &&
    mv "$sandbox/skills-$case_number/kit-review" "$clone/skills/" && cp -R "$root/profiles" "$clone/" &&
    git -C "$clone" add -f -A profiles skills && printf private-tail > "$repository/AGENTS.md"
}

preview_profiles() {
  preview_fixture && printf private-tail > "$repository/CLAUDE.md" &&
    printf private-tail > "$repository/AGENTS.override.md" &&
    compare_run 0 vendor --with-tooling --profile oss "$repository" && ! grep -q private-tail "$sandbox/preview" &&
    grep -Fq "$project_start" "$sandbox/preview" &&
    grep -Fxq "would create $repository/$base_preset" "$sandbox/preview" &&
    grep -Fxq "would create $repository/$config" "$sandbox/preview" &&
    grep -Fxq "would update $repository/CLAUDE.md" "$sandbox/preview" &&
    grep -Fxq "would update $repository/AGENTS.override.md" "$sandbox/preview" &&
    grep -Fxq "would update $repository/AGENTS.md" "$sandbox/preview" &&
    printf change >> "$clone/profiles/oss/$open_source" && compare_run 0 vendor "$repository"
}

preview_removal() {
  preview_fixture && mkdir "$repository/.claude" &&
    printf private-tail > "$repository/.claude/CLAUDE.md" && kit 0 vendor --profile oss "$repository" &&
    compare_run 0 vendor --remove --profile oss "$repository" &&
    grep -Fxq "would update $repository/.claude/CLAUDE.md" "$sandbox/preview" &&
    compare_run 0 vendor --remove "$repository" &&
    ! grep -q private-tail "$sandbox/preview"
}

check preview_profiles 'install and refresh previews match actual paths and leave checksums intact'
check preview_removal 'partial and full removal previews match actual paths and leave checksums intact'
[ "$failures" = 0 ]
