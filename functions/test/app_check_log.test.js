// TAS-573 phase 1: App Check monitor line on the four public callables.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");
const {appCheckLogLine} = require("../lib/app_check_log");

test("appCheckLogLine: verified / missing / authed, nothing else", () => {
  assert.deepEqual(appCheckLogLine("staffPhoneLookup", {app: {appId: "x"}, auth: {uid: "u"}}),
    {fn: "staffPhoneLookup", appCheck: "verified", authed: true});
  assert.deepEqual(appCheckLogLine("delegateLoginV2", {}), {fn: "delegateLoginV2", appCheck: "missing", authed: false});
  assert.deepEqual(appCheckLogLine("x", undefined), {fn: "x", appCheck: "missing", authed: false});
  // no phone, IP, uid or token ever leaks into the line
  const line = appCheckLogLine("staffPhoneLookup", {app: {token: "secret"}, auth: {uid: "u", token: {phone_number: "010"}},
    rawRequest: {headers: {"x-forwarded-for": "198.51.100.9"}}});
  assert.deepEqual(Object.keys(line).sort(), ["appCheck", "authed", "fn"]);
  assert.doesNotMatch(JSON.stringify(line), /secret|010|198\.51|"u"/);
});

test("TAS-1120: a rejected token is invalid, no token is missing, the token is never logged", () => {
  const withHeader = (extra) => ({rawRequest: {headers: {"x-firebase-appcheck": "secret-token"}}, ...extra});
  assert.deepEqual(appCheckLogLine("f", withHeader({})), {fn: "f", appCheck: "invalid", authed: false});
  assert.equal(appCheckLogLine("f", withHeader({app: {appId: "x"}})).appCheck, "verified");
  assert.equal(appCheckLogLine("f", {rawRequest: {headers: {}}}).appCheck, "missing");
  assert.equal(appCheckLogLine("f", {rawRequest: {headers: {"x-firebase-appcheck": ""}}}).appCheck, "missing");
  assert.doesNotMatch(JSON.stringify(appCheckLogLine("f", withHeader({}))), /secret/);
});

test("the four public callables log App Check first thing", () => {
  const read = (f) => fs.readFileSync(path.join(__dirname, "../src", f), "utf8");
  for (const [file, fn] of [["staff_phone_lookup.ts", "staffPhoneLookup"], ["delegate_login.ts", "delegateLoginV2"],
    ["staff_password_email.ts", "requestStaffPasswordReset"], ["staff_password_email.ts", "completeStaffPasswordSetup"]]) {
    const src = read(file);
    const start = src.indexOf(`export const ${fn} = `);
    assert.ok(start >= 0, fn);
    const onCall = src.indexOf(".https.onCall(async (data: unknown, context) => {", start);
    const next = src.indexOf("\n", src.indexOf("\n", onCall) + 1);
    assert.match(src.slice(onCall, next), new RegExp(`logAppCheck\\("${fn}", context\\);`), fn);
  }
});
