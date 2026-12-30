import { spawnSync } from "node:child_process";
import { existsSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { basename, resolve } from "node:path";
import { isDeepStrictEqual } from "node:util";

const files = readdirSync("fixtures", {
  recursive: true,
  withFileTypes: true,
}).filter((entry) => entry.isFile()).map((entry) => entry.parentPath + "/" + entry.name);

function run(command, args, expectedStatus) {
  const execution = spawnSync("node_modules/.bin/" + command, args, { encoding: "utf8" });
  if (execution.error || execution.status !== expectedStatus || execution.stderr) {
    console.error(command, execution.error ?? execution.status, execution.stderr, execution.stdout);
    process.exitCode = 1;
  }
  return execution.stdout;
}

function verify(expected, reported) {
  for (const [file, codes] of expected) {
    const required = Array.isArray(codes) ? codes : [codes].filter(Boolean);
    const actual = reported.get(file) ?? [];
    if (!isDeepStrictEqual(required.toSorted(), actual.toSorted())) {
      console.error(file, "expected", required.join(", ") || "none", "reported", actual.join(", ") || "none");
      process.exitCode = 1;
    }
    reported.delete(file);
  }
  for (const [file, codes] of reported) {
    console.error(file, "expected none, reported", codes.join(", "));
    process.exitCode = 1;
  }
}

function record(reported, file, code) {
  if (!reported.has(file)) {
    reported.set(file, []);
  }
  reported.get(file).push(code);
}

function extensions(folder) {
  const config = JSON.parse(readFileSync(resolve(folder, ".oxlintrc.json"), "utf8"));
  return config.extends.map((path) => resolve(folder, path));
}

const [profile, presets] = process.argv.slice(2);
const workspace = new URL(`./workspaces/${profile}/`, import.meta.url);
const nested = existsSync(workspace);
const rootPresets = extensions(".");
const appPresets = nested ? readdirSync("apps").flatMap((app) => extensions("apps/" + app)) : [];

const checks = new Set();
for (const preset of presets.split("\n")) {
  const owner = preset.split("/")[1];
  if (owner !== "base" && owner !== profile && !(nested && owner === "frontend")) {
    continue;
  }
  const path = preset.replace(/^profiles\/[^/]+\//, "./");
  const inApp = nested && owner !== "base";
  const extensionsForScope = inApp ? appPresets : rootPresets;
  if (!extensionsForScope.includes(resolve(path)) || (inApp && rootPresets.includes(resolve(path)))) {
    throw new Error(profile + " must extend " + path + (inApp ? " inside an app only" : " at the root"));
  }
  const settings = JSON.parse(readFileSync(path, "utf8"));
  for (const scope of [settings, ...(settings.overrides ?? [])]) {
    for (const id of Object.keys(scope.rules ?? {})) {
      checks.add(id);
    }
  }
}

function fixtureId(file) {
  return file.split("/")[1] + "/" + basename(file).split(".")[0];
}

const disabled = "jsx-a11y/prefer-tag-over-role";
function lint(paths, config) {
  const expected = new Map();
  for (const file of paths) {
    const id = fixtureId(file);
    const routeExport = file === "fixtures/import/routes/no-default-export.good.tsx" && profile !== "frontend";
    const bad = routeExport || (file.includes(".bad.") && (config || id !== disabled));
    expected.set(file, bad ? id : "");
  }
  checkLint(paths, expected, config);
}

function checkLint(paths, expected, config) {
  const output = run("oxlint", ["-f", "json", ...(config ? ["-c", config] : []), ...paths], 1);
  const { diagnostics, number_of_files: checked } = JSON.parse(output);
  if (checked !== expected.size) {
    throw new Error("Oxlint checked " + checked + " of " + expected.size + " files");
  }
  const reported = new Map();
  for (const { filename, code, severity } of diagnostics) {
    const id = code.replace(/^(.+)\((.+)\)$/, "$1/$2")
      .replace(/^react-hooks\/(rules-of-hooks|exhaustive-deps)$/, "react/$1");
    record(reported, filename, severity === "error" ? id : severity + " " + id);
  }
  verify(expected, reported);
}

const compilerErrors = {
  strict: "TS2322",
  noUncheckedIndexedAccess: "TS2322",
  noImplicitOverride: "TS4114",
  noFallthroughCasesInSwitch: "TS7029",
  isolatedModules: "TS2748",
  verbatimModuleSyntax: "TS1484",
  skipLibCheck: "TS2304",
};

function compile(control) {
  const expected = new Map();
  for (const [setting, code] of Object.entries(compilerErrors)) {
    const extension = setting === "skipLibCheck" ? ".d.ts" : ".ts";
    const file = "fixtures/compiler/" + setting + ".bad" + extension;
    const skipped = control ? "verbatimModuleSyntax" : "skipLibCheck";
    expected.set(file, setting === skipped ? "" : code);
  }
  // Verbatim syntax implies isolated modules, and declaration errors need library checking.
  const flags = control ? ["--verbatimModuleSyntax", "false", "--skipLibCheck", "false"] : [];
  const output = run("tsc", ["--pretty", "false", ...flags], 2);
  const reported = new Map();
  for (const line of output.trimEnd().split("\n")) {
    if (/^\s/.test(line)) {
      continue;
    }
    const match = line.match(/^(.+)\(\d+,\d+\): error (TS\d+):/);
    if (!match) {
      throw new Error(line);
    }
    record(reported, match[1], match[2]);
  }
  verify(expected, reported);
}

const lintFiles = files.filter((file) => checks.has(fixtureId(file)));
for (const id of checks) {
  if (!lintFiles.some((file) => fixtureId(file) === id && file.includes(".bad."))) {
    throw new Error("Missing fixture pair for " + id);
  }
}
if (nested) {
  const { verifyWorkspace } = await import(new URL("verify.mjs", workspace));
  await verifyWorkspace(checkLint, run);
  if (!process.exitCode) {
    console.log("Preset checks passed for", profile, "workspace");
  }
} else {
  lint(lintFiles);
  if (checks.has(disabled)) {
    writeFileSync("control.json", JSON.stringify({
      plugins: ["jsx-a11y"],
      rules: { [disabled]: "error" },
    }));
    lint(lintFiles.filter((file) => fixtureId(file) === disabled), "control.json");
  }
  compile(false);
  compile(true);
  if (!process.exitCode) {
    console.log("Preset checks passed for", profile, lintFiles.length, "lint fixtures");
  }
}
