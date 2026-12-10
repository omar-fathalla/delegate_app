// TAS-29: the login callable is limited per caller IP.
// TAS-682 (user decision 2026-12-01) replaced the single TAS-29 answer: the
// reply now says which field is wrong, but never with a not_found reason,
// and every credential failure also counts on the national-ID lock.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("fs");
const path = require("path");

const src = fs.readFileSync(path.join(__dirname, "../src/delegate_login.ts"), "utf8");

test("delegateLoginV2 never returns a not_found reason", () => {
  assert.doesNotMatch(src, /reason:\s*"not_found"/);
  assert.match(src, /decision\.outcome === "not_found" \|\|\s*decision\.outcome === "wrong_national_id" \|\|\s*decision\.outcome === "wrong_phone"/);
  assert.match(src, /badCredentialsDetails\(decision\.outcome\)/);
});

test("TAS-682: credential failures count on the phone and national-ID locks; success clears both", () => {
  const failure = src.slice(src.indexOf('decision.outcome === "not_found" ||'), src.indexOf('decision.outcome === "profile_missing"'));
  assert.match(failure, /writeFailure\(phoneKey\)/);
  assert.match(failure, /writeFailure\(nidKey\)/);
  // The national-ID lock only replaces a failed answer with rate_limited.
  assert.match(failure, /if \(nidLock\.locked\)[\s\S]*reason: "rate_limited"/);
  assert.ok(src.indexOf("readLock(nidKey)") < src.indexOf("findCandidates(validated.phone"));
  assert.equal((src.match(/clearFailures\(nidKey\)/g) || []).length, (src.match(/clearFailures\(phoneKey\)/g) || []).length);
});

test("delegateLoginV2 checks the caller IP window before handling the login", () => {
  const call = src.indexOf("enforceLoginIpWindow(callerIp(");
  const handle = src.indexOf("return await handleDelegateLogin(data)");
  assert.ok(call >= 0 && handle > call);
});

// TAS-571: every per-IP window goes through callerIp (last hop); a direct
// rawRequest.ip is the spoofable first hop under trust proxy.
test("no function reads rawRequest.ip directly", () => {
  const fs = require("fs");
  const path = require("path");
  const dir = path.join(__dirname, "..", "src");
  const offenders = fs.readdirSync(dir)
    .filter((f) => f.endsWith(".ts"))
    .filter((f) => /rawRequest\??\.ip\b|req\??\.ip\b/.test(fs.readFileSync(path.join(dir, f), "utf8")));
  assert.deepEqual(offenders, []);
});
