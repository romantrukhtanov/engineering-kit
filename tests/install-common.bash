# shellcheck shell=bash
mkdir tools || exit 1
for utility in bash cat chmod cmp cp date diff find grep ln mkdir mktemp mv ps readlink rm rmdir sleep stat uname; do
  executable=$(type -P "$utility") || exit 1
  ln -s "$executable" "tools/$utility" || exit 1
done
jq_path=$(type -P jq) || jq_path=
if [ -n "$jq_path" ]; then
  mkdir json || exit 1
  ln -s "$jq_path" json/jq || exit 1
fi

# Keep the full source tree for tests of the checker and of every shipped skill.
install_fixture() {
  fixture_root="$sandbox/kit"
  copy_checkout "$fixture_root" "$@"
}

run_install_case() {
  case "$1" in
    host_checks | core_host_names | changelog_names | plain_scalar | malformed_references) ;;
    *)
      if [ -n "${fixture_root:-}" ]; then
        local root=$fixture_root cli="$fixture_root/bin/kit"
      fi
      ;;
  esac
  "$1"
}

# Reads sandbox, case_number and root.
run_case() (
  export HOME="$sandbox/case $case_number"
  export GIT_CONFIG_GLOBAL="$HOME/.gitconfig"
  export CLAUDE_CONFIG_DIR="$HOME/.claude" CODEX_HOME="$HOME/.codex"
  export XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
  local state="$XDG_STATE_HOME/engineering-kit" opencode="$XDG_CONFIG_HOME/opencode"
  local claude="$CLAUDE_CONFIG_DIR/CLAUDE.md" codex="$CODEX_HOME/AGENTS.md"
  local gemini="$HOME/.gemini/GEMINI.md" copies="$HOME/.gemini/config/skills" json="$opencode/opencode.json"
  local tool_path="$sandbox/tools:$sandbox/json"
  mkdir -p "${claude%/*}" "${codex%/*}" "${gemini%/*}" "${json%/*}" || exit 1
  if ! run_install_case "$1"; then
    if [ -f "$HOME/trace" ]; then
      cat "$HOME/trace" >&2
    fi
    exit 1
  fi
)

# Reads HOME, writes a synthetic revision to the bare test origin.
origin_revision() (
  export GIT_DIR="$HOME/origin" GIT_WORK_TREE="$HOME/source"
  local tree revision
  cd "$GIT_WORK_TREE" && git add -A && tree=$(git write-tree) &&
    revision=$(git commit-tree "$tree" -m fixture "$@") && git update-ref HEAD "$revision"
)

# Reads HOME, sets cli.
update_clone() {
  export GIT_AUTHOR_NAME=Kit GIT_COMMITTER_NAME=Kit GIT_ALLOW_PROTOCOL=file
  export GIT_AUTHOR_EMAIL=kit@example.invalid GIT_COMMITTER_EMAIL=kit@example.invalid
  export KIT_LOCK_WAIT_SECONDS=0
  copy_checkout "$HOME/source" kit-review kit-stack && git init -q --bare "$HOME/origin" &&
    git -C "$HOME/origin" symbolic-ref HEAD refs/heads/main && origin_revision &&
    git clone -q "$HOME/origin" "$HOME/installed" && ln -s installed/bin/kit "$HOME/kit" || return 1
  cli="$HOME/kit"
}

# Reads HOME, updates rules, a skill and an install-only message in the fixture.
advance_origin() {
  local source="$HOME/source"
  printf '\nUpdated rule\n' >> "$source/rules/core.md" &&
    printf '\nUpdated skill\n' >> "$source/skills/kit-review/SKILL.md" &&
    sed 's/%s: updated %s/%s: new installer updated %s/' "$source/bin/kit" > "$HOME/installer" &&
    cat "$HOME/installer" > "$source/bin/kit" && origin_revision -p HEAD
}
