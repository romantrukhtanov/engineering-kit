# shellcheck shell=bash
manifest=.agents/engineering-kit.tsv
license=.agents/engineering-kit-LICENSE
review=.agents/skills/kit-review/SKILL.md
second_review=.claude/skills/kit-review/SKILL.md
start='<!-- engineering-kit:start -->'
end='<!-- engineering-kit:end -->'

# Reads case_number, sets nothing.
run_case() (
  export HOME="$sandbox/home-$case_number"
  export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
  export CLAUDE_CONFIG_DIR="$HOME/.claude" CODEX_HOME="$HOME/.codex"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
  mkdir "$HOME" "case $case_number" && cd "case $case_number" || exit 1
  case "$1" in
    profile_case) copy_checkout "kit with spaces" kit-review || return 1 ;;
    empty | index_untouched) copy_checkout "kit with spaces" || exit 1 ;;
    *) copy_checkout "kit with spaces" kit-review kit-stack || exit 1 ;;
  esac
  git init -q --template= repo && cd repo || exit 1
  checkout="$PWD/../kit with spaces"
  cli="$PWD/../command"
  ln -s "kit with spaces/bin/kit" "$cli" || exit 1
  "$1" || exit 1
  [ ! -e "$XDG_STATE_HOME" ] && [ ! -e "$CLAUDE_CONFIG_DIR" ] && [ ! -e "$CODEX_HOME" ]
)

# Reads log, sets nothing.
vendor_error() {
  grep -F 'vendor: ' "$log" | grep -F "$1" | grep -F "$2" | grep -F 'writable and run kit vendor' > /dev/null
}
