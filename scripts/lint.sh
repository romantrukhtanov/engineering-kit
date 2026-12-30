#!/usr/bin/env bash
set -uo pipefail
unset CDPATH
cd "$(dirname "$0")/.." || exit 1

missing=0
for tool in shellcheck shfmt; do
  if ! type -P "$tool" > /dev/null; then
    printf 'Missing %s. Install with brew install %s or sudo apt-get install %s.\n' "$tool" "$tool" "$tool" >&2
    missing=1
  fi
done
[ "$missing" = 0 ] || exit 1

shfmt_flags=(-ln bash -i 2 -ci -sr)
bash_shebang='^#![[:space:]]*([^[:space:]]*/)?(env[[:space:]]+(-S[[:space:]]+)?)?bash([[:space:]]|$)'
git ls-files -z | (
  shell_files=()
  entry_points=()
  while IFS= read -r -d '' path; do
    if [[ "$path" = lib/* || "$path" = tests/*.bash ]]; then
      shell_files+=("./$path")
    elif [ -f "$path" ] && [ ! -L "$path" ]; then
      IFS= read -r first_line < "$path" || [ -n "$first_line" ] || continue
      if [[ "$first_line" =~ $bash_shebang ]]; then
        shell_files+=("./$path")
        entry_points+=("./$path")
      fi
    fi
  done
  failed=0
  shellcheck -x -S style "${shell_files[@]}" || failed=1
  # Check shared variables together with their callers and all sourced libraries.
  shellcheck --norc -x -a -P .:SCRIPTDIR -i SC2154,SC2034 "${entry_points[@]}" || failed=1
  shfmt -d "${shfmt_flags[@]}" "${shell_files[@]}" || failed=1
  exit "$failed"
) || exit 1
