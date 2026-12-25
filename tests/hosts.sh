#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/install-common.bash" || exit 1
install_fixture kit-review || exit 1

# Reads HOME and tool_path, sets tool_path.
stub_bb() {
  # The stub expands HOME when invoked.
  # shellcheck disable=SC2016
  mkdir -p "$HOME/tools" &&
    printf '%s\n' '#!/bin/sh' ': > "$HOME/called"' 'exit 1' > "$HOME/tools/bb" &&
    chmod +x "$HOME/tools/bb" || return 1
  tool_path="$HOME/tools:$tool_path"
}

# Reads HOME, root, state and log.
bb_lifecycle() {
  export BB_DATA_DIR="$HOME/custom bb"
  local skills="$BB_DATA_DIR/skills" before installed
  mkdir -p "$skills/kit-old" && printf 'keep\r\n' > "$BB_DATA_DIR/AGENTS.md" &&
    printf 'original' > "$skills/kit-old/SKILL.md" && ln -s kit-old "$skills/mine" || return 1
  before=$(checksum "$BB_DATA_DIR") || return 1
  kit 0 install --target bb && reported 'CLI not found on PATH' &&
    [ "$(readlink "$skills/kit-host-bb")" = "$root/hosts/bb/kit-host-bb" ] &&
    printf 'bb\tlink\t%s\n' "$skills/kit-host-bb" | cmp - "$state/owned.tsv" &&
    [ "$(ls -A "$skills")" = $'kit-host-bb\nkit-old\nmine' ] &&
    printf 'keep\r\n' | cmp - "$BB_DATA_DIR/AGENTS.md" &&
    printf 'original' | cmp - "$skills/kit-old/SKILL.md" && [ "$(readlink "$skills/mine")" = kit-old ] || return 1
  installed=$(checksum) && kit 0 install --target bb && reported "unchanged $skills/kit-host-bb" &&
    [ "$(checksum)" = "$installed" ] && kit 0 uninstall --target bb &&
    [ "$(checksum "$BB_DATA_DIR")" = "$before" ] && [ ! -s "$state/owned.tsv" ] && [ ! -e "$HOME/.bb" ]
}

# Reads HOME, state and log.
bb_doctor() {
  local link="$HOME/.bb/skills/kit-host-bb"
  stub_bb && kit 1 doctor --target bb && reported "$link" && reported 'kit install --target bb' &&
    kit 0 install --target bb && rm "$link" &&
    kit 1 doctor --target bb && reported 'kit install --target bb' && [ "$(grep -Fc "$link" "$log")" = 1 ] &&
    ln -s "$HOME" "$link" && kit 1 doctor --target bb && reported 'move it away' &&
    reported 'kit install --target bb' && kit 1 install --target bb && kit 1 uninstall --target bb &&
    [ "$(readlink "$link")" = "$HOME" ] && [ ! -e "$HOME/called" ]
}

# Reads HOME, root and log.
bb_notices() {
  local skills="$HOME/.bb/skills" rules="$HOME/.bb/AGENTS.md" before
  stub_bb && kit 0 install --target bb && [ ! -e "$rules" ] &&
    ln -s "$root/skills/kit-review" "$skills/kit-review" && mkdir "$skills/kit-old" &&
    ln -s missing "$skills/kit-broken" && printf 'mine\n' > "$rules" && cat "$root/rules/core.md" >> "$rules" ||
    return 1
  before=$(checksum) && kit 0 doctor --target bb && [ "$(checksum)" = "$before" ] &&
    [ "$(grep -Fc 'left from an older setup: remove it so the skill is not loaded twice' "$log")" = 3 ] &&
    reported "$skills/kit-review -> $root/skills/kit-review" && reported "$skills/kit-broken -> missing" &&
    reported "$skills/kit-old" && reported "$rules" &&
    reported "the kit's rules are also installed for each tool: remove them from this file to avoid loading them twice" &&
    ! reported 'kit probe' && [ ! -e "$HOME/called" ]
}

# Reads HOME, root and log.
bb_presence() {
  local link="$HOME/.bb/skills/kit-host-bb"
  kit 1 install --target bb && reported 'bb: skipped' && kit 1 doctor --target bb && reported 'bb: skipped' &&
    kit 0 install --target all && reported 'bb: skipped' && [ ! -e "$HOME/.bb" ] &&
    stub_bb && kit 0 install --target all && [ "$link" -ef "$root/hosts/bb/kit-host-bb" ] &&
    kit 0 uninstall --target all && [ ! -L "$link" ]
}

