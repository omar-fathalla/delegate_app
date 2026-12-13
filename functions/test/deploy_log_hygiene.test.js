/**
 * TAS-39 guard: what the functions deploy uploads, and what the functions log.
 *
 * 1. firebase.json: the `tashil-mobile-notifications` codebase keeps its
 *    predeploy build and its `ignore` list, and every operator script or doc
 *    at the top of functions/ is matched by an ignore pattern, so a new
 *    one-off script cannot ship with the deploy.
 * 2. src/: no console.* / logger.* call passes a value whose name says it is
 *    a token, phone, email, password, national id or IP. Words inside string
 *    literals do not count ("staffPhoneLookup failed" is fine); only the code
 *    that becomes the logged value does (`{phone}`, `${fcmToken}`, `ip`).
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const FUNCTIONS_DIR = path.join(__dirname, "..");
const REPO_DIR = path.join(FUNCTIONS_DIR, "..");
const SRC_DIR = path.join(FUNCTIONS_DIR, "src");

function mobileCodebase() {
  const cfg = JSON.parse(fs.readFileSync(path.join(REPO_DIR, "firebase.json"), "utf8"));
  const list = Array.isArray(cfg.functions) ? cfg.functions : [cfg.functions];
  return list.find((c) => c && c.codebase === "tashil-mobile-notifications");
}

/** Minimal glob for firebase ignore patterns: `**`, `*`, `?`, literal rest. */
function globToRegExp(glob) {
  let re = "";
  for (let i = 0; i < glob.length; i++) {
    const c = glob[i];
    if (c === "*" && glob[i + 1] === "*") {
      re += ".*";
      i++;
      if (glob[i + 1] === "/") i++;
    } else if (c === "*") {
      re += "[^/]*";
    } else if (c === "?") {
      re += "[^/]";
    } else {
      re += c.replace(/[.+^${}()|[\]\\]/g, "\\$&");
    }
  }
  return new RegExp(`^${re}$`);
}

function ignored(relPath, patterns) {
  const base = relPath.split("/").pop();
  return patterns.some((p) => {
    const re = globToRegExp(p);
    // firebase matches a pattern without a slash against any path segment.
    return re.test(relPath) || (!p.includes("/") && re.test(base));
  });
}

test("globToRegExp / ignored behave like the firebase ignore list", () => {
  const p = ["*.md", "find_*.js", "scripts/**", "test/**", "node_modules"];
  assert.equal(ignored("README.md", p), true);
  assert.equal(ignored("scripts/README-x.md", p), true);
  assert.equal(ignored("find_depth.js", p), true);
  assert.equal(ignored("scripts/backfill.js", p), true);
  assert.equal(ignored("test/a.test.js", p), true);
  assert.equal(ignored("node_modules", p), true);
  assert.equal(ignored("lib/index.js", p), false);
  assert.equal(ignored("create_tech_support.js", p), false);
  assert.equal(ignored("package.json", p), false);
});

test("TAS-39/TAS-526: the mobile codebase builds before deploy and ignores non-runtime files", () => {
  const cb = mobileCodebase();
  assert.ok(cb, "firebase.json has the tashil-mobile-notifications codebase");
  assert.equal(cb.source, "functions");
  assert.ok(
    (cb.predeploy || []).some((s) => /run build/.test(s)),
    "predeploy runs the build, so a stale lib/ is never uploaded",
  );
  const ignore = cb.ignore || [];
  for (const p of ["node_modules", "*.md", "*.log", "scripts/**", "test/**", "create_tech_support.js",
    ".runtimeconfig.json", "firebase-debug.log"]) {
    assert.ok(ignore.includes(p), `ignore keeps ${p}`);
  }
});

// Files at the top of functions/ that the deployed code needs, or that are
// tool config the CLI never runs in the cloud.
const RUNTIME_OR_CONFIG = new Set([
  "package.json", "package-lock.json", "tsconfig.json", ".eslintrc.js", ".gitignore",
  // Function env files: the deploy reads them on purpose (params / process.env).
  ".env", ".env.tashil-dev", ".env.practice-firebase-72df1",
]);

