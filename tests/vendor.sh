#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
# shellcheck disable=SC2034
. "$root/tests/vendor-common.bash" || exit 1

empty() {
  local folder skill
  git init -q "$HOME/project" && kit 0 vendor "$HOME/project" &&
    kit 0 vendor --check "$HOME/project" || return 1
  kit 0 vendor . && kit 0 vendor --check . || return 1
  { printf '%s\n' "$start" && cat "$checkout/rules/core.md" && printf '%s\n' "$end"; } |
    cmp - AGENTS.md || return 1
  grep -Fq unknown "$manifest" || return 1
  for folder in .agents .claude; do
    for skill in "$checkout"/skills/kit-*; do
      [ ! -L "$folder/skills/${skill##*/}" ] && diff -r "$skill" "$folder/skills/${skill##*/}" &&
        grep -Fq "$folder/skills/${skill##*/}/SKILL.md" "$manifest" || return 1
    done
  done
}

unchanged() {
  local before after
  kit 0 vendor . && before=$(checksum .) && kit 0 vendor . && reported unchanged &&
    after=$(checksum .) && [ "$before" = "$after" ]
}

preserve() {
  local mode
  printf '~~~\r\n%s\r\n~~~\r\ntail' "$start" > AGENTS.md && chmod 640 AGENTS.md || return 1
  kit 0 vendor . && mode=$(permission_bits AGENTS.md) && [ "$mode" = '-rw-r-----' ] || return 1
  { printf '%s\n' "$start" && cat "$checkout/rules/core.md" && printf '%s\n' "$end"; } |
    awk '{printf "%s\r\n", $0}' > ../expected || return 1
  printf '~~~\r\n%s\r\n~~~\r\ntail' "$start" >> ../expected && cmp ../expected AGENTS.md
}

claude() {
  kit 0 vendor . && [ ! -e CLAUDE.md ] && [ ! -e .claude/CLAUDE.md ] || return 1
  : > CLAUDE.md && kit 1 vendor --check . && kit 0 vendor . &&
    grep -Fxq "$start" CLAUDE.md && cmp AGENTS.md CLAUDE.md
}

nested() {
  mkdir .claude && printf 'keep' > .claude/CLAUDE.md && kit 0 vendor . &&
    grep -Fxq "$start" .claude/CLAUDE.md && [ ! -e CLAUDE.md ] &&
    kit 0 vendor --remove . && printf keep | cmp - .claude/CLAUDE.md
}

stale() {
  local before after
  local assets="$checkout/skills/kit-review/assets"
  kit 0 vendor . && mkdir "$assets" && printf 'icon\0bytes' > "$assets/icon.bin" &&
    printf 'new rules\n' >> "$checkout/rules/core.md" &&
    printf 'new skill\n' >> "$checkout/skills/kit-review/SKILL.md" || return 1
  before=$(checksum .) && kit 1 vendor --check . && reported AGENTS.md && reported "$review" &&
    reported "$second_review" && after=$(checksum .) && [ "$before" = "$after" ] || return 1
  kit 0 vendor . && grep -Fxq 'new rules' AGENTS.md && grep -Fxq 'new skill' "$review" &&
    cmp "$review" "$second_review" && cmp "$assets/icon.bin" "${review%/*}/assets/icon.bin" &&
    cmp "$assets/icon.bin" "${second_review%/*}/assets/icon.bin" && kit 0 vendor --check .
}

edited() {
  kit 0 vendor . && printf mine > "$review" && printf newer >> "$checkout/skills/kit-review/SKILL.md" &&
    kit 1 vendor . && reported "$review" && printf mine | cmp - "$review" &&
    cmp "$second_review" "$checkout/skills/kit-review/SKILL.md" &&
    kit 1 vendor --check . && reported "$review" && kit 1 vendor . && reported "$review"
}

foreign() {
  mkdir -p "${review%/*}" && printf mine > "$review" && kit 1 vendor . && reported "${review%/*}" &&
    printf mine | cmp - "$review" && [ -f "$second_review" ] && kit 1 vendor . &&
    kit 0 vendor --remove . && printf mine | cmp - "$review"
}

obsolete() {
  kit 0 vendor . && mv "$checkout/skills/kit-review" ../retired &&
    kit 1 vendor --check . && reported kit-review && kit 0 vendor . &&
    [ ! -e "${review%/*}" ] && [ ! -e "${second_review%/*}" ] && kit 0 vendor --check .
}

