#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/vendor-common.bash" || exit 1

damaged() {
  local before after
  printf '%s\n' "$start" > CLAUDE.md && before=$(checksum .) && kit 1 vendor . &&
    reported 'damaged markers' && after=$(checksum .) && [ "$before" = "$after" ] || return 1
  : > CLAUDE.md && chmod 444 CLAUDE.md && kit 1 vendor . && reported read-only &&
    [ ! -e AGENTS.md ] && chmod 644 CLAUDE.md && kit 0 vendor . || return 1
  printf '%s\n' "$end" >> CLAUDE.md && before=$(checksum .) && kit 1 vendor --remove . &&
    after=$(checksum .) && [ "$before" = "$after" ]
}

# Reads checkout, license and manifest, sets nothing.
index_untouched() {
  local skill
  printf keep > tracked && git add tracked && cp .git/index ../index || return 1
  kit 0 vendor . && cmp .git/index ../index || return 1
  {
    printf 'A  tracked\n?? AGENTS.md\n?? %s\n?? %s\n' "$manifest" "$license" || return 1
    for skill in "$checkout"/skills/kit-*; do
      printf '?? .agents/skills/%s/SKILL.md\n?? .claude/skills/%s/SKILL.md\n' "${skill##*/}" "${skill##*/}" || return 1
    done
  } | sort > ../expected || return 1
  git status --porcelain --untracked-files=all | sort | cmp - ../expected
}

usage() {
  kit 0 help && reported vendor && kit 2 vendor && kit 2 vendor --check &&
    kit 2 vendor --remove && kit 2 vendor --wrong . && kit 2 vendor . . &&
    kit 2 vendor --check --remove . && [ ! -e AGENTS.md ]
}

# Reads log, sets nothing.
large_error_log() {
  awk 'BEGIN { for (line = 1; line <= 20000; line++) print "vendor: path: write: writable and run kit vendor" }' > "$log" &&
    vendor_error path write
}

# Reads manifest, review, sets nothing.
partial_update() {
  local before retry
  mkdir -p .claude/skills && before=$(checksum .) || return 1
  for retry in remove update; do
    chmod 555 .claude/skills && kit 1 vendor . || return 1
    chmod 755 .claude/skills && [ -f AGENTS.md ] && [ -f "$review" ] &&
      grep -Fq "$review" "$manifest" && grep -Fq AGENTS.md "$manifest" &&
      ! grep -Fq .claude "$manifest" && vendor_error .claude/skills/ 'create folder' || return 1
    if [ "$retry" = update ]; then
      kit 0 vendor . && kit 0 vendor --check . || return 1
    fi
    kit 0 vendor --remove . && [ "$(checksum .)" = "$before" ] || return 1
  done
}

# Reads checkout, review, sets nothing.
write_advice() {
  kit 0 vendor . && chmod 555 "${review%/*}" &&
    printf 'changed\n' >> "$checkout/skills/kit-review/SKILL.md" &&
    printf 'changed\n' >> "$checkout/rules/core.md" && kit 1 vendor . || return 1
  chmod 755 "${review%/*}" && vendor_error "$review" 'write' &&
    grep -Fxq changed AGENTS.md && kit 0 vendor . && kit 0 vendor --check .
}

# Reads checkout, manifest, sets tool_path.
manifest_failure() {
  local before
  mkdir ../tools && cat > ../tools/mv << 'SH' || return 1
#!/usr/bin/env bash
case "${!#}" in
  */engineering-kit.tsv) exit 1 ;;
esac
exec /bin/mv "$@"
SH
  chmod +x ../tools/mv && printf mine > AGENTS.md && before=$(checksum .) || return 1
  tool_path="$PWD/../tools:$PATH"
  kit 1 vendor . && vendor_error "$manifest" rename && [ "$(checksum .)" = "$before" ] || return 1
  tool_path=$PATH
  kit 0 vendor . && before=$(checksum .) && printf 'changed\n' >> "$checkout/skills/kit-review/SKILL.md" || return 1
  tool_path="$PWD/../tools:$PATH"
  kit 1 vendor . && vendor_error "$manifest" rename && [ "$(checksum .)" = "$before" ] || return 1
  tool_path=$PATH
  kit 0 vendor . && kit 0 vendor --check . && kit 0 vendor --remove . && printf mine | cmp - AGENTS.md
}

# Reads manifest, review, sets nothing.
partial_removal() {
  local before
  before=$(checksum .) && kit 0 vendor . && chmod 555 "${review%/*}" &&
    kit 1 vendor --remove . || return 1
  chmod 755 "${review%/*}" && [ ! -e AGENTS.md ] && [ -f "$review" ] &&
    [ -f "$manifest" ] && vendor_error "$review" remove &&
    kit 0 vendor --remove . && [ "$(checksum .)" = "$before" ]
}

# Reads manifest, sets nothing.
partial_prune() {
  local before
  before=$(checksum .) && kit 0 vendor . && chmod 555 .claude/skills &&
    kit 1 vendor --remove . || return 1
  chmod 755 .claude/skills && [ -f "$manifest" ] && vendor_error .claude/skills/ remove &&
    kit 0 vendor --remove . && [ "$(checksum .)" = "$before" ]
}

