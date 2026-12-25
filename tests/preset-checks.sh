#!/usr/bin/env bash
set -uo pipefail
test_folder=$(dirname "$0") || exit 1
. "$test_folder/helpers.bash" || exit 1

run_case() (
  export HOME="$sandbox/home-$case_number"
  mkdir -p "$HOME/tests" && cd "$HOME" && git init -q &&
    cp -R "$root/scripts" "$root/lib" "$root/rules" "$root/skills" "$root/profiles" . &&
    cp -R "$root/tests/presets" tests/ && git add -A || exit 1
  "$1"
)

check_failure() {
  "$BASH" scripts/check.sh > "$log" 2>&1
  [ "$?" = 1 ] && reported "$1"
}

tracked_noise() {
  local source=profiles/base/starter/.envrc
  touch "$source" && git add -f "$source" && check_failure "$source"
}

table_mutations() {
  local base=profiles/base/tooling/oxlint/base.json web=profiles/frontend/tooling/oxlint/frontend.json
  local service=profiles/service/tooling/oxlint/service.json
  local rules=profiles/base/docs/rules/code.md issue
  sed -e 's@"eslint/no-empty": "error"@"eslint/no-empty": "warn"@' \
    -e 's@"eslint/eqeqeq": "error"@"eslint/eqeqeq": "error", "eslint/eqeqeq": "error"@' \
    -e 's@[*][*]/scripts/[*][*]@**/private/**@' "$base" > edited && mv edited "$base" &&
    sed -e 's@"react/jsx-key": "error"@"react/jsx-key": "off"@' \
      -e 's@"jsx-a11y/prefer-tag-over-role": "off"@"jsx-a11y/prefer-tag-over-role": "error"@' \
      -e 's@entry.server.tsx@unrelated.tsx@' "$web" > edited && mv edited "$web" &&
    sed 's@"typescript/consistent-type-imports": "off"@"typescript/consistent-type-imports": "error"@' "$service" > edited &&
    mv edited "$service" &&
    cp "$rules" original && awk '
      /^## In short$/ { print "~~~text"; hidden=1 }
      hidden && /^## / && $0 != "## In short" { print "~~~"; hidden=0 }
      {print}
    ' original > "$rules" &&
    printf '\n<!--\n## NEVER hidden\n-->\n' >> "$rules" &&
    sed '/eslint.no-alert.*test/ {
      i\
~~~~md
      p
      a\
~~~~
      d
    }' "$page" > edited && mv edited "$page" || return 1
  "$BASH" scripts/check.sh > "$log" 2>&1
  [ "$?" = 1 ] || return 1
  for issue in 'duplicate key' 'eslint/no-empty' 'react/jsx-key' 'jsx-a11y/prefer-tag-over-role' \
    "$service: typescript/consistent-type-imports (top level): expected off" \
    'import/no-default-export' 'eslint/no-console' 'table missing eslint/no-alert' 'expected one ## In short'; do
    if ! reported "$issue"; then
      printf 'Missing diagnostic for %s\n' "$issue" >&2
      return 1
    fi
  done
  ! reported 'missing Broken when:'
}

preset_tables() {
  local preset=profiles/library/tooling/oxlint/library.json page=profiles/base/docs/rules/enforced.md
  mkdir -p "${preset%/*}" && printf '%s\n' '{"rules":{"eslint/no-alert":"error"}}' > "$preset" &&
    git add "$preset" && check_failure "Missing preset table: $preset" &&
    printf '\n## Extra\n\n| Check | Why |\n|---|---|\n| \140eslint/no-alert\140 | test |\n' >> "$page" &&
    check_failure 'Unmapped check table' &&
    sed '/^## Extra/a\
<!-- preset: profiles/library/tooling/oxlint/library.json -->
' "$page" > annotated && mv annotated "$page" &&
    check_failure 'Missing fixture pair for eslint/no-alert' &&
    cp "$page" annotated && printf '\n<!-- preset: %s -->\n\n| Check |\n|---|\n| \140eslint/no-alert\140 |\n' "$preset" >> "$page" &&
    check_failure "Duplicate preset table: $preset" &&
    mv annotated "$page" && table_mutations
}

