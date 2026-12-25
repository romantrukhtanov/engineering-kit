# shellcheck shell=bash

# Reads HOME and XDG_CONFIG_HOME, sets ignore_path.
git_ignore_path() {
  local target=git
  if ignore_path=$(git config --global --includes --path --get core.excludesFile && printf .); then
    ignore_path=${ignore_path%$'\n.'}
  elif [ "$?" = 1 ]; then
    ignore_path="${XDG_CONFIG_HOME:-$HOME/.config}/git/ignore"
  else
    problem core.excludesFile 'cannot read the global Git configuration, check it and retry'
    return 1
  fi
  case "$ignore_path" in
    *$'\t'* | *$'\n'*) ;;
    /*) return 0 ;;
  esac
  problem core.excludesFile 'use an absolute file path or a path starting with ~/'
}

# Git can discover a work tree even when the final folder does not exist yet.
notice_work_tree() {
  local repository
  if repository=$(clear_git_environment && git -C "$destination_parent" rev-parse --show-toplevel 2> /dev/null); then
    print_status 'git: %s is in work tree %s, review the change there\n' "$rules_file" "$repository"
  fi
}

effective_ignore() (
  local repository
  clear_git_environment
  unset GIT_PREFIX GIT_NAMESPACE
  repository=$(mktemp -d "${TMPDIR:-/tmp}/kit-ignore.XXXXXXXX") || return 1
  trap 'rm -rf "$repository" || exit 1' EXIT
  git init -q --template= "$repository" && git -C "$repository" check-ignore -q .kit/tasks/probe
)

# Reads before and after, sets nothing.
manual_ignore() {
  local line pattern='^[.]kit/ *$'
  while IFS= read -r line; do
    if [[ "${line%$'\r'}" =~ $pattern ]]; then
      return 0
    fi
  done <<< "$before$after"
  return 1
}

# Reads action, rules and ownership, sets ownership.
notice_manual_ignore() {
  if [ "$action" = install ] && owned block "$rules"; then
    local action=uninstall
    record block "$rules" || return 1
  fi
  print_status 'git: .kit/ ignored by hand in %s, leaving it unchanged\n' "$rules"
}

# Reads ownership, sets ownership.
manage_ignore() {
  local target=git action=$2 rules_issue='check the file path and permissions'
  local start='# engineering-kit:start' end='# engineering-kit:end'
  if ! manage_rules "$1" block; then
    [ -z "$rules_issue" ] || problem "$1" "$rules_issue. Check core.excludesFile and retry"
    return 1
  fi
}

# Reads ownership, action and ignore_path, sets ownership.
sync_ignore() {
  local owner kind path installed=0 failed=0
  while IFS=$'\t' read -r owner kind path; do
    if [ -n "$owner" ] && [ "$owner" != git ]; then
      installed=1
      break
    fi
  done <<< "$ownership"
  if [ "$action" = uninstall ]; then
    [ "$installed" = 0 ] || return 0
    if [[ "$ownership" != *$'\ngit\tblock\t'* ]] && type -P git > /dev/null; then
      git_ignore_path && manage_ignore "$ignore_path" validate
      return 0
    fi
    while IFS=$'\t' read -r owner kind path; do
      [ "$owner" = git ] && [ "$kind" = block ] || continue
      manage_ignore "$path" uninstall || failed=1
    done <<< "$ownership"
    return "$failed"
  fi
  if ! type -P git > /dev/null; then
    print_status 'git: git not found on PATH, skipping the global ignore file\n'
    return 0
  fi
  [ "$installed" = 1 ] || return 0
  git_ignore_path || return 1
  manage_ignore "$ignore_path" "$action"
}
