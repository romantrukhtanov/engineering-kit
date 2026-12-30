# shellcheck shell=bash

update_error() {
  printf 'update: %s\n' "$1" >&2
  exit 1
}

# Reads root, sets default_branch.
check_update_branch() {
  local branch default_ref exact_releases advice switch='git switch'
  branch=$(git symbolic-ref -q HEAD) || [ "$?" = 1 ] || exit 1
  if default_ref=$(git symbolic-ref -q refs/remotes/origin/HEAD); then
    default_branch=${default_ref#refs/remotes/origin/}
    if [ "$branch" = "refs/heads/$default_branch" ]; then
      return 0
    fi
  else
    [ "$?" = 1 ] || exit 1
    case "$branch" in
      refs/heads/main | refs/heads/master)
        default_branch=${branch#refs/heads/}
        return 0
        ;;
    esac
    if git show-ref --verify --quiet refs/remotes/origin/master; then
      default_branch=master
    else
      [ "$?" = 1 ] || exit 1
      default_branch=main
    fi
  fi
  if [ -z "$branch" ]; then
    git show-ref --verify --quiet "refs/heads/$default_branch" || {
      [ "$?" = 1 ] || exit 1
      switch+=' -C'
    }
  fi
  exact_releases=$(release_tags --points-at=HEAD refs/kit/tags/ refs/tags/) || exit 1
  advice="not on the default branch, run $switch $default_branch in $root"
  if [ -n "$exact_releases" ]; then
    advice+=", kit update --to is forward-only"
  fi
  update_error "$advice"
}

# Redact both complete URLs and abbreviated Git diagnostics.
update_git_error() {
  local diagnostics=$1 authority='([a-zA-Z][a-zA-Z0-9+.-]*://)[^/[:space:]]*@'
  if [ "$remote_url" != "$public_url" ]; then
    diagnostics=${diagnostics//"$remote_url"/"$public_url"}
  fi
  if [ -n "$url_credentials" ]; then
    diagnostics=${diagnostics//"$url_credentials"/}
  fi
  while [[ "$diagnostics" =~ $authority ]]; do
    diagnostics=${diagnostics/"${BASH_REMATCH[0]}"/"${BASH_REMATCH[1]}"}
  done
  update_error "$2: $diagnostics"
}

# Reads requested_release and the origin URLs before changing any local refs.
check_remote_release() {
  local diagnostics
  diagnostics=$(git ls-remote --tags --refs origin "refs/tags/$requested_release" 2>&1) ||
    update_git_error "$diagnostics" 'cannot list tags'
  [[ "$diagnostics"$'\n' = *$'\t'"refs/tags/$requested_release"$'\n'* ]] ||
    update_error "unknown release $requested_release, choose a published tag or run kit update"
}

# Keep ordered records distinct even when values contain newlines.
transport_settings() {
  local setting
  {
    git "$@" config --includes -z --get-regexp '^(http\.|credential\.|core\.(sshcommand|gitproxy)$|url\.|remote\.origin\.|protocol\.)' ||
      [ "$?" = 1 ]
  } | while IFS= read -r -d '' setting; do
    case "${setting%%$'\n'*}" in
      remote.origin.fetch | remote.origin.tagopt) continue ;;
    esac
    printf '%q\n' "$setting" || return 1
  done
}

# Git reads repository layout from the primary config before expanding includes.
preview_origin() {
  local clone_config bare_config clone_settings preview_settings bare
  clone_config=$(git rev-parse --path-format=absolute --git-path config) &&
    bare_config=$(cat "$git_folder/config") || return 1
  clone_config=${clone_config//\\/\\\\}
  clone_config=${clone_config//\"/\\\"}
  clone_config=${clone_config//$'\n'/\\n}
  {
    printf '[include]\n\tpath = "%s"\n%s\n' "$clone_config" "$bare_config" &&
      printf '[core]\n\thooksPath = /dev/null\n[maintenance]\n\tauto = false\n' &&
      printf '[fetch]\n\trecurseSubmodules = false\n\twriteCommitGraph = false\n'
  } > "$git_folder/config" || return 1
  bare=$(git --git-dir="$git_folder" rev-parse --is-bare-repository) && [ "$bare" = true ] || return 1
  clone_settings=$(transport_settings) && preview_settings=$(transport_settings --git-dir="$git_folder") || return 1
  if [[ "$clone_settings" != "$preview_settings" ]]; then
    printf 'note: the preview could not apply every git transport setting of this clone, a real update may reach a different address\n' || return 1
  fi
}

# Reads branch_revision and scratch, sets git_folder to a disposable repository.
preview_history() {
  local object_format objects
  git_folder="$scratch/git"
  objects=$(git rev-parse --git-path objects) && objects=$(cd -P "$objects" && pwd -P) &&
    object_format=$(git rev-parse --show-object-format) || return 1
  git init -q --bare --template= --object-format="$object_format" "$git_folder" &&
    printf '%s\n' "$objects" > "$git_folder/objects/info/alternates" &&
    git --git-dir="$git_folder" update-ref refs/heads/installed "$branch_revision" &&
    preview_origin
}

# Reads default_branch and origin URLs, sets git_folder and upstream.
fetch_update() {
  local diagnostics tracking="refs/remotes/origin/$default_branch"
  if [ "$dry_run" = 1 ]; then
    preview_history || return 1
  else
    printf 'Fetching %s\n' "$public_url" || return 1
  fi
  if [ "$update_mode" = exact ]; then
    check_remote_release || return 1
  fi
  diagnostics=$(git --git-dir="$git_folder" fetch --no-tags --prune --no-prune-tags --refmap= \
    --atomic --no-write-fetch-head -- origin "+refs/heads/$default_branch:$tracking" \
    "+refs/tags/*:$tag_namespace/*" 2>&1) ||
    update_git_error "$diagnostics" 'fetch failed'
  upstream=$(git --git-dir="$git_folder" rev-parse --verify "$tracking^{commit}") || return 1
  if [ "$dry_run" = 1 ]; then
    printf 'Fetched %s\n' "$public_url" || return 1
  fi
}

# Reads git_folder, upstream and branch_revision, sets releases, destination, selected_release and past_release.
select_update() {
  local reference name
  local -a history=(git --git-dir="$git_folder")
  "${history[@]}" merge-base --is-ancestor "$branch_revision" "$upstream" ||
    update_error 'cannot fast-forward, save local commits in a development clone and reinstall from a fresh clone'
  releases=$(release_tags "--merged=$upstream" "$tag_namespace/") || return 1
  destination=$upstream
  if [ "$update_mode" = head ]; then
    return 0
  fi
  while IFS= read -r reference; do
    name=${reference##*/}
    [ -n "$name" ] || continue
    if [ "$update_mode" = exact ]; then
      if [ "$name" = "$requested_release" ]; then
        selected_release=$name
        break
      fi
    elif [ -z "$selected_release" ] || higher_release "$name" "$selected_release"; then
      selected_release=$name
    fi
  done <<< "$releases"
  if [ -z "$selected_release" ]; then
    if [ "$update_mode" = exact ]; then
      update_error "$requested_release is not on the default branch, choose another release or run kit update"
    fi
    printf 'No release yet, following the default branch.\n'
    return
  fi
  destination=$("${history[@]}" rev-parse --verify "$tag_namespace/$selected_release^{commit}") || return 1
  if "${history[@]}" merge-base --is-ancestor "$branch_revision" "$destination"; then
    return 0
  elif [ "$?" != 1 ]; then
    return 1
  fi
  "${history[@]}" merge-base --is-ancestor "$destination" "$branch_revision" ||
    update_error 'cannot fast-forward to this release, use a fresh clone'
  if [ "$update_mode" = exact ]; then
    update_error "cannot go backwards to $selected_release, use a fresh clone at that tag for a downgrade"
  fi
  destination=$branch_revision
  past_release=1
}

# Let Git check the real working tree with a disposable index and the fetched objects.
preview_fast_forward() (
  local index_path diagnostics
  [ "$branch_revision" != "$destination" ] || return 0
  index_path=$(git rev-parse --git-path index) && cp "$index_path" "$scratch/index" || return 1
  export GIT_INDEX_FILE="$scratch/index" GIT_OBJECT_DIRECTORY="$git_folder/objects"
  git -c core.splitIndex=false update-index --no-split-index --refresh || return 1
  diagnostics=$(git read-tree -n -m -u --exclude-per-directory=.gitignore "$branch_revision" "$destination" 2>&1) ||
    update_git_error "$diagnostics" 'cannot fast-forward, resolve the Git error and retry'
)

# Reads git_folder, both revisions and their versions, points root at the archive.
preview_update() {
  local range="$branch_revision..$destination" count change path verb
  local target=git folder
  local -a history=(git --git-dir="$git_folder")
  preview_fast_forward || return 1
  printf 'Current %s -> available %s\n' "$current_version" "$destination_version" || return 1
  "${history[@]}" log --oneline --no-color -20 "$range" || return 1
  count=$("${history[@]}" rev-list --count "$range") || return 1
  printf '%s commits\n' "$count" || return 1
  if [ "$count" -gt 20 ]; then
    local noun=commits
    if [ "$count" = 21 ]; then
      noun=commit
    fi
    printf '%s %s not shown\n' "$((count - 20))" "$noun" || return 1
  fi
  "${history[@]}" diff --no-renames --name-status -z "$range" > "$scratch/paths" || return 1
  root="$scratch/available"
  mkdir "$root" && "${history[@]}" archive "$destination" | tar -xf - -C "$root" || return 1
  while IFS= read -r -d '' change && IFS= read -r -d '' path; do
    case "$change" in
      A)
        verb=create
        folder="$kit_root/$path"
        make_folder "${folder%/*}" || return 1
        ;;
      D) verb=remove ;;
      *) verb=update ;;
    esac
    plan_change "$verb" "$kit_root/$path" || return 1
    if [ "$verb" = remove ]; then
      folder=$path
      while [[ "$folder" = */* ]]; do
        folder=${folder%/*}
        if [ -e "$root/$folder" ] || ! empty_folder "$kit_root/$folder"; then
          break
        fi
        plan_change remove "$kit_root/$folder" || return 1
      done
    fi
  done < "$scratch/paths"
}

# Reads destination, remote_url and public_url.
fast_forward() {
  local diagnostics
  diagnostics=$(git merge --ff-only "$destination" 2>&1) ||
    update_git_error "$diagnostics" 'cannot fast-forward, resolve the Git error and retry'
}

# Reads root, sets git_folder, remote_url, default_branch and branch_revision.
check_update_clone() {
  local toplevel changes
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
  cd "$root" || exit 1
  type -P git > /dev/null || update_error 'install Git and add it to PATH'
  toplevel=$(git rev-parse --show-toplevel 2> /dev/null) && [ "$toplevel" = "$root" ] ||
    update_error "$root is not a Git working tree, clone the kit and run its bin/kit"
  changes=$(git --no-optional-locks status --porcelain --untracked-files=no --ignore-submodules=untracked) || exit 1
  if [ -n "$changes" ]; then
    update_error 'uncommitted tracked changes, do not edit the installed copy. Move your edits to a development clone and restore the tracked files'
  fi
  remote_url=$(git remote get-url origin 2> /dev/null) && [ -n "$remote_url" ] ||
    update_error 'no origin remote, run git remote add origin <kit-url> in the kit clone'
  git_folder=$(git rev-parse --absolute-git-dir) || return 1
  check_update_branch
  git check-ref-format "refs/heads/$default_branch" || exit 1
  branch_revision=$(git rev-parse --verify HEAD) || exit 1
}

# Reads remote_url, sets public_url and url_credentials.
split_remote_url() {
  url_credentials=''
  public_url=$remote_url
  if [[ "$public_url" =~ ^([^:]+://)([^/]*@)(.*)$ ]]; then
    url_credentials=${BASH_REMATCH[2]}
    public_url=${BASH_REMATCH[1]}${BASH_REMATCH[3]}
  fi
  public_url=${public_url%%[?#]*}
}

# Reads root and script, replaces the process before install takes its lock.
update_kit() {
  local git_folder remote_url public_url branch_revision upstream default_branch
  local tag_namespace=refs/kit/tags url_credentials
  local releases destination selected_release='' past_release=0 current_version destination_version
  check_update_clone || return 1
  split_remote_url
  fetch_update && select_update || return 1
  current_version=$(revision_version "$branch_revision") || return 1
  if [ "$branch_revision" = "$destination" ]; then
    destination_version=$current_version
  elif [ -n "$selected_release" ]; then
    destination_version=$selected_release
  else
    destination_version=$(revision_version "$destination") || return 1
  fi
  if [ "$past_release" = 1 ]; then
    printf 'Kit is already past %s, keeping the installed revision.\n' "$selected_release" || return 1
  fi
  if [ "$dry_run" = 1 ]; then
    preview_update
    return $?
  fi
  if [ "$branch_revision" = "$destination" ]; then
    if [ "$past_release" = 0 ]; then
      printf 'Kit is already current (%s)\n' "$current_version" || return 1
    fi
  else
    if ! valid_release "$current_version" || ! valid_release "$destination_version"; then
      current_version=$(git rev-parse --short "$branch_revision") &&
        destination_version=$(git rev-parse --short "$destination") || return 1
    fi
    fast_forward || return 1
    printf 'Updated kit %s -> %s\n' "$current_version" "$destination_version" || return 1
  fi
  KIT_UPDATE_PID=$$ exec "$script" install "$@"
}
