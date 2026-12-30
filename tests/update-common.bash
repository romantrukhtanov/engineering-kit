# shellcheck shell=bash
git_path=$(type -P git) && ln -s "$git_path" "$sandbox/tools/git" || exit 1
tar_path=$(type -P tar) && ln -s "$tar_path" "$sandbox/tools/tar" || exit 1

# Reads HOME, checks the installed commit against a fixture revision.
installed_at() {
  local expected_revision installed_revision
  expected_revision=$(git -C "$HOME/origin" rev-parse "$1^{commit}") &&
    installed_revision=$(git -C "$HOME/installed" rev-parse HEAD) &&
    [ "$installed_revision" = "$expected_revision" ]
}
