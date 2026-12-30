import assert from "node:assert/strict";
import { copyFileSync, mkdirSync } from "node:fs";
import { resolve } from "node:path";

export async function verifyWorkspace(checkLint, run) {
  const typeImports = "typescript/consistent-type-imports";
  const rootImport = "consistent-type-imports.bad.ts";
  const webImport = "apps/web/" + rootImport;
  const apiImport = "apps/api/" + rootImport;
  for (const file of [rootImport, webImport, apiImport]) {
    copyFileSync("fixtures/" + typeImports + ".bad.ts", file);
  }
  const webHook = "apps/web/rules-of-hooks.bad.ts";
  copyFileSync("fixtures/react/rules-of-hooks.bad.ts", webHook);
  const provider = "apps/api/src/invoice.ts";
  const mistakes = "apps/api/src/checks.bad.ts";
  const ignored = "apps/api/dist/checks.bad.ts";
  mkdirSync("apps/api/dist");
  copyFileSync(mistakes, ignored);

  const baseErrors = ["typescript/no-explicit-any", "typescript/no-floating-promises"];
  const expected = new Map([
    [rootImport, typeImports],
    [webImport, typeImports],
    [webHook, "react/rules-of-hooks"],
    [apiImport, ""],
    [provider, ""],
    ["apps/api/src/main.ts", ""],
    ["apps/api/src/billing.ts", ""],
    [mistakes, baseErrors],
  ]);
  const paths = [rootImport, "apps"];
  checkLint(paths, expected);
  expected.set(webHook, "");
  expected.set(apiImport, typeImports);
  expected.set(provider, typeImports);
  expected.set(ignored, baseErrors);
  checkLint(paths, expected, ".oxlintrc.json");

  const compiler = ["-p", "apps/api", "--pretty", "false"];
  run("tsc", compiler, 0);
  const { invoice } = await import(resolve("apps/api/dist/main.js"));
  assert.equal(invoice.billing.currency, "USD");
  assert.equal(invoice.ledger.balance, 42);
  assert.equal(invoice.region.country, "US");

  const control = "apps/api/without-metadata";
  run("tsc", [...compiler, "--emitDecoratorMetadata", "false", "--outDir", control], 0);
  await assert.rejects(import(resolve(control, "main.js")), /can't resolve dependencies of the InvoiceService .*index \[0\]/);
}
