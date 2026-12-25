# shellcheck shell=bash

valid_release() {
  [[ "$1" =~ ^v(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$ ]]
}

# Compare decimal lengths before digits to avoid shell integer overflow.
higher_release() {
  local candidate=${1#v} incumbent=${2#v} candidate_part incumbent_part
  while [ "$candidate" != "$incumbent" ]; do
    candidate_part=${candidate%%.*}
    incumbent_part=${incumbent%%.*}
    if [ "${#candidate_part}" != "${#incumbent_part}" ]; then
      [ "${#candidate_part}" -gt "${#incumbent_part}" ]
      return $?
    fi
    if [ "$candidate_part" != "$incumbent_part" ]; then
      [[ "$candidate_part" > "$incumbent_part" ]]
      return $?
    fi
    candidate=${candidate#*.}
    incumbent=${incumbent#*.}
  done
  return 1
}

# Keep full refs because a moved tag can point to two different commits.
release_tags() {
  local references reference
  references=$(git --git-dir="$git_folder" for-each-ref --format='%(refname)' "$@") || return 1
  while IFS= read -r reference; do
    if valid_release "${reference#*/tags/}"; then
      printf '%s\n' "$reference" || return 1
    fi
  done <<< "$references"
}

# Reads git_folder and releases, breaks ties by version.
revision_version() {
  local revision=$1 reference name distance closest='' fewest='' short_hash
  local -a history=(git --git-dir="$git_folder")
  while IFS= read -r reference; do
    [ -n "$reference" ] || continue
    name=${reference##*/}
    if "${history[@]}" merge-base --is-ancestor "$reference" "$revision"; then
      distance=$("${history[@]}" rev-list --count "$reference..$revision") || return 1
      if [ -z "$closest" ] || [ "$distance" -lt "$fewest" ] ||
        { [ "$distance" = "$fewest" ] && higher_release "$name" "$closest"; }; then
        closest=$name
        fewest=$distance
      fi
    elif [ "$?" != 1 ]; then
      return 1
    fi
  done <<< "$releases"
  if [ "$fewest" = 0 ]; then
    printf '%s\n' "$closest"
    return
  fi
  short_hash=$("${history[@]}" rev-parse --short "$revision") || return 1
  if [ -z "$closest" ]; then
    printf 'unreleased (%s)\n' "$short_hash"
  else
    printf '%s+%s (%s)\n' "$closest" "$fewest" "$short_hash"
  fi
}

# Reads kit_root, isolates Git from the calling repository.
print_kit_version() (
  local git_folder releases default_tip reference description
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
  export GIT_NO_LAZY_FETCH=1
  cd "$kit_root" || exit 1
  if [ ! -e .git ] || ! git_folder=$(git rev-parse --absolute-git-dir 2> /dev/null); then
    printf 'engineering-kit unknown\n' || exit 1
    exit 0
  fi
  for reference in refs/remotes/origin/HEAD refs/heads/main refs/heads/master HEAD; do
    if default_tip=$(git rev-parse --verify -q "$reference^{commit}"); then
      break
    fi
  done
  if [ -z "$default_tip" ]; then
    printf 'engineering-kit unknown\n' || exit 1
    exit 0
  fi
  releases=$(release_tags "--merged=$default_tip" refs/kit/tags/ refs/tags/) &&
    description=$(revision_version HEAD) || exit 1
  printf 'engineering-kit %s\n' "$description"
)