# Reads HOME and state, sets cli.
bb_ownership() {
  local link="$HOME/.bb/skills/kit-host-bb"
  cli="$HOME/first kit/bin/kit"
  stub_bb && copy_checkout "$HOME/first kit" && kit 0 install --target bb && rm -r "$state" &&
    kit 0 uninstall --target bb && [ -L "$link" ] && kit 0 install --target bb &&
    mv "$HOME/first kit" "$HOME/moved kit" || return 1
  cli="$HOME/moved kit/bin/kit"
  kit 1 doctor --target bb && reported 'points to another kit location' && reported 'kit install --target bb' &&
    kit 0 install --target bb && [ "$link" -ef "$HOME/moved kit/hosts/bb/kit-host-bb" ] &&
    kit 0 doctor --target bb && kit 0 uninstall --target bb && [ ! -L "$link" ]
}

# Reads log.
bb_usage() {
  stub_bb && kit 2 probe --target bb && reported 'Usage: kit' &&
    kit 2 review-cli --with bb --base HEAD --head HEAD && reported 'Usage: kit'
}

# Reads root and log.
host_checks() (
  local folder=hosts/bb/kit-host-bb
  mkdir -p host-check && cd host-check && copy_checker &&
    cp -R "$root/hosts" "$root/skills" "$root/rules" . &&
    git init -q && git add -A && "$BASH" scripts/check.sh > "$log" 2>&1 || exit 1
  printf '%s\n' '---' 'name: kit-review' 'description: example' '---' 'kit-missing' > "$folder/SKILL.md" || exit 1
  "$BASH" scripts/check.sh > "$log" 2>&1
  [ "$?" = 1 ] && reported 'does not match the folder' && reported 'kit-missing' || exit 1
  mv "$folder" hosts/bb/kit-review && git add -A || exit 1
  "$BASH" scripts/check.sh > "$log" 2>&1
  [ "$?" = 1 ] && reported 'must start with kit-host-'
)

check bb_lifecycle 'bb links only its skill, records ownership, repeats and uninstalls cleanly' quick
check bb_doctor 'bb doctor reports missing and foreign links with repair advice'
check bb_notices 'bb doctor warns about old skills and duplicate rules without calling bb'
check bb_presence 'bb is skipped when absent and included in all when present'
check bb_ownership 'bb adopts its link after state loss and repairs it after a move'
check bb_usage 'probe and review-cli reject bb with usage and exit 2'
check host_checks 'host skills require matching prefixed names and valid references'

git_path=$(type -P git) && ln -s "$git_path" "$sandbox/tools/git" || exit 1

# Reads HOME, root and tool_path, sets cli and tool_path.
host_discovery() {
  local folder="$HOME/kit/hosts/sample" link="$HOME/.sample/plugins/kit-host-sample"
  cli="$HOME/kit/bin/kit"
  copy_checkout "$HOME/kit" && mkdir "$folder" "$folder/kit-host-sample" "$HOME/tools" &&
    cp "$root/hosts/bb/kit-host-bb/SKILL.md" "$folder/kit-host-sample/" &&
    printf '%s\n' program=launcher data_env=SAMPLE_HOME default_dir=.sample skills_dir=plugins > "$folder/host.conf" &&
    ln -s "$BASH" "$HOME/tools/launcher" || return 1
  tool_path="$HOME/tools:$tool_path"
  kit 0 help && reported 'sample|' && kit 0 install --target sample &&
    [ "$link" -ef "$folder/kit-host-sample" ] && kit 0 doctor --target sample &&
    kit 0 uninstall --target sample && [ ! -L "$link" ]
}