test("TAS-39: every script or doc at the top of functions/ is ignored by the deploy", () => {
  const ignore = mobileCodebase().ignore || [];
  const shipped = [];
  for (const entry of fs.readdirSync(FUNCTIONS_DIR, {withFileTypes: true})) {
    if (!entry.isFile()) continue;
    const name = entry.name;
    if (RUNTIME_OR_CONFIG.has(name)) continue;
    if (/\.(js|cjs|mjs|ts|sh|ps1|py|md|log|txt|csv|json)$/i.test(name) && !ignored(name, ignore)) {
      shipped.push(name);
    }
  }
  assert.deepEqual(shipped, [], "add these to the codebase ignore in firebase.json, or delete them");
});

test("TAS-870: backfill report / rollback / review files are ignored, runtime files are not", () => {
  const ignore = mobileCodebase().ignore || [];
  // Default names the backfill scripts write to process.cwd() (functions/
  // when run from there): backfill-delegate-uid.js, backfill-delegate-holds.js,
  // backfill-delegate-source.js, backfill-checkin-denorm.js.
  for (const name of [
    "delegate-uid-report-uid-x.json",
    "delegate-uid-rollback-uid-x.json",
    "delegate-holds-rollback-x.json",
    "delegate-holds-report-x.json",
    "delegate-source-rollback-x.json",
    "delegate-source-report-x.json",
    "delegate-source-rule5-review-x.txt",
    "backfill-report.json",
    // README-delegate-holds-backfill.md passes --rollback ./delegate-holds-rollback.json
    "delegate-holds-rollback.json",
  ]) {
    assert.equal(ignored(name, ignore), true, `${name} must not ship with the deploy`);
  }
  // These must keep shipping: the deploy needs them. Note the report patterns
  // have no slash, so they match a file name in any folder: never give a
  // runtime file a name like x-report.json or x-rollback.json.
  for (const name of [
    "package.json", "package-lock.json", "tsconfig.json", "lib/index.js",
    ".env", ".env.tashil-dev", ".env.practice-firebase-72df1",
  ]) {
    assert.equal(ignored(name, ignore), false, `${name} must ship with the deploy`);
  }
});

test("TAS-39: the one-off find_*.js debug scripts are gone", () => {
  const left = fs.readdirSync(FUNCTIONS_DIR).filter((n) => /^find_.*\.js$/.test(n));
  assert.deepEqual(left, []);
});

// ---- log guard ---------------------------------------------------------

