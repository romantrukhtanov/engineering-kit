#!/usr/bin/env bash
# Presets: check typeAware, assertionStyle, ignoreVoid and curly. Other rules by level only.
set -uo pipefail

cd "$(dirname "$0")/.." || exit 2

failures=0
fail() {
  printf 'FAIL  %s\n' "$*"
  failures=$((failures + 1))
}
ok() {
  printf 'ok    %s\n' "$*"
}

CORE_RULES=rules/core.md
# The always-loaded rules stay strictly under 2 KiB.
CORE_RULES_LIMIT_BYTES=2048

if [ ! -f "$CORE_RULES" ]; then
  fail "$CORE_RULES is missing"
else
  if ! core_rules_bytes=$(wc -c < "$CORE_RULES" | tr -d ' ') ||
    ! [[ "$core_rules_bytes" =~ ^[0-9]+$ ]]; then
    fail "could not measure $CORE_RULES"
  elif [ "$core_rules_bytes" -ge "$CORE_RULES_LIMIT_BYTES" ]; then
    fail "$CORE_RULES is $core_rules_bytes bytes, must be under $CORE_RULES_LIMIT_BYTES"
  else
    ok "$CORE_RULES is $core_rules_bytes bytes (under $CORE_RULES_LIMIT_BYTES)"
  fi
fi

# git grep exits 0 on a match, 1 on none, above 1 on an error.
forbid() {
  local label=$1
  local pattern=$2
  shift 2
  local matches
  local grep_status
  matches=$(git grep -n -I -E -e "$pattern" -- "$@")
  grep_status=$?
  if [ "$grep_status" -eq 0 ]; then
    fail "$label:"
    printf '%s\n' "$matches"
  elif [ "$grep_status" -eq 1 ]; then
    ok "no $label"
  else
    fail "$label: git grep failed with status $grep_status"
  fi
}

MACHINE_PATH='((^|[^[:alnum:]_.-])(-[[:alpha:]]+)?/(Users|home|root)/|[A-Za-z]:[/\\]Users[/\\])[^/\\[:space:]"'\'']+'
EM_DASH='—'

forbid "machine paths in tracked files" "$MACHINE_PATH" . ':!LICENSE' ':!scripts/check.sh'
forbid "em dashes in tracked files" "$EM_DASH" . ':!scripts/check.sh'

for host_folder in hosts/*; do
  [ -d "$host_folder" ] || continue
  host_name=${host_folder##*/}
  matches=$(git grep -n -I -i -w -F -e "$host_name" -- rules/ skills/ profiles/ bin/ lib/ docs/ README.md CHANGELOG.md)
  grep_status=$?
  case "$grep_status" in
    0)
      fail "move references to $host_name out of the core into $host_folder"
      printf '%s\n' "$matches"
      ;;
    1) ok "no references to $host_name in the core" ;;
    *) fail "host name check: git grep failed with status $grep_status" ;;
  esac
done

SKILLS_DIR=skills
# The agent tools cap a skill description at 1,024 characters.
SKILL_DESCRIPTION_LIMIT=1024
SKILL_LINES_LIMIT=500
SKILL_REFERENCE='^kit-[a-z0-9]+(-[a-z0-9]+)*$'

. ./lib/profile-files.sh || exit 1
tracked_skill_files=$(source_files . skill "$SKILLS_DIR/" hosts/) || exit 1

