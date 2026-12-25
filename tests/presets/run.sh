#!/usr/bin/env bash
set -uo pipefail
unset CDPATH GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE
script_folder=$(dirname "$0") || exit 1
suite=$(cd -P "$script_folder" && pwd -P) || exit 1
sandbox=$(mktemp -d "${TMPDIR:-/tmp}/kit-presets.XXXXXXXX") || exit 1
trap 'rm -rf "$sandbox" || exit 1' EXIT
sandbox=$(cd "$sandbox" && pwd -P) || exit 1
root=$(cd "$suite/../.." && pwd -P) || exit 1
. "$root/scripts/presets.bash" || exit 1
presets=$(oxlint_presets "$root") && [ -n "$presets" ] || exit 1
profiles=$(awk -F/ '{print $2}' <<< "$presets" | sort -u) || exit 1
mkdir "$sandbox/home" && cd "$sandbox" || exit 1
cp "$suite/package.json" "$suite/pnpm-lock.yaml" . || exit 1
expected_node=$(node -p 'require("./package.json").engines.node') || exit 1
installed_node=$(node -p 'process.versions.node') || exit 1
if [ "$installed_node" != "$expected_node" ]; then
  printf 'Preset checks require Node %s, found %s.\n' "$expected_node" "$installed_node" >&2
  exit 1
fi
if ! corepack pnpm install --frozen-lockfile --ignore-scripts > "$sandbox/install.log" 2>&1; then
  if grep -Eiq 'ENOTFOUND|EAI_AGAIN|ECONN|ETIMEDOUT|EHOSTUNREACH|ENET|ERR_SOCKET|FETCH_ERR|fetch failed|network|socket hang up' "$sandbox/install.log"; then
    printf 'Preset dependency installation failed: network unavailable (exit 2).\n' >&2
    exit 2
  fi
  printf 'Preset dependency installation failed. Check Corepack and the pinned pnpm version.\n' >&2
  exit 1
fi

while IFS= read -r profile; do
  repository="$sandbox/$profile"
  workspace="$suite/workspaces/$profile"
  selection=(--profile "$profile")
  # A workspace fixture declares a nested preset alongside the web app.
  if [ -d "$workspace" ]; then
    selection=(--profile frontend --profile "$profile")
  fi
  git init -q "$repository" || exit 1
  HOME="$sandbox/home" "$root/bin/kit" vendor --with-tooling "${selection[@]}" "$repository" || exit 1
  cd "$repository" || exit 1
  if [ -d "$workspace" ]; then
    cp -R "$workspace/apps" . || exit 1
  fi
  cp "$suite/package.json" "$suite/tsconfig.json" "$suite/vitest.d.ts" . &&
    cp -R "$suite/fixtures" . && ln -s "$sandbox/node_modules" node_modules || exit 1
  PATH="$PWD/node_modules/.bin:$PATH" node "$suite/verify.mjs" "$profile" "$presets" || exit 1
done <<< "$profiles"