ci_json() {
  cat > "$HOME/no-jq" << 'SH' || return 1
type() {
  [[ ${!#} != jq ]] && builtin type "$@"
}
SH
  CI=true BASH_ENV="$HOME/no-jq" check_failure 'jq is required' &&
    grep -Eq '"packageManager": "pnpm@[0-9]+\.[0-9]+\.[0-9]+"' tests/presets/package.json &&
    grep -Eq '"node": "[0-9]+\.[0-9]+\.[0-9]+"' tests/presets/package.json
}

preset_spellings() {
  local base=profiles/base/tooling/oxlint/base.json page=profiles/base/docs/rules/enforced.md
  local service=profiles/service/tooling/oxlint/service.json issue
  sed -e 's/"error"/"deny"/g' -e 's/"eslint\/no-empty": "deny"/"eslint\/no-empty": 2/' \
    -e 's/"off"/0/g' -e 's/[*][.]test[.]/*.{test,spec}./' \
    -e '/[*][.]spec[.]/d' -e '/{test,spec}/s/",$/"/' "$base" > edited && mv edited "$base" &&
    sed -e 's/switched off for/turned off for/' -e 's/switched off/Switched off/g' "$page" > edited &&
    mv edited "$page" && "$BASH" scripts/check.sh > "$log" 2>&1 || return 1
  sed -e 's/"never"/"as"/' -e 's/"all"/"multi"/' -e 's/"ignoreVoid": false/"ignoreVoid": true/' \
    -e 's/"typeAware": true/"typeAware": false/' -e 's/"eslint\/no-empty": 2/"eslint\/no-empty": 1/' \
    -e '/^  ]$/i\
    ,{"files":["**/*"],"rules":{"typescript/no-explicit-any":2,"eslint/eqeqeq":0}}
' "$base" > edited && mv edited "$base" &&
    sed '$i\
  ,"overrides":[{"files":["**/*"],"rules":{"typescript/consistent-type-imports":"deny"}}]
' "$service" > edited && mv edited "$service" &&
    check_failure 'options.typeAware' || return 1
  for issue in assertionStyle ignoreVoid eslint/curly 'eslint/no-empty (top level): expected error' \
    'typescript/no-explicit-any (**/*)' 'eslint/eqeqeq (**/*)' 'typescript/consistent-type-imports (**/*)'; do
    reported "$issue" || return 1
  done
}

preset_alias() {
  local service=profiles/service/tooling/oxlint/service.json page=profiles/base/docs/rules/enforced.md
  sed 's/"off"/"allow"/' "$service" > edited && mv edited "$service" &&
    sed 's/switched off in/turned off in/' "$page" > edited && mv edited "$page" &&
    grep -Fq 'turned off in' "$page" &&
    "$BASH" scripts/check.sh > "$log" 2>&1
}

preset_default() {
  local base=profiles/base/tooling/oxlint/base.json
  sed '/"eslint\/curly": \[/,/^    ],/c\
    "eslint/curly": "error",
' "$base" > edited && mv edited "$base" && "$BASH" scripts/check.sh > "$log" 2>&1
}

preset_overlap() {
  local base=profiles/base/tooling/oxlint/base.json
  sed '/^  ]$/i\
    ,{"files":["**","**/*.{ts,tsx}"],"rules":{"typescript/no-explicit-any":2}}
' "$base" > edited && mv edited "$base" &&
    check_failure 'typescript/no-explicit-any (**): overrides earlier exception' &&
    reported 'typescript/no-explicit-any (**/*.ts): overrides earlier exception' &&
    reported 'typescript/no-explicit-any (**/*.tsx): overrides earlier exception'
}

preset_typed() {
  local service=profiles/service/tooling/oxlint/service.json
  sed '1a\
  "options": {"typeAware": false},
' "$service" > edited && mv edited "$service" &&
    check_failure "$service: options.typeAware (top level): expected true"
}

preset_warn() {
  local base=profiles/base/tooling/oxlint/base.json
  sed '/^  ]$/i\
    ,{"files":["**/*.js"],"rules":{"eslint/eqeqeq":1}}
' "$base" > edited && mv edited "$base" &&
    check_failure 'eslint/eqeqeq (**/*.js): unexpected level warn'
}

preset_turned_off() {
  local service=profiles/service/tooling/oxlint/service.json page=profiles/base/docs/rules/enforced.md
  sed 's/switched off in/turned off in/' "$page" > edited && mv edited "$page" &&
    sed '$i\
  ,"overrides":[{"files":["**/*.js"],"rules":{"typescript/consistent-type-imports":"error"}}]
' "$service" > edited && mv edited "$service" &&
    check_failure 'typescript/consistent-type-imports (**/*.js): unexpected level error'
}

preset_expansion_limit() {
  local service=profiles/service/tooling/oxlint/service.json
  # The top-level rule and the brace pattern take the first two expansions.
  awk '/^}$/ {
    printf "  ,\"overrides\":[{\"files\":[\"**/*.{"
    for (choice = 1; choice <= 9998; choice++) printf "ts,"
    print "js}\"],\"rules\":{\"eslint/eqeqeq\":2}}]"
  } { print }' "$service" > edited && mv edited "$service" &&
    check_failure 'eslint/eqeqeq (**/*.js): too many glob expansions'
}

check preset_turned_off 'turned off rules reject unexpected error overrides' quick
check preset_expansion_limit 'glob expansion stops at the first pattern above 10000' quick
check preset_alias 'allow agrees with turned off in the service table' quick
check preset_default 'curly defaults to all' quick
check preset_overlap 'broad overrides must preserve earlier test exceptions' quick
check preset_typed 'other presets cannot disable type awareness' quick
check preset_warn 'numeric level one is reported as warn' quick
check preset_spellings 'preset spellings, options and catch-all overrides agree with the tables' quick
check tracked_noise 'tracked junk fails the profile check' quick
check preset_tables 'each preset needs a unique table and fixture pairs' quick
check ci_json 'CI requires jq and exact preset tool versions' quick
[ "$failures" = 0 ]