# Reads tracked_skill_files and SKILLS_DIR.
is_tracked_skill() {
  if grep -Fxq "$SKILLS_DIR/$1/SKILL.md" <<< "$tracked_skill_files"; then
    return 0
  fi
  [[ "$2" = hosts/* ]] && grep -Eq "^hosts/[^/]+/$1/SKILL[.]md$" <<< "$tracked_skill_files"
}

# Prints one field of the leading frontmatter block, surrounding quotes removed.
frontmatter_field() {
  local skill_file=$1
  local field_name=$2
  awk -v field_name="$field_name" '
    { sub(/\r$/, "") }
    NR == 1 && $0 != "---" { exit }
    inline_field && /^[[:space:]]*(#.*)?$/ { next }
    inline_field && /^[[:space:]]/ { exit 1 }
    { inline_field = 0 }
    block_style && /^[[:space:]]*$/ {
      blank_lines = blank_lines "\n"
      next
    }
    block_style && /^[[:space:]]/ {
      if (!block_indent) {
        block_indent = match($0, /[^[:space:]]/) - 1
      }
      content = substr($0, block_indent + 1)
      indented_line = content ~ /^[[:space:]]/
      if (length(field_value) && (block_style == "|" || more_indented || indented_line)) {
        field_value = field_value "\n"
      } else if (length(field_value) && !length(blank_lines)) {
        field_value = field_value " "
      }
      field_value = field_value blank_lines content
      more_indented = indented_line
      blank_lines = ""
      next
    }
    block_style {
      if (length(field_value) && chomping != "-") {
        field_value = field_value "\n"
        if (chomping == "+") {
          field_value = field_value blank_lines
        }
      }
      block_style = ""
    }
    NR > 1 && $0 == "---" {
      printf "%s", field_value
      exit
    }
    NR > 1 && index($0, field_name ":") == 1 {
      field_value = substr($0, length(field_name) + 2)
      sub(/^[[:space:]]+/, "", field_value)
      sub(/[[:space:]]+$/, "", field_value)
      inline_field = 1
      if (field_value ~ /^[|>][+-]?([[:space:]]+#.*)?$/) {
        inline_field = 0
        block_style = substr(field_value, 1, 1)
        chomping = substr(field_value, 2, 1)
        field_value = ""
      } else if (field_value ~ /^".*"$/ || field_value ~ /^\047.*\047$/) {
        field_value = substr(field_value, 2, length(field_value) - 2)
      }
    }
  ' "$skill_file"
}

# Reads tracked_skill_files and skill limits, sets failures.
check_skill_files() {
  local skill_folder
  local skill_name
  local skill_file
  local name_field
  local description_field
  local skill_lines
  local skill_count=0
  local skill_failures=0
  while IFS= read -r skill_folder; do
    skill_name=${skill_folder##*/}
    skill_file="$skill_folder/SKILL.md"
    skill_count=$((skill_count + 1))
    if [ ! -f "$skill_file" ] || ! grep -Fxq "$skill_file" <<< "$tracked_skill_files"; then
      fail "$skill_file is missing or untracked"
      skill_failures=$((skill_failures + 1))
      continue
    fi
    # Keep trailing block newlines through command substitution.
    if ! name_field=$(frontmatter_field "$skill_file" name) ||
      ! description_field=$(frontmatter_field "$skill_file" description && printf .); then
      fail "$skill_file: use one line or a block scalar for each frontmatter field"
      skill_failures=$((skill_failures + 1))
      continue
    fi
    description_field=${description_field%.}
    skill_lines=$(wc -l < "$skill_file" | tr -d ' ')
    if [ "$name_field" != "$skill_name" ]; then
      fail "$skill_file: frontmatter name '$name_field' does not match the folder"
      skill_failures=$((skill_failures + 1))
    fi
    if [[ "$skill_folder" = hosts/* && "$name_field" != kit-host-* ]]; then
      fail "$skill_file: host skill name must start with kit-host-"
      skill_failures=$((skill_failures + 1))
    fi
    if [ -z "$description_field" ]; then
      fail "$skill_file: frontmatter description is missing or empty"
      skill_failures=$((skill_failures + 1))
    elif [ "${#description_field}" -ge "$SKILL_DESCRIPTION_LIMIT" ]; then
      fail "$skill_file: description is ${#description_field} characters, must be under $SKILL_DESCRIPTION_LIMIT"
      skill_failures=$((skill_failures + 1))
    fi
    if ! [[ "$skill_lines" =~ ^[0-9]+$ ]]; then
      fail "could not measure $skill_file"
      skill_failures=$((skill_failures + 1))
    elif [ "$skill_lines" -ge "$SKILL_LINES_LIMIT" ]; then
      fail "$skill_file is $skill_lines lines, must be under $SKILL_LINES_LIMIT"
      skill_failures=$((skill_failures + 1))
    fi
  done < <(awk -F/ '
    $1 == "skills" && NF >= 2 { print $1 "/" $2 }
    $1 == "hosts" && NF >= 4 { print $1 "/" $2 "/" $3 }
  ' <<< "$tracked_skill_files" | sort -u)
  if ! grep -q "^$SKILLS_DIR/" <<< "$tracked_skill_files"; then
    fail "no skill folders in $SKILLS_DIR"
  elif [ "$skill_failures" -eq 0 ]; then
    ok "$skill_count skills have a matching name and a description under $SKILL_DESCRIPTION_LIMIT characters"
  fi
}

# Every kit-<name> mentioned in rules or skills must be a skill folder.
check_skill_references() {
  local references
  local grep_status
  local reference_line
  local referenced_skill
  local broken_count=0
  # Match whole tokens so a partial skill name cannot pass as a reference.
  references=$(git grep -n -I -o -E -e '[[:alnum:]_-]*kit-[[:alnum:]_-]+' -- rules "$SKILLS_DIR" 'hosts/*/*/SKILL.md')
  grep_status=$?
  if [ "$grep_status" -gt 1 ]; then
    fail "skill references: git grep failed with status $grep_status"
    return
  fi
  while IFS= read -r reference_line; do
    referenced_skill=${reference_line##*:}
    [[ "$referenced_skill" = kit-* ]] || continue
    if ! [[ "$referenced_skill" =~ $SKILL_REFERENCE ]] || ! is_tracked_skill "$referenced_skill" "$reference_line"; then
      fail "broken skill reference: $reference_line, use the exact tracked skill name"
      broken_count=$((broken_count + 1))
    fi
  done <<< "$references"
  if [ "$broken_count" -eq 0 ]; then
    ok "every kit-* reference in rules and skills names a skill folder"
  fi
}

# Each nonempty container ends with its last child path, one level deeper.
check_unique_keys() {
  jq --stream -s '
    map(if length == 1 then .[0][:-1] else .[0] end)
    | group_by(.)[] | select(length > 1) | error("duplicate key: \(.[0])")
  ' "$1"
}

# Emit one row per check and file pattern, with an empty pattern for global rules.
profile_json() {
  local file=$1 section=${2:-}
  if [ "$parser" = jq ]; then
    if [ -z "$section" ]; then
      check_unique_keys "$file" || return 1
    fi
    jq -rs --arg section "$section" '
      if length != 1 then error("expected one JSON value")
      elif $section == "rules" then
        .[0].options.typeAware as $typed |
        def checks($pattern):
          (.rules // {}) | to_entries[] |
          (.value | if type == "array" then .[0] else . end) as $level |
          (.value | if type == "array" then .[1] else null end) as $option |
          (if .key == "typescript/consistent-type-assertions" then $option.assertionStyle
           elif .key == "typescript/no-floating-promises" then $option.ignoreVoid
           else $option end) as $setting |
          [.key, $level, $pattern, ($setting | @json), ($typed | @json)] | @tsv;
        .[0] | checks(""), (.overrides[]? |
          if (.files | type) != "array" or (.files | length) == 0 then error("missing override files")
          else .files[] as $pattern |
            if ($pattern | type) == "string" and ($pattern | length) > 0 then checks($pattern)
            else error("invalid override files") end
          end)
      elif $section == "compilerOptions" then
        .[0].compilerOptions | to_entries[] |
          if .value == true then .key
          elif .key != "skipLibCheck" then error(.key + " must be true")
          else empty end
      else empty end
    ' "$file"
  else
    python3 - "$file" "$section" << 'PYTHON'
import json
import sys

def invalid_number(number):
    raise ValueError(number)

def unique_keys(pairs):
    settings = {}
    for name, setting in pairs:
        if name in settings:
            raise ValueError("duplicate key: " + name)
        settings[name] = setting
    return settings

with open(sys.argv[1], encoding="utf-8") as source:
    preset = json.load(source, parse_constant=invalid_number,
                       object_pairs_hook=None if sys.argv[2] else unique_keys)
section = sys.argv[2]
if section == "rules":
    for scope in [preset, *preset.get("overrides", [])]:
        patterns = [""] if scope is preset else scope["files"]
        if not isinstance(patterns, list) or not patterns:
            sys.exit("missing override files")
        for pattern in patterns:
            if not isinstance(pattern, str) or (scope is not preset and not pattern):
                sys.exit("invalid override files")
            for name, setting in scope.get("rules", {}).items():
                level = setting[0] if isinstance(setting, list) else setting
                option = setting[1] if isinstance(setting, list) and len(setting) > 1 else None
                if isinstance(option, dict):
                    if name == "typescript/consistent-type-assertions":
                        option = option.get("assertionStyle")
                    elif name == "typescript/no-floating-promises":
                        option = option.get("ignoreVoid")
                print(name, level, pattern, json.dumps(option),
                      json.dumps(preset.get("options", {}).get("typeAware")), sep="\t")
elif section == "compilerOptions":
    for name, setting in preset[section].items():
        if setting is True:
            print(name)
        elif name != "skipLibCheck":
            sys.exit(name + " must be true")
PYTHON
  fi
}

# Filter Markdown in awk so diagnostics keep their original line numbers.
# shellcheck disable=SC2016
markdown_filter='
  FILENAME != "-" {
    sub(/\r$/, "")
    line = $0
    sub(/^ ? ? ?/, "", line)
    if (fence != "") {
      if (index(line, fence) == 1) {
        sub(/^~+|^`+/, "", line)
        if (line ~ /^[[:blank:]]*$/) {
          fence = ""
        }
      }
      next
    }
    if (!comment && match(line, /^(~~~+|```+)/)) {
      delimiter = substr(line, 1, RLENGTH)
      if (substr(delimiter, 1, 1) == "~" || !index(substr(line, RLENGTH + 1), "`")) {
        fence = delimiter
        next
      }
    }
    if (comment || !/^<!-- preset: [^<>]+ -->$/) {
      visible = ""
      while (comment || index($0, "<!--")) {
        if (!comment) {
          opening = index($0, "<!--")
          visible = visible substr($0, 1, opening - 1)
          $0 = substr($0, opening + 4)
          comment = 1
        }
        closing = index($0, "-->")
        if (!closing) {
          $0 = ""
          break
        }
        comment = 0
        $0 = substr($0, closing + 3)
      }
      $0 = visible $0
    }
  }
'

# A preset comment binds only the following contiguous Markdown table.
preset_tables() {
  awk -F'[|]' "$markdown_filter"'
    FILENAME == "-" {
      if (length) {
        presets[$0] = 1
      }
      next
    }
    /^<!-- preset: .* -->$/ {
      marker = substr($0, 14, length($0) - 17)
      if (!(marker in presets)) {
        print "error\tUnknown preset: " marker
      }
      table = 0
      next
    }
    !/^[[:space:]]*[|]/ {
      table = 0
      if (NF && $0 !~ /^[[:space:]]*$/) {
        marker = ""
      }
      next
    }
    !table {
      table = FNR
      source = marker
      marker = ""
      if (source in presets) {
        if (source in lines) {
          print "error\tDuplicate preset table: " source
        }
        lines[source] = table
      }
    }
    !source && $2 ~ /`[^`]+\/[^`]+`/ {
      print "error\tUnmapped check table at " FILENAME ":" table
      source = "unmapped"
    }
    END {
      for (preset in presets) {
        if (!(preset in lines)) {
          print "error\tMissing preset table: " preset
        }
        print (lines[preset] + 0) "\t" preset
      }
    }
  ' - profiles/base/docs/rules/enforced.md <<< "$1"
}

check_preset() {
  local preset=$1 table=$2 section=${3:-rules} keys
  local enforced=profiles/base/docs/rules/enforced.md
  if ! keys=$(profile_json "$preset" "$section"); then
    fail "$preset: cannot read $section"
    return
  fi
  local names
  names=$(cut -f1 <<< "$keys" | sort -u) || exit 1
  fixture_ids+="$names"$'\n'
  [ "$table" != 0 ] || return 0
  if ! awk -F'[|]' -v table="$table" -v preset="$preset" -v section="$section" "$markdown_filter"'
    FILENAME == "-" {
      if (length) {
        split($0, fields, "\t")
        configured[fields[1]] = 1
        if (section == "rules") {
          if (fields[2] == "deny" || fields[2] == "2") fields[2] = "error"
          if (fields[2] == "1") fields[2] = "warn"
          if (fields[2] == "0" || fields[2] == "allow") {
            fields[2] = "off"
          }
          typed = fields[5]
          expand_pattern(fields[1], fields[3], fields[2], fields[4])
          if (fields[2] == "error" && fields[3] == "") {
            global_error[fields[1]] = 1
          }
        }
      }
      next
    }
    section == "compilerOptions" && /^## / {
      active = ($0 == "## The compiler")
    }
    /^## / { heading = $0; current_table = 0 }
    section == "rules" && FNR == table {
      active = current_table = 1
      web = (heading ~ /in a web app/)
    }
    current_table && /^Test files may use / { test_exceptions = $0 }
    section == "rules" && !/^[[:space:]]*[|]/ { active = 0 }
    active && /^[[:space:]]*[|]/ {
      if (!section_line) {
        section_line = FNR
      }
      column = $2
      while (match(column, /`[^`]+`/)) {
        name = substr(column, RSTART + 1, RLENGTH - 2)
        documented[name] = FNR
        description[name] = $3
        column = substr(column, RSTART + RLENGTH)
      }
    }
    function expand_pattern(name, pattern, level, option, prefix, suffix, count, choices, position) {
      if (++expansions > 10000) {
        mismatch(name, pattern, "too many glob expansions")
        exit 1
      }
      if (match(pattern, /[{][^{}]+,[^{}]+[}]/)) {
        prefix = substr(pattern, 1, RSTART - 1)
        suffix = substr(pattern, RSTART + RLENGTH)
        count = split(substr(pattern, RSTART + 1, RLENGTH - 2), choices, ",")
        for (position = 1; position <= count; position++) {
          expand_pattern(name, prefix choices[position] suffix, level, option)
        }
      } else if (option == "") {
        required[name, pattern] = level
      } else {
        checks[++check_count] = name
        levels[check_count] = level
        patterns[check_count] = pattern
        options[check_count] = option
      }
    }
    function scope(name, pattern, level) {
      expand_pattern(name, pattern, level, "")
      scoped[name] = 1
    }
    function describe(name, text, level, pattern) {
      sub(/([Tt]urned|[Ss]witched) off/, "switched off", text)
      level = (text ~ /switched off/) ? "off" : "error"
      while (match(text, /`[^`]*[*][^`]*`/)) {
        pattern = substr(text, RSTART + 1, RLENGTH - 2)
        scope(name, pattern, level)
        text = substr(text, RSTART + RLENGTH)
      }
      if (text ~ /switched off for the route files and server entry file/) {
        scope(name, "**/routes/**/*.tsx", "off")
        scope(name, "**/root.tsx", "off")
        scope(name, "**/routes.ts", "off")
        scope(name, "**/entry.server.tsx", "off")
      }
      if (!scoped[name]) {
        if (web && (level == "off" || !global_error[name])) {
          scope(name, "**/*.tsx", level)
        } else {
          scope(name, "", level)
        }
      }
      if (text ~ /outside scripts/) {
        scope(name, "**/scripts/**", "off")
      }
      if (text ~ /except in config files/) {
        scope(name, "**/*.config.{ts,mts,js,mjs}", "off")
      }
      if (text ~ /except in a `[.]d[.]ts` file/) {
        scope(name, "**/*.d.ts", "off")
      }
      if (test_exceptions && text ~ /`(any|value!|value as Type)`/) {
        scope(name, "**/*.test.{ts,tsx}", "off")
        scope(name, "**/*.spec.{ts,tsx}", "off")
      }
    }
    function mismatch(name, pattern, level) {
      print preset ": " name " (" (pattern ? pattern : "top level") "): " level
      failed = 1
    }
    function check_levels(ordinal, name, pattern, level, key, parts) {
      if (typed == "false" || (preset == "profiles/base/tooling/oxlint/base.json" && typed != "true")) {
        mismatch("options.typeAware", "", "expected true")
      }
      for (name in documented) {
        describe(name, description[name])
      }
      for (ordinal = 1; ordinal <= check_count; ordinal++) {
        name = checks[ordinal]
        pattern = patterns[ordinal]
        level = levels[ordinal]
        key = name SUBSEP pattern
        if (!(name in documented)) {
          continue
        }
        if (level == "error") {
          if (name == "eslint/curly" && options[ordinal] != "null" && options[ordinal] != "\"all\"") {
            mismatch(name, pattern, "expected all")
          }
          if (name == "typescript/consistent-type-assertions" && options[ordinal] != "\"never\"") {
            mismatch(name, pattern, "expected assertionStyle never")
          }
          if (name == "typescript/no-floating-promises" && options[ordinal] != "false") {
            mismatch(name, pattern, "expected ignoreVoid false")
          }
        }
        if ((pattern == "**" || pattern == "**/*" || pattern ~ /^[*][*]\/[*][.]tsx?$/) && (name SUBSEP "off") in prior && level != "off") {
          mismatch(name, pattern, "overrides earlier exception")
        }
        prior[name, level] = 1
        if (key in required) {
          if (required[key] != level) {
            mismatch(name, pattern, "expected " required[key])
          }
          seen[key] = 1
        } else if (level != "error" || tolower(description[name]) ~ /(switched|turned) off/) {
          mismatch(name, pattern, "unexpected level " level)
        }
      }
      for (key in required) {
        if (!(key in seen)) {
          split(key, parts, SUBSEP)
          mismatch(parts[1], parts[2], "missing " required[key])
        }
      }
    }
    END {
      if (section == "rules") {
        check_levels()
      }
      for (name in documented) {
        if (!(name in configured)) {
          print FILENAME ":" documented[name] ": " name " missing from " preset
          failed = 1
        }
      }
      if (section == "compilerOptions") {
        delete configured["skipLibCheck"]
      }
      for (name in configured) {
        if (!(name in documented)) {
          print FILENAME ":" (section_line + 0) ": table missing " name " from " preset
          failed = 1
        }
      }
      exit failed
    }
  ' - "$enforced" <<< "$keys"; then
    fail "$preset and $enforced disagree"
  fi
}

check_preset_fixtures() {
  local path
  if ! git ls-files -z -- tests/presets/fixtures/ | while IFS= read -r -d '' path; do
    [ -f "$path" ] && [ ! -L "$path" ] || exit 1
    printf '%s\n' "${path#tests/presets/fixtures/}" || exit 1
  done | awk -F/ -v ids="${fixture_ids//$'\n'/ }" '
    BEGIN {
      count = split(ids, names, " ")
      for (ordinal = 1; ordinal <= count; ordinal++) {
        name = names[ordinal]
        configured[index(name, "/") ? name : "compiler/" name] = 1
      }
    }
    {
      split($NF, parts, "[.]")
      name = $1 "/" parts[1]
      if (!(name in configured) || $NF !~ /[.](bad|good)[.](test[.]|spec[.]|config[.]|d[.])?tsx?$/) {
        print "Unexpected preset fixture: " $0
        failed = 1
      }
      files[$0] = 1
      if ($NF ~ /[.]bad[.]/) {
        paired[name] = 1
        twin = $0
        sub(/[.]bad[.]/, ".good.", twin)
        required[twin] = 1
      }
    }
    END {
      for (name in configured) {
        if (!(name in paired)) {
          print "Missing fixture pair for " name
          failed = 1
        }
      }
      for (twin in required) {
        if (!(twin in files)) {
          print "Missing preset fixture: " twin
          failed = 1
        }
      }
      exit failed
    }
  '; then
    fail 'preset checks and tracked fixtures disagree'
  fi
}

check_profile_json() {
  local parser file fixture_ids='' presets tables line
  [ -d profiles ] || return 0
  if type -P jq > /dev/null; then
    parser=jq
  elif [ "${CI:-}" = true ]; then
    fail 'jq is required in CI to check profile JSON and preset tables'
    return
  elif type -P python3 > /dev/null; then
    parser=python3
  else
    printf 'skip  profile JSON and preset tables (need jq or python3)\n'
    return
  fi
  while IFS= read -r file; do
    case "$file" in
      profiles/*/starter/*.json | profiles/*/tooling/*.json)
        if ! profile_json "$file"; then
          fail "$file: invalid JSON"
        fi
        ;;
    esac
  done <<< "$tracked_files"
  . ./scripts/presets.bash || exit 1
  presets=$(oxlint_presets .) && tables=$(preset_tables "$presets") || exit 1
  while IFS=$'\t' read -r line file; do
    if [ "$line" = error ]; then
      fail "$file"
    elif [ -n "$file" ]; then
      check_preset "$file" "$line"
    fi
  done <<< "$tables"
  check_preset profiles/base/tooling/typescript/base.json compiler compilerOptions
  check_preset_fixtures
}

# Resolve section links at the repository root where the block is installed.
check_profiles() {
  local folder section rule_files rule parent_profile
  [ -d profiles ] || return 0
  tracked_files=$(source_files . profile profiles/) || exit 1
  for folder in profiles/*; do
    [[ "$folder" != profiles/.* && "$folder" != *~ ]] || continue
    [ -d "$folder" ] || continue
    if [ -e "$folder/builds-on" ] || [ -L "$folder/builds-on" ]; then
      if [ -L "$folder/builds-on" ] || [ ! -f "$folder/builds-on" ] || ! parent_profile=$(< "$folder/builds-on") ||
        ! [[ "$parent_profile" =~ ^[a-z0-9-]+$ && -f "profiles/$parent_profile/AGENTS.section.md" ]]; then
        fail "$folder/builds-on must name an existing profile"
      fi
    fi
    section="$folder/AGENTS.section.md"
    if [ ! -f "$section" ] || [[ $'\n'"$tracked_files"$'\n' != *$'\n'"$section"$'\n'* ]]; then
      fail "$section is missing or untracked"
    elif ! awk -v folder="$folder" "$markdown_filter"'
      function check_link(link) {
        sub(/^[[:space:]]*</, "", link)
        sub(/>.*/, "", link)
        sub(/[[:space:]]+["\047].*/, "", link)
        if (link ~ /^([[:alpha:]][[:alnum:]+.-]*:|\/|#)/) {
          return
        }
        sub(/[?#].*/, "", link)
        sub(/^[.]\//, "", link)
        if (link !~ /^docs\// || !((folder "/" link) in shipped)) {
          print FILENAME ":" FNR ": file not shipped by this profile: " link
          failed = 1
        }
      }
      NR == FNR { shipped[$0] = 1; next }
      /^[[:space:]]*\[[^]]+\]:[[:space:]]*/ {
        sub(/^[[:space:]]*\[[^]]+\]:[[:space:]]*/, "")
        check_link($0)
      }
      {
        while (match($0, /\]\([^)]*\)/)) {
          destination = substr($0, RSTART + 2, RLENGTH - 3)
          $0 = substr($0, RSTART + RLENGTH)
          check_link(destination)
        }
      }
      END { exit failed }
    ' - "$section" <<< "$tracked_files"; then
      fail "$section has invalid links"
    fi
    rule_files=$(awk -v folder="$folder" 'index($0, folder "/docs/rules/") == 1 && /[.]md$/' <<< "$tracked_files") || exit 1
    if [ -z "$rule_files" ]; then
      fail "$folder has no tracked rule files"
      continue
    fi
    while IFS= read -r rule; do
      if ! awk "$markdown_filter"'
        /^##[[:space:]]/ {
          in_summary = ($0 == "## In short")
          if (in_summary) {
            summaries++
          }
        }
        in_summary && /^- / {
          bullets[++bullet_count] = substr($0, 3)
          bullet_line[bullet_count] = FNR
        }
        /^##[[:space:]]+(MUST|NEVER|PREFER)([[:space:]]|$)/ {
          headings[++heading_count] = substr($0, 4)
          heading_line[heading_count] = FNR
        }
        function check_summary(ordinal) {
          if (FILENAME ~ /\/(README|enforced)[.]md$/) {
            return
          }
          if (!heading_count && summaries) {
            print FILENAME ":1: unexpected ## In short without rule headings"
            failed = 1
          } else if (heading_count && summaries != 1) {
            print FILENAME ":1: expected one ## In short"
            failed = 1
          }
          for (ordinal = 1; ordinal <= bullet_count || ordinal <= heading_count; ordinal++) {
            if (bullets[ordinal] != headings[ordinal] || ordinal > bullet_count || ordinal > heading_count) {
              if (ordinal <= bullet_count) {
                print FILENAME ":" bullet_line[ordinal] ": - " bullets[ordinal]
              }
              if (ordinal <= heading_count) {
                print FILENAME ":" heading_line[ordinal] ": + " headings[ordinal]
              }
              failed = 1
            }
          }
        }
        function check_rule() {
          if (heading && (!broken || !context)) {
            print FILENAME ":" heading ": missing Broken when: or Check context:"
            failed = 1
          }
        }
        /^##[[:space:]]/ {
          check_rule()
          heading = 0
          broken = context = 0
          if (/^##[[:space:]]+(MUST|NEVER)([[:space:]]|$)/) {
            heading = FNR
          }
        }
        /^Broken when:/ { broken = 1 }
        /^Check context:/ { context = 1 }
        END { check_rule(); check_summary(); exit failed }
      ' "$rule"; then
        fail "$rule has invalid rules"
      fi
    done <<< "$rule_files"
  done
  check_profile_json
}

check_profiles
check_skill_files
check_skill_references

if [ "$failures" -gt 0 ]; then
  printf '%s check(s) failed\n' "$failures"
  exit 1
fi
printf 'all checks passed\n'
