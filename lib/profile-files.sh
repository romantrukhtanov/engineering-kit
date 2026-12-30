# shellcheck shell=bash

source_filename() {
  case "/$1/" in
    */.* | *~/* | *.orig/* | *.bak/* | *.swp/* | *.swo/* | *.tmp/* | *$'\t'* | *$'\n'*) return 1 ;;
  esac
}

# Match source names case-sensitively, including the one intentional dotfile.
profile_filename() {
  [ "$1" != starter/.oxlintrc.json ] || return 0
  source_filename "$1" || return 1
  case "$1" in
    */CLAUDE.md | */CLAUDE.local.md | */AGENTS.md | */AGENTS.override.md) return 1 ;;
    docs/*.md | tooling/*.json | starter/*.md | starter/*.json) return 0 ;;
    *) return 1 ;;
  esac
}

# Read NUL-delimited names before admitting them to newline-delimited lists.
source_files() (
  local checkout=$1 kind=$2 source relative indexed=0
  shift 2
  shopt -u nocasematch
  unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_COMMON_DIR
  cd "$checkout" || exit 1
  if [ -e .git ]; then
    if ! type -P git > /dev/null; then
      printf '%s: git is required to list tracked kit files\n' "$checkout" >&2
      exit 1
    fi
    indexed=1
  fi
  {
    if [ "$indexed" = 1 ]; then
      git ls-files -z -- "$@"
    else
      find "$@" ! -type d -print0
    fi
  } | while IFS= read -r -d '' source; do
    if [ "$kind" = profile ]; then
      relative=${source#profiles/*/}
      case "$relative" in
        docs/* | starter/* | tooling/*)
          if ! profile_filename "$relative"; then
            printf '%s: disallowed profile file\n' "$source" >&2
            exit 1
          fi
          ;;
        AGENTS.section.md) ;;
        *) continue ;;
      esac
    else
      case "$source" in
        skills/*/* | hosts/*/*/*) ;;
        *) continue ;;
      esac
      if ! source_filename "$source"; then
        [ "$indexed" = 1 ] || continue
        printf '%s: disallowed skill file\n' "$source" >&2
        exit 1
      fi
    fi
    if [ -L "$source" ] || [ ! -f "$source" ]; then
      printf '%s: restore the %s and remove links or special files\n' "$source" "$kind" >&2
      exit 1
    fi
    printf '%s\n' "$source" || exit 1
  done
)