# Reads HOME, sets cli.
broken_host() {
  local folder="$HOME/kit/hosts/broken"
  cli="$HOME/kit/bin/kit"
  # The invalid configuration must contain literal command substitution.
  # shellcheck disable=SC2016
  copy_checkout "$HOME/kit" && mkdir "$folder" "$folder/kit-host-broken" &&
    touch "$folder/kit-host-broken/SKILL.md" && kit 1 install --target broken && reported host.conf &&
    printf '%s\n' 'program=$(touch "$HOME/evaluated")' > "$folder/host.conf" &&
    kit 1 install --target broken && reported host.conf && [ ! -e "$HOME/evaluated" ] &&
    printf '%s\n' program=launcher data_env=BAD > "$folder/host.conf" &&
    kit 1 doctor --target broken && reported host.conf && kit 0 install --target codex &&
    printf '%s\n' program=launcher > "$folder/host.conf" && rm "$folder/kit-host-broken/SKILL.md" &&
    kit 1 install --target broken && reported 'kit-host-broken/SKILL.md'
}

# Reads root, state, copies and HOME.
paseo_lifecycle() {
  local link="$HOME/.agents/skills/kit-host-paseo" copy="$copies/kit-host-paseo"
  local source="$root/hosts/paseo/kit-host-paseo"
  kit 1 install --target paseo && reported 'no tool' && reported 'kit install --target' &&
    kit 0 install --target codex && kit 0 install --target antigravity && kit 0 install --target paseo &&
    [ "$link" -ef "$source" ] && [ ! -L "$copy" ] && diff -r "$source" "$copy" &&
    grep -Fxq $'paseo\tlink\t'"$link" "$state/owned.tsv" && grep -Fxq $'paseo\tcopy\t'"$copy" "$state/owned.tsv" &&
    kit 0 doctor --target paseo && rm "$link" && kit 1 doctor --target paseo &&
    reported "$link" && reported 'kit install --target paseo' && kit 0 install --target paseo &&
    kit 0 uninstall --target antigravity && kit 0 doctor --target paseo && reported "$copy" &&
    reported 'no longer installed' && kit 0 uninstall --target paseo && [ ! -L "$link" ] &&
    [ ! -e "$copy" ] && [ -L "$HOME/.agents/skills/kit-review" ] && ! grep -q '^paseo' "$state/owned.tsv"
}

# Reads HOME and tool_path, sets tool_path.
stub_paseo() {
  mkdir "$HOME/tools" && ln -s "$BASH" "$HOME/tools/paseo" || return 1
  tool_path="$HOME/tools:$tool_path"
}

# Reads HOME, copies and tool_path.
paseo_presence() {
  local link="$HOME/.agents/skills/kit-host-paseo"
  mkdir "$HOME/.paseo" && kit 0 install --target all && [ ! -L "$link" ] &&
    stub_paseo && kit 0 install --target all && [ -L "$link" ] && [ -d "$copies/kit-host-paseo" ] &&
    kit 0 uninstall --target all && [ ! -L "$link" ] && [ ! -e "$copies/kit-host-paseo" ]
}

# Reads root and log.
core_host_names() (
  mkdir -p names/docs names/hosts/sample && cd names && copy_checker &&
    cp -R "$root/skills" "$root/rules" . && printf 'examples samples\n' > docs/example.md &&
    git init -q && git add -A && "$BASH" scripts/check.sh > "$log" 2>&1 || exit 1
  printf 'A SaMpLe.\n' >> docs/example.md || exit 1
  "$BASH" scripts/check.sh > "$log" 2>&1
  [ "$?" = 1 ] && reported docs/example.md && reported SaMpLe
)

check host_discovery 'discovered host supports help, install, doctor and uninstall'
check broken_host 'invalid host files fail locally without evaluation'
check paseo_lifecycle 'paseo tracks links and copies and diagnoses missing and leftover skills'
check paseo_presence 'all includes paseo only on PATH'
check core_host_names 'core rejects whole host names regardless of case'

# Reads HOME, opencode, copies, claude, json and log.
all_order() {
  stub_paseo && kit 0 install --target all &&
    [ -f "$claude" ] && [ ! -e "$json" ] && ! reported 'manual step' &&
    [ -L "$opencode/skills/kit-host-paseo" ] && [ -f "$copies/kit-host-paseo/SKILL.md" ] &&
    awk '/^claude:/ { claude_line=NR }
         /^opencode:/ && !opencode_first { opencode_first=NR }
         /^opencode:/ { opencode_last=NR }
         /^paseo:/ && !host_first { host_first=NR }
         END { exit !(claude_line && claude_line < opencode_first && opencode_last < host_first) }' "$log"
}

check all_order 'all installs Claude before OpenCode and tools before hosts'