restore() {
  local before after
  before=$(checksum .) && kit 0 vendor . && kit 0 vendor --remove . && after=$(checksum .) &&
    [ "$before" = "$after" ] || return 1
  mkdir -p .agents/skills && printf 'one\r\ntwo' > AGENTS.md && : > CLAUDE.md &&
    before=$(checksum .) && kit 0 vendor . && kit 0 vendor --remove . && after=$(checksum .) &&
    [ "$before" = "$after" ]
}

# Reads checkout, manifest, review and second_review, sets nothing.
keep_edits() {
  kit 0 vendor . && printf tail >> AGENTS.md && printf mine > "$review" || return 1
  awk -F '\t' -v path="$review" '
    NR == 1 || $2 == path || ($1 == "folder" && index(path, $2 "/") == 1)
  ' "$manifest" > ../kept || return 1
  kit 1 vendor --remove . && reported "$review" && reported 'kept' && reported 'restore or delete' &&
    reported 'kit vendor --remove' && printf tail | cmp - AGENTS.md && printf mine | cmp - "$review" &&
    [ ! -e "$second_review" ] && cmp ../kept "$manifest" &&
    kit 1 vendor . && reported "$review" && reported 'modified copy' && ! reported foreign &&
    [ -f "$second_review" ] && printf mine | cmp - "$review" &&
    cp "$checkout/skills/kit-review/SKILL.md" "$review" && kit 0 vendor --check . &&
    kit 0 vendor --remove . && [ ! -e "$manifest" ] && printf tail | cmp - AGENTS.md
}

invalid() {
  mkdir ../repo$'\n' && kit 1 vendor ../repo$'\n' && [ ! -e AGENTS.md ] || return 1
  mkdir subdir && kit 1 vendor subdir && kit 1 vendor .. && kit 1 vendor missing &&
    [ ! -e missing ] && [ ! -e subdir/AGENTS.md ] && [ ! -e ../AGENTS.md ]
}

escape() {
  mkdir ../outside && printf keep > ../outside/rules && ln -s ../outside/rules AGENTS.md &&
    kit 1 vendor . && reported AGENTS.md && printf keep | cmp - ../outside/rules &&
    rm AGENTS.md && ln -s ../outside .agents && kit 1 vendor . && reported .agents &&
    [ ! -e ../outside/skills ] && [ ! -e ../outside/engineering-kit.tsv ] || return 1
  rm .agents && ln -s repo ../alias && kit 1 vendor ../alias && [ ! -e AGENTS.md ] || return 1
  kit 0 vendor . && cp "$manifest" ../saved || return 1
  printf 'folder\t.agents/skills/kit-review/../../../../outside\t-\n' >> "$manifest" &&
    kit 1 vendor --remove . && reported "$manifest" && [ -f "$review" ] && cp ../saved "$manifest" || return 1
  mv "${second_review%/*}" ../outside/skill && ln -s "$PWD/../outside/skill" "${second_review%/*}" &&
    rm "$review" && ln -s "$PWD/../outside/rules" "$review" &&
    kit 1 vendor . && kit 1 vendor --remove . && [ -f ../outside/skill/SKILL.md ] && printf keep | cmp - ../outside/rules
}

spaces() {
  kit 0 vendor "$PWD" && kit 0 vendor --check "$PWD" && kit 0 vendor --remove "$PWD"
}

check empty 'empty repository and check' quick
check unchanged 'second run leaves the tree unchanged'
check preserve 'rules above user text, CRLF and mode'
check claude 'only existing CLAUDE.md gets a block'
check nested 'nested Claude rules'
check stale 'check reports stale rules and skills, vendor refreshes both'
check edited 'edited skill kept, other copy updated'
check foreign 'foreign skill folder kept'
retired_extra() {
  local folder=${review%/*}
  kit 0 vendor . && printf mine > "$folder/note" && mv "$checkout/skills/kit-review" ../retired &&
    kit 0 vendor . && reported "$folder: kept" && printf mine | cmp - "$folder/note" &&
    [ ! -e "$review" ] && kit 0 vendor --check .
}

check retired_extra 'retired skill reports the folder kept for user files'
check obsolete 'retired skill removed'
check restore 'removal restores original tree'
check keep_edits 'removal preserves user edits'
check invalid 'missing and non-root paths refused'
check escape 'escaping links refused'
check spaces 'repository path with spaces'
[ "$failures" = 0 ]
