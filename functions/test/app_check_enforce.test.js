// TAS-1034: App Check enforce on the four public callables, ready behind a
// per-callable flag that is off by default (tashil-dev and production).
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const {spawnSync} = require("child_process");
const {appCheckEnforced, appCheckEnforceKey, APP_CHECK_ENFORCE_ON} = require("../lib/app_check_log");

const CALLABLES = [
  ["delegate_login", "delegateLoginV2", "APP_CHECK_ENFORCE_DELEGATE_LOGIN_V2"],
  ["staff_phone_lookup", "staffPhoneLookup", "APP_CHECK_ENFORCE_STAFF_PHONE_LOOKUP"],
  ["staff_password_email", "requestStaffPasswordReset", "APP_CHECK_ENFORCE_REQUEST_STAFF_PASSWORD_RESET"],
  ["staff_password_email", "completeStaffPasswordSetup", "APP_CHECK_ENFORCE_COMPLETE_STAFF_PASSWORD_SETUP"],
];

test("appCheckEnforceKey: one key per callable name", () => {
  for (const [, fn, key] of CALLABLES) assert.equal(appCheckEnforceKey(fn), key);
  assert.equal(new Set(CALLABLES.map(([, fn]) => appCheckEnforceKey(fn))).size, CALLABLES.length);
  // acronyms split like the words around them
  assert.equal(appCheckEnforceKey("sendOTPCode"), "APP_CHECK_ENFORCE_SEND_OTP_CODE");
  assert.equal(appCheckEnforceKey("getURL"), "APP_CHECK_ENFORCE_GET_URL");
});

test("appCheckEnforced: on only for the exact value \"enforce\"", () => {
  const fn = "staffPhoneLookup";
  const key = appCheckEnforceKey(fn);
  assert.equal(APP_CHECK_ENFORCE_ON, "enforce");
  assert.equal(appCheckEnforced(fn, {}), false);
  for (const v of [undefined, "", "true", "TRUE ", "1", "yes", "on", "Enforce", " enforce", "enforce "]) {
    assert.equal(appCheckEnforced(fn, {[key]: v}), false, JSON.stringify(v));
  }
  assert.equal(appCheckEnforced(fn, {[key]: "enforce"}), true);
  // another callable's key never turns this one on
  assert.equal(appCheckEnforced(fn, {APP_CHECK_ENFORCE_DELEGATE_LOGIN_V2: "enforce"}), false);
});

test("source guard: each of the four passes its own name to appCheckEnforced", () => {
  for (const [file, fn] of CALLABLES) {
    const src = fs.readFileSync(path.join(__dirname, "../src", `${file}.ts`), "utf8");
    const start = src.indexOf(`export const ${fn} = `);
    assert.ok(start >= 0, fn);
    const onCall = src.indexOf(".https.onCall(", start);
    const head = src.slice(start, onCall);
    assert.match(head, new RegExp(`enforceAppCheck: appCheckEnforced\\("${fn}"\\)`), fn);
    assert.doesNotMatch(head, /enforceAppCheck: true/, fn);
  }
});

test("env files: the switch is never in the shared functions/.env, and is off everywhere today", () => {
  const dir = path.join(__dirname, "..");
  const shared = fs.readFileSync(path.join(dir, ".env"), "utf8");
  assert.doesNotMatch(shared, /APP_CHECK_ENFORCE_/, "functions/.env is loaded for every project");
  // User decision 15 Dec 2026 (TAS-1034): off on tashil-dev and production.
  // No key at all (any value, quoted or not), so nothing can slip through a
  // dotenv quoting form. Turning one on is a deliberate change: update this
  // assertion in the same PR.
  for (const f of fs.readdirSync(dir).filter((n) => n.startsWith(".env."))) {
    assert.doesNotMatch(fs.readFileSync(path.join(dir, f), "utf8"), /APP_CHECK_ENFORCE_/, f);
  }
});

// Runs the built callable in a child process with a request that has no
// X-Firebase-AppCheck header. Off: the handler runs (the appCheck monitor line
// is printed). On: the SDK rejects with 401 UNAUTHENTICATED before the handler.
const RUNNER = `
const [mod, fn] = process.argv.slice(1);
const out = (s) => { process.stdout.write(s + "\\n"); process.exit(0); };
const origLog = console.log;
console.log = (...a) => { if (a[0] === "appCheck") out("HANDLER " + JSON.stringify(a[1])); };
const f = require(process.cwd() + "/lib/" + mod)[fn];
const headers = {"content-type": "application/json"};
const req = {method: "POST", headers, header: (n) => headers[n.toLowerCase()], get: (n) => headers[n.toLowerCase()],
  body: {data: {}}, url: "/", originalUrl: "/"};
const res = {statusCode: 200, _h: {}, status(c) { this.statusCode = c; return this; },
  setHeader(k, v) { this._h[k] = v; }, getHeader(k) { return this._h[k]; }, set(k, v) { this._h[k] = v; return this; },
  send(b) { out("RESULT " + this.statusCode + " " + JSON.stringify(b)); }, json(b) { this.send(b); }, end(b) { this.send(b); }, on() {}};
f(req, res);
setTimeout(() => out("TIMEOUT"), 15000);
`;

function runCallable(mod, fn, extraEnv) {
  const env = {GCLOUD_PROJECT: "demo-tas1034", FIREBASE_CONFIG: JSON.stringify({projectId: "demo-tas1034"})};
  for (const [k, v] of Object.entries(process.env)) if (!k.startsWith("APP_CHECK_ENFORCE_")) env[k] = v;
  Object.assign(env, extraEnv);
  const r = spawnSync(process.execPath, ["-e", RUNNER, mod, fn], {cwd: path.join(__dirname, ".."), env, encoding: "utf8", timeout: 30000});
  return (r.stdout || "").trim().split("\n").pop();
}

for (const [mod, fn, key] of CALLABLES) {
  test(`${fn}: flag off, a call without App Check reaches the handler`, () => {
    const line = runCallable(mod, fn, {});
    assert.equal(line, `HANDLER ${JSON.stringify({fn, appCheck: "missing", authed: false})}`);
  });
  test(`${fn}: flag "enforce", a call without App Check is rejected 401 before the handler`, () => {
    const line = runCallable(mod, fn, {[key]: "enforce"});
    assert.equal(line, `RESULT 401 ${JSON.stringify({error: {message: "Unauthenticated", status: "UNAUTHENTICATED"}})}`);
  });
  test(`${fn}: another callable's flag does not turn this one on`, () => {
    const other = CALLABLES.find(([, f]) => f !== fn)[2];
    assert.match(runCallable(mod, fn, {[other]: "enforce"}), /^HANDLER /);
  });
}