# Reads jq_path, root and json.
opencode_switch() {
  [ -n "$jq_path" ] || return 0
  printf '{"instructions":["keep"]}' > "$json" && kit 0 install --target opencode &&
    jq -e --arg rule "$root/rules/core.md" '.instructions == ["keep", $rule]' "$json" > /dev/null &&
    kit 0 doctor --target opencode && reported 'rules through instructions' &&
    kit 0 install --target claude && kit 1 doctor --target opencode &&
    reported 'duplicate' && reported 'kit install --target opencode' &&
    kit 0 install --target opencode && printf '{"instructions":["keep"]}' | cmp - "$json" &&
    kit 0 doctor --target opencode && reported 'rules through Claude' &&
    kit 0 uninstall --target claude && reported 'kit install --target opencode' &&
    kit 1 doctor --target opencode && reported 'missing' && reported 'kit install --target opencode' &&
    kit 0 install --target opencode && kit 0 doctor --target opencode && reported 'rules through instructions'
}

# Reads jq_path, root, json and opencode.
opencode_agents() {
  [ -n "$jq_path" ] || return 0
  kit 0 install --target claude && kit 0 install --target opencode && [ ! -e "$json" ] &&
    touch "$opencode/AGENTS.md" && kit 1 doctor --target opencode && reported 'kit install --target opencode' &&
    kit 0 install --target opencode && jq -e --arg rule "$root/rules/core.md" '.instructions == [$rule]' "$json" > /dev/null &&
    rm "$opencode/AGENTS.md" && kit 0 install --target opencode && [ ! -e "$json" ] &&
    kit 0 doctor --target opencode && reported 'rules through Claude'
}

# Reads jq_path, root, HOME and json, sets CLAUDE_CONFIG_DIR.
opencode_custom_claude() {
  [ -n "$jq_path" ] || return 0
  CLAUDE_CONFIG_DIR="$HOME/other"
  mkdir "$CLAUDE_CONFIG_DIR" && kit 0 install --target claude && kit 0 install --target opencode &&
    jq -e --arg rule "$root/rules/core.md" '.instructions == [$rule]' "$json" > /dev/null &&
    kit 0 doctor --target opencode && reported 'rules through instructions' &&
    kit 0 uninstall --target claude && ! reported 'kit install --target opencode'
}

# Reads jq_path, root and json.
opencode_disabled() {
  local variable
  [ -n "$jq_path" ] || return 0
  kit 0 install --target claude && kit 0 install --target opencode || return 1
  for variable in OPENCODE_DISABLE_CLAUDE_CODE OPENCODE_DISABLE_CLAUDE_CODE_PROMPT; do
    export "$variable=TrUe"
    kit 1 doctor --target opencode && reported 'kit install --target opencode' &&
      kit 0 install --target opencode && jq -e --arg rule "$root/rules/core.md" '.instructions == [$rule]' "$json" > /dev/null &&
      kit 0 doctor --target opencode && reported 'rules through instructions' || return 1
    export "$variable=0"
    kit 0 install --target opencode && [ ! -e "$json" ] || return 1
  done
}

# Reads root, json and jq_path.
opencode_preserve() {
  [ -n "$jq_path" ] || return 0
  printf '{"instructions":["%s/rules/core.md"]}' "$root" > "$json" &&
    kit 0 install --target claude && kit 0 install --target opencode &&
    kit 1 doctor --target opencode && reported 'duplicate' && reported 'by hand' &&
    kit 0 uninstall --target opencode && printf '{"instructions":["%s/rules/core.md"]}' "$root" | cmp - "$json"
}

# Reads sandbox and json, sets tool_path.
opencode_no_jq() {
  tool_path="$sandbox/tools"
  kit 0 install --target claude && kit 0 install --target opencode && ! reported manual &&
    [ ! -e "$json" ] && kit 0 doctor --target opencode && reported 'rules through Claude'
}

check opencode_switch 'OpenCode switches sources and reports duplicate and missing rules'
check opencode_agents 'OpenCode global AGENTS.md requires instructions'
check opencode_custom_claude 'OpenCode ignores a custom Claude folder'
check opencode_disabled 'both disable flags switch OpenCode to instructions'
check opencode_preserve 'OpenCode preserves unrecorded duplicate instructions'
check opencode_no_jq 'Claude fallback works without jq'
[ "$failures" = 0 ]
