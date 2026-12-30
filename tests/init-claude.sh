#!/usr/bin/env bash
# Opt-in live check. Claude sees a disposable project and the installed profile.
set -euo pipefail
unset CDPATH GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
root=$(cd -P "$(dirname "$0")/.." && pwd -P)
export PATH="$root/bin:$PATH"
workspace=$(mktemp -d "${TMPDIR:-/tmp}/kit-claude.XXXXXXXX")
trap 'rm -rf -- "$workspace"' EXIT
trap 'exit 1' HUP INT TERM
project="$workspace/project"
mkdir "$project"
mkdir "$workspace/home"
HOME="$workspace/home" kit init --profile frontend "$project"
sections=$(HOME="$workspace/home" kit profiles --project "$project")
marker="project-$RANDOM-$RANDOM-$RANDOM"
printf '\nProject verification code: %s\n' "$marker" >> "$project/AGENTS.md"
heading=$(head -n 1 "$root/profiles/frontend/AGENTS.section.md")
cd "$project"
printf '%s\n' 'Sending a disposable project check to Claude Code using your configured account.' >&2
answer=$(claude -p --permission-mode plan --tools Read --add-dir "$root/profiles" -- \
  "The active profile files reported by kit profiles --project are $sections. Follow the project instructions. Return only the project verification code and the exact first Markdown heading (including hashes) of the non-base profile section selected by this project. Use only Read. If unavailable, return NONE.")
if [[ "$answer" != *"$marker"* || -z "$heading" || "$answer" != *"$heading"* ]]; then
  printf '%s\n' 'Claude did not confirm both the project and its global profile.' >&2
  exit 1
fi
printf '%s\n' 'Claude confirmed the project code and profile heading.'
