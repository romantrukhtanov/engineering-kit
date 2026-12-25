#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1
. "$root/tests/dry-common.bash" || exit 1

# Reads HOME and clone.
dry_usage() {
  kit 0 install --target codex --dry-run && reported 'would create link' &&
    kit 2 install --dry-run --dry-run && kit 2 update --target --dry-run codex &&
    kit 2 uninstall --dry-run --unknown && kit 2 doctor --dry-run &&
    kit 2 probe --dry-run && kit 2 review-cli --dry-run &&
    kit 2 vendor --check --dry-run . && kit 0 help && reported --dry-run
}

# Reads HOME, sandbox and clone.
dry_install() {
  local tool
  for tool in claude codex antigravity opencode bb; do
    compare_run 0 install --target "$tool" && compare_run 0 install --target "$tool" &&
      compare_run 0 uninstall --target "$tool" || return 1
  done
  compare_run 0 install --target codex && compare_run 0 install --target paseo &&
    compare_run 0 uninstall --target paseo && compare_run 0 uninstall
}

# Reads HOME, sandbox and clone.
broken_tools() {
  local path initial
  local paths=("$CLAUDE_CONFIG_DIR/skills/kit-review" "$XDG_CONFIG_HOME/opencode/skills/kit-review"
    "$HOME/.gemini/config/skills/kit-review" "$BB_DATA_DIR/skills/kit-host-bb")
  for path in "${paths[@]}"; do
    mkdir -p "${path%/*}" && touch "$path" || return 1
  done
  initial=$(checksum) && kit 1 install --target all --dry-run && [ "$initial" = "$(checksum)" ] || return 1
  for path in "${paths[@]}"; do
    reported "$path" || return 1
  done
}

dry_states() {
  local link="$HOME/.agents/skills/kit-review"
  compare_run 0 uninstall --target codex && compare_run 0 install --target codex && compare_run 0 install --target codex &&
    rm "$link" && compare_run 0 install --target codex && rm "$link" && touch "$link" &&
    compare_run 1 install --target codex && compare_run 1 uninstall --target codex && rm "$link" &&
    compare_run 0 uninstall --target codex && kit 0 install --target codex && rm "$link" && compare_run 0 uninstall
}

# Reads sandbox and HOME, verifies the same actionable failures in both modes.
dry_errors() {
  local rules="$CODEX_HOME/AGENTS.md" reason
  for reason in 'damaged markers' 'read-only' 'not a regular file'; do
    case "$reason" in
      'damaged markers') printf '%s\n' '<!-- engineering-kit:start -->' > "$rules" || return 1 ;;
      read-only) chmod 400 "$rules" || return 1 ;;
      *) rm "$rules" && ln -s "$sandbox" "$rules" || return 1 ;;
    esac
    compare_run 1 install --target codex && reported "$reason" &&
      grep -Fq "$reason" "$sandbox/preview" || return 1
  done
  rm "$rules" && printf 'one\ntwo\nthree\nprivate\n' > "$rules" &&
    compare_run 0 install --target codex && ! grep -Eq 'one$|two$|three$' "$sandbox/preview" &&
    ! grep -q '^ private$' "$sandbox/preview"
}

preview_signals() {
  local signal signal_status
  local signals=(HUP INT QUIT TERM PIPE)
  interrupt_command "${signals[@]}" || return 0
  cat >> "$clone/lib/common.sh" << 'SH' || return 1
[ -d "$scratch" ] && printf '%s\n' "$scratch" > "$HOME/path" || exit 1
kill -s "$signal" "$$" || exit 1
SH
  for signal in "${signals[@]}"; do
    signal_status=0
    signal="$signal" "${interrupt_launch[@]}" install --dry-run --target codex > "$log" 2>&1 || signal_status=$?
    case "$signal:$signal_status" in
      HUP:129 | INT:130 | QUIT:131 | TERM:143 | PIPE:141) ;;
      *)
        printf '%s exited %s\n' "$signal" "$signal_status" >&2
        return 1
        ;;
    esac
    [ -s "$HOME/path" ] && [ ! -e "$(< "$HOME/path")" ] && rm "$HOME/path" || return 1
  done
}

check preview_signals 'preview signals preserve status and clean scratch' quick
check dry_usage 'dry-run option order and incompatible commands' quick
check dry_install 'dry-run install and uninstall match each tool and host'
check broken_tools 'broken tool installs are reported without preview writes'
check dry_states 'dry-run preserves fresh, complete, partial and broken homes'
check dry_errors 'dry-run matches rules errors and limits diff context' quick
[ "$failures" = 0 ]
