# shellcheck shell=bash
# Reads HOME, repository and clone, including Git internals and explicit refs.
fingerprint() {
  tree_entries "$HOME" "$repository" "$clone" | sort | cksum && git -C "$clone" show-ref --head
}

# Reads repository and clone, excluding Git bookkeeping only for path comparisons.
inventory() {
  tree_entries "$HOME" "$repository" "$clone" -name .git -prune -o | sort
}

# Reads log, sandbox and cli, compares both runs against independent snapshots.
compare_run() {
  local expected=$1 command=$2 before after total summary
  shift 2
  before=$(fingerprint) && kit "$expected" "$command" --dry-run "$@" && after=$(fingerprint) &&
    [ "$before" = "$after" ] || return 1
  total=$(awk '/^would / {count++} END {print count+0}' "$log") && summary=$(tail -n 1 "$log") || return 1
  case "$total" in
    0) [ "$summary" = 'Nothing would change.' ] || return 1 ;;
    1) [ "$summary" = '1 change would be made.' ] || return 1 ;;
    *) [ "$summary" = "$total changes would be made." ] || return 1 ;;
  esac
  cp "$log" "$sandbox/preview" || return 1
  sed -nE 's@^would [^/]*(/.*)@\1@p' "$log" | sed 's/ -> .*//' | sort -u > "$sandbox/planned" || return 1
  inventory > "$sandbox/before" && kit "$expected" "$command" "$@" && inventory > "$sandbox/after" || return 1
  comm -3 "$sandbox/before" "$sandbox/after" | sed $'s/^\t//' | cut -f1 | sort -u > "$sandbox/actual" &&
    diff -u "$sandbox/actual" "$sandbox/planned"
}

# Reads sandbox, builds a local upstream without a working branch.
fixture_revision() (
  export GIT_DIR="$sandbox/origin" GIT_WORK_TREE="$sandbox/source"
  local tree revision
  cd "$GIT_WORK_TREE" && git add -A && tree=$(git write-tree) &&
    revision=$(git commit-tree "$tree" -m "$1" "${@:2}") && git update-ref HEAD "$revision"
)

# Reads sandbox and case_number.
run_case() (
  export HOME="$sandbox/test $case_number" GIT_ALLOW_PROTOCOL=file
  export GIT_CONFIG_GLOBAL="$HOME/.gitconfig" XDG_CONFIG_HOME="$HOME/.config" XDG_STATE_HOME="$HOME/.local/state"
  export CLAUDE_CONFIG_DIR="$HOME/.claude" CODEX_HOME="$HOME/.codex" BB_DATA_DIR="$HOME/.bb"
  export TMPDIR="$HOME/scratch"
  local clone="$sandbox/kit $case_number" repository="$sandbox/repo $case_number"
  local log="$sandbox/output" tool_path="$sandbox/tools:$PATH"
  local cli="$clone/bin/kit"
  mkdir -p "$TMPDIR" "$CLAUDE_CONFIG_DIR" "$CODEX_HOME" "$HOME/.gemini" "$XDG_CONFIG_HOME/opencode" "$BB_DATA_DIR" &&
    git init -q "$repository" && git clone -q "$sandbox/origin" "$clone" || exit 1
  if ! "$1"; then
    cat "$log" >&2 || exit 1
    exit 1
  fi
)

export HOME="$sandbox"
stub=$(type -P true) && mkdir tools && ln -s "$stub" tools/paseo && copy_checkout source kit-review kit-stack &&
  git init -q --bare origin && git -C origin symbolic-ref HEAD refs/heads/main || exit 1
export GIT_AUTHOR_NAME=Kit GIT_COMMITTER_NAME=Kit
export GIT_AUTHOR_EMAIL=kit@example.invalid GIT_COMMITTER_EMAIL=kit@example.invalid
fixture_revision 'preview fixture' || exit 1
