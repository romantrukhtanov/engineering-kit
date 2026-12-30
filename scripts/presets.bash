# shellcheck shell=bash

oxlint_presets() {
  git -C "$1" ls-files -z -- ':(glob)profiles/*/tooling/oxlint/*.json' |
    while IFS= read -r -d '' preset; do
      [[ "$preset" != *$'\n'* && "$preset" != *$'\t'* ]] || exit 1
      printf '%s\n' "$preset" || exit 1
    done
}