const LOG_CALL = /\b(?:console|logger)\s*\.\s*(?:log|info|warn|error|debug|write)\s*\(/g;

/**
 * Returns the argument source of the call whose "(" is at `open`, with the
 * text of string and template literals blanked (template `${...}` code is
 * kept) and comments removed. Returns null if the parens never close.
 */
function callArgs(src, open) {
  let out = "";
  let depth = 0;
  // Stack of contexts: "code" or "tpl" (inside a template literal).
  const stack = ["code"];
  const braceDepth = [0];
  for (let i = open; i < src.length; i++) {
    const c = src[i];
    const ctx = stack[stack.length - 1];
    if (ctx === "tpl") {
      if (c === "\\") {
        i++;
        continue;
      }
      if (c === "`") {
        stack.pop();
        out += "`";
        continue;
      }
      if (c === "$" && src[i + 1] === "{") {
        stack.push("code");
        braceDepth.push(0);
        out += "${";
        i++;
        continue;
      }
      continue; // literal template text is blanked
    }
    if (c === "/" && src[i + 1] === "/") {
      const nl = src.indexOf("\n", i);
      i = nl === -1 ? src.length : nl;
      continue;
    }
    if (c === "/" && src[i + 1] === "*") {
      const end = src.indexOf("*/", i + 2);
      i = end === -1 ? src.length : end + 1;
      continue;
    }
    if (c === "\"" || c === "'") {
      let j = i + 1;
      while (j < src.length && src[j] !== c) j += src[j] === "\\" ? 2 : 1;
      out += c + c;
      i = j;
      continue;
    }
    if (c === "`") {
      stack.push("tpl");
      out += "`";
      continue;
    }
    if (stack.length > 1) {
      // Inside a template expression.
      if (c === "{") braceDepth[braceDepth.length - 1]++;
      if (c === "}") {
        if (braceDepth[braceDepth.length - 1] === 0) {
          stack.pop();
          braceDepth.pop();
          out += "}";
          continue;
        }
        braceDepth[braceDepth.length - 1]--;
      }
    }
    if (c === "(") depth++;
    if (c === ")") {
      depth--;
      if (depth === 0) return out.slice(1);
    }
    out += c;
  }
  return null;
}

// A logged value must not be named like one of these (case-insensitive
// substring), or be a bare `ip` / a camelCase `...Ip` / `ipAddress`.
const SENSITIVE = /token|phone|mobile|e_?mail|passw|national_?id|secret/i;
const IP_NAME = /^ip$|^ip[A-Z_]|[a-z0-9](Ip|IP)$/;

function sensitiveNames(args) {
  const names = args.match(/[A-Za-z_$][\w$]*/g) || [];
  return names.filter((n) => SENSITIVE.test(n) || IP_NAME.test(n) || /^IP$/.test(n));
}

function listTs(dir) {
  const out = [];
  for (const entry of fs.readdirSync(dir, {withFileTypes: true})) {
    const p = path.join(dir, entry.name);
    if (entry.isDirectory()) out.push(...listTs(p));
    else if (entry.name.endsWith(".ts")) out.push(p);
  }
  return out;
}

function logFindings(src, stats = {scanned: 0, unclosed: 0}) {
  const findings = [];
  LOG_CALL.lastIndex = 0;
  let m;
  while ((m = LOG_CALL.exec(src)) !== null) {
    const open = m.index + m[0].length - 1;
    const args = callArgs(src, open);
    if (args === null) {
      stats.unclosed++;
      continue;
    }
    stats.scanned++;
    const bad = sensitiveNames(args);
    if (bad.length) {
      const line = src.slice(0, m.index).split("\n").length;
      findings.push({line, names: [...new Set(bad)]});
    }
  }
  return findings;
}

test("log guard catches the shapes it is meant to catch", () => {
  const src = [
    "console.log(\"push\", fcmToken);",
    "console.log(`sent to ${user.phoneNumber}`);",
    "functions.logger.info(\"login\", {uid, email: data.email});",
    "logger.warn(\"limited\", {ip});",
    "console.log(\"caller\", callerIp);",
    "console.error(\"lookup\",\n  phone,\n);",
  ].join("\n");
  const found = logFindings(src);
  assert.deepEqual(found.map((f) => f.line), [1, 2, 3, 4, 5, 6]);
});

test("log guard ignores words inside strings and harmless names", () => {
  const src = [
    "console.error(\"staffPhoneLookup failed\");",
    "console.log(`FCM token for ${uid} is dead; pruned=${pruned}`);",
    "functions.logger.info(\"staff_contact_updated\", {uid, field: \"phone\"});",
    "console.log(`Supervisor push: ${recipients.length} tokens`); // phone",
    "logger.warn(\"revokeRefreshTokens failed\", {message: String(e), skip: true});",
    "console.log(\"x\", {relationship, membership});",
  ].join("\n");
  assert.deepEqual(logFindings(src), []);
});

test("TAS-39: no function logs a token, phone, email, password or IP", () => {
  const all = [];
  const stats = {scanned: 0, unclosed: 0};
  for (const file of listTs(SRC_DIR)) {
    for (const f of logFindings(fs.readFileSync(file, "utf8"), stats)) {
      all.push(`${path.relative(FUNCTIONS_DIR, file)}:${f.line} ${f.names.join(",")}`);
    }
  }
  // The parser really read the log calls (170+ on dev when this was added).
  assert.equal(stats.unclosed, 0, "every log call was parsed to its closing paren");
  assert.ok(stats.scanned >= 100, `scanned ${stats.scanned} log calls`);
  assert.deepEqual(all, [], "log the uid or a count instead, never the value itself");
});
