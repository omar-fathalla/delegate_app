// TAS-339: firebase.json deploys firestore.deploy.rules, built from
// firestore.rules by scripts/build_firestore_rules.js (comments and blank
// lines removed to stay under Google's ~6 s rules compile limit). Every other
// rules suite tests firestore.rules, so the deployed file must be the same
// ruleset: current with the source and token-for-token equal.
const {test} = require("node:test");
const assert = require("node:assert");
const fs = require("fs");
const path = require("path");
const {build, tokens, scopeStats, SRC, OUT} = require("../../scripts/build_firestore_rules.js");

const ROOT = path.join(__dirname, "../..");

test("firestore.deploy.rules is the current build of firestore.rules", () => {
  assert.ok(fs.existsSync(OUT), "missing firestore.deploy.rules: run node scripts/build_firestore_rules.js");
  assert.strictEqual(fs.readFileSync(OUT, "utf8"), build(),
    "firestore.deploy.rules is stale: run node scripts/build_firestore_rules.js and commit it");
});

test("the deployed file has exactly the source's tokens (no comment ate code)", () => {
  const a = tokens(fs.readFileSync(SRC, "utf8"));
  const b = tokens(fs.readFileSync(OUT, "utf8"));
  assert.strictEqual(b.length, a.length);
  assert.deepStrictEqual(b, a);
  assert.ok(!/\/\//.test(fs.readFileSync(OUT, "utf8").replace(/'(?:[^'\\\n]|\\.)*'/g, "''")),
    "a // comment survived outside a string");
});

test("firebase.json deploys the built file and checks it before deploy", () => {
  const fb = JSON.parse(fs.readFileSync(path.join(ROOT, "firebase.json"), "utf8"));
  assert.strictEqual(fb.firestore.rules, "firestore.deploy.rules");
  assert.ok((fb.firestore.predeploy || []).some((c) => c.includes("build_firestore_rules.js") && c.includes("--check")));
});

// TAS-542: the compile time is close to Google's ~6 s limit (3.5-4.7 s on
// tashil-dev), so the deployed file may not grow past the recorded budget.
test("the deployed file stays within the token and top-scope budget", () => {
  const budget = JSON.parse(fs.readFileSync(path.join(__dirname, "deploy-rules-budget.json"), "utf8"));
  const s = scopeStats(fs.readFileSync(OUT, "utf8"));
  assert.ok(s.tokens <= budget.tokens,
    `firestore.deploy.rules has ${s.tokens} tokens, budget ${budget.tokens}. Shrink the change, or raise test/rules/deploy-rules-budget.json with "bash scripts/rules_compile_probe.sh --compare" numbers in the PR (TAS-542, AGENTS.md)`);
  assert.ok(s.topScopeFunctions <= budget.topScopeFunctions,
    `${s.topScopeFunctions} functions in the top scope, budget ${budget.topScopeFunctions}: ` +
    "declare a new helper inside the match block that uses it (TAS-542)");
  // Raising either number needs `scripts/rules_compile_probe.sh --compare` numbers
  // in the PR (AGENTS.md, "Firestore Rules Compile Budget").
});

// TAS-542 review: scopeStats parses blocks by hand; on the real file it must
// still find every declared function, so a parser slip shows up at once.
test("scopeStats finds every function declared in the deployed file", () => {
  const out = fs.readFileSync(OUT, "utf8");
  const declared = out.replace(/'(?:[^'\\\n]|\\.)*'/g, "''").match(/(^|[^A-Za-z0-9_])function\s+[A-Za-z_]/g) || [];
  const s = scopeStats(out);
  assert.strictEqual(s.functions, declared.length);
  assert.ok(s.topScopeFunctions > 0 && s.topScopeFunctions < s.functions);
});

test("scopeStats counts top-scope functions, not nested ones or path variables", () => {
  const src = [
    "service cloud.firestore {",
    "  match /databases/{database}/documents {",
    "    function a() { return true; }",
    "    match /x/{id} {",
    "      function b() { return true; }",
    "      match /y/{path=**} { function c() { return true; } }",
    "    }",
    "    function d() { return 'a { b'; }",
    "  }",
    "}",
  ].join("\n");
  assert.deepStrictEqual(scopeStats(src), {tokens: tokens(src).length, functions: 4, topScopeFunctions: 2});
});