# Reads checkout, review, sets nothing.
partial_upgrade() {
  local before
  before=$(checksum .) && kit 0 vendor . && mkdir "$checkout/skills/kit-added" &&
    printf new > "$checkout/skills/kit-added/SKILL.md" && chmod 555 "${review%/*}" &&
    printf changed >> "$checkout/skills/kit-review/SKILL.md" && kit 1 vendor . || return 1
  chmod 755 "${review%/*}" && [ -f .agents/skills/kit-added/SKILL.md ] &&
    kit 0 vendor --remove . && [ "$(checksum .)" = "$before" ]
}

# Reads manifest, sets nothing.
partial_rules() {
  local before
  mkdir .claude && printf mine > .claude/CLAUDE.md && before=$(checksum .) &&
    chmod 555 .claude && kit 1 vendor . || return 1
  chmod 755 .claude && grep -Fq AGENTS.md "$manifest" && ! grep -Fq CLAUDE.md "$manifest" &&
    kit 0 vendor --remove . && [ "$(checksum .)" = "$before" ]
}

# Reads manifest, sets nothing.
manifest_permissions() {
  local before
  mkdir -p .agents/skills && before=$(checksum .) && chmod 555 .agents &&
    kit 1 vendor . || return 1
  chmod 755 .agents && vendor_error "$manifest" 'write' && [ "$(checksum .)" = "$before" ] &&
    kit 0 vendor . && kit 0 vendor --remove . && [ "$(checksum .)" = "$before" ]
}

# Reads checkout, manifest, sets nothing.
unowned_rules() {
  { printf '%s\n' "$start" && cat "$checkout/rules/core.md" && printf '%s\n' "$end"; } > AGENTS.md || return 1
  cp AGENTS.md ../original && kit 1 vendor . && reported 'unrecorded block' &&
    ! grep -Fq AGENTS.md "$manifest" && kit 0 vendor --remove . && cmp ../original AGENTS.md
}

# Reads checkout, license and manifest, sets nothing.
license_copy() {
  kit 0 vendor . && cmp "$checkout/LICENSE" "$license" &&
    grep -Fq "file"$'\t'"$license"$'\t' "$manifest" && kit 0 vendor --check . &&
    printf 'updated notice\n' >> "$checkout/LICENSE" &&
    kit 1 vendor --check . && reported "$license" && kit 0 vendor . && cmp "$checkout/LICENSE" "$license" &&
    rm "$license" && kit 1 vendor --check . && reported "$license" && [ ! -e "$license" ] &&
    kit 0 vendor . && cmp "$checkout/LICENSE" "$license" && kit 0 vendor --remove . && [ ! -e "$license" ]
}

# Reads checkout, sets nothing.
missing_license() {
  local before
  rm "$checkout/LICENSE" && before=$(checksum .) && kit 1 vendor . && reported LICENSE &&
    [ "$(checksum .)" = "$before" ]
}

# Reads license and manifest, sets nothing.
edited_license() {
  local before
  before=$(checksum .) && kit 0 vendor . && printf mine > "$license" &&
    kit 1 vendor . && reported "$license" && kit 1 vendor --check . && reported "$license" &&
    kit 1 vendor --remove . && reported "$license" && printf mine | cmp - "$license" &&
    grep -Fq "$license" "$manifest" && rm "$license" && kit 0 vendor --remove . &&
    [ "$(checksum .)" = "$before" ]
}

# Reads manifest, review and second_review, sets nothing.
retry_removal() {
  local before
  before=$(checksum .) && kit 0 vendor . && cp AGENTS.md ../original &&
    sed 's/^# Engineering rules/# Edited/' ../original > AGENTS.md &&
    printf mine > "$review" && printf mine > "$second_review" &&
    kit 1 vendor --remove . && reported AGENTS.md && reported "$review" && reported "$second_review" &&
    grep -Fq AGENTS.md "$manifest" && grep -Fq "$review" "$manifest" && grep -Fq "$second_review" "$manifest" &&
    cp ../original AGENTS.md && rm "$review" "$second_review" && kit 0 vendor --remove . &&
    [ "$(checksum .)" = "$before" ]
}

check damaged 'damaged markers and read-only rules stop writes'
check index_untouched 'documented paths only and identical index'
check usage 'wrong usage exits 2'
check large_error_log 'matching a long diagnostic log survives pipefail'
check partial_update 'partial vendor can be removed or resumed'
check write_advice 'failed skill write names the path and remedy'
check manifest_failure 'failed manifest rename leaves the previous tree intact'
check partial_removal 'failed file removal can be retried'
check partial_prune 'failed folder removal can be retried'
check partial_upgrade 'partial upgrade removes new and previously owned folders'
check partial_rules 'failed rules write never claims the user file'
check manifest_permissions 'unwritable manifest folder leaves no untracked copies'
check unowned_rules 'matching user block stays unowned'
check license_copy 'license copied, checked, refreshed and removed'
check missing_license 'missing kit license stops all writes'
check edited_license 'edited license stays recorded until deleted'
check retry_removal 'retry removes restored rules and forgets deleted copies'
[ "$failures" = 0 ]
