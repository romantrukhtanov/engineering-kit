# shellcheck shell=bash
. "$root/tests/vendor-common.bash" || exit 1

project_start='<!-- engineering-kit:project-rules:start -->'
project_end='<!-- engineering-kit:project-rules:end -->'
architecture=docs/architecture.md
api=docs/rules/public-api.md
open_source=docs/rules/open-source.md
base_preset=tooling/oxlint/base.json
web_preset=tooling/oxlint/frontend.json
config=.oxlintrc.json

architecture_source() {
  local folder="$checkout/profiles/base"
  if [ -f "$folder/starter/$architecture" ]; then
    folder+=/starter
  fi
  printf '%s\n' "$folder/$architecture"
}

# Keep one real skill in this fixture to exercise the shared transaction.
profile_case() {
  cp -R "$root/profiles" "$checkout/" && "$profile_test"
}

profile_check() {
  local profile_test=$1
  check profile_case "$2" "${3:-}"
}
