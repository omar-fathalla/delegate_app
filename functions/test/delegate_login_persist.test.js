// TAS-884: a failed delegate_memberships write or a failed stored-claims set
// fails the sign-in closed (internal + reason "unavailable", which the app
// shows as «try again»), instead of handing out a token next to an old list.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const {persistDelegateSession} = require("../lib/delegate_login_persist");

function run(over) {
  const calls = [];
  const logs = [];
  const p = persistDelegateSession({
    delegateId: "seed-fake-d1",
    bytes: 980,
    writeMembership: async () => calls.push("membership"),
    storeClaims: async () => calls.push("claims"),
    log: (message, fields) => logs.push({message, fields}),
    ...over,
  });
  return {p, calls, logs};
}

async function expectUnavailable(p) {
  await assert.rejects(p, (e) => {
    assert.equal(e.code, "internal");
    assert.deepEqual(e.details, {reason: "unavailable"});
    assert.equal(e.message, "Sign-in is temporarily unavailable.");
    return true;
  });
}

test("both writes land: resolves, membership first then claims", async () => {
  const {p, calls, logs} = run({});
  await p;
  assert.deepEqual(calls, ["membership", "claims"]);
  assert.equal(logs.length, 0);
});

test("membership write fails: unavailable, claims not stored, logged without the email/phone", async () => {
  const calls = [];
  const {p, logs} = run({
    writeMembership: async () => {
      throw Object.assign(new Error("deadline exceeded"), {code: 4});
    },
    storeClaims: async () => calls.push("claims"),
  });
  await expectUnavailable(p);
  assert.deepEqual(calls, []);
  assert.equal(logs.length, 1);
  assert.equal(logs[0].message, "delegateLoginV2 membership write failed");
  assert.equal(logs[0].fields.delegateId, "seed-fake-d1");
  assert.equal(logs[0].fields.code, "4");
  assert.equal(logs[0].fields.message, undefined);
  assert.ok(!JSON.stringify(logs).includes("deadline exceeded"));
});

test("stored claims fail (full or trimmed claims alike): unavailable", async () => {
  const {p, calls, logs} = run({
    storeClaims: async () => {
      throw Object.assign(new Error("boom"), {code: "auth/internal-error"});
    },
  });
  await expectUnavailable(p);
  assert.deepEqual(calls, ["membership"]);
  assert.equal(logs[0].message, "delegateLoginV2 claims update failed");
  assert.equal(logs[0].fields.bytes, 980);
  assert.equal(logs[0].fields.code, "auth/internal-error");
  assert.equal(logs[0].fields.message, undefined);
});

test("delegateLoginV2 goes through persistDelegateSession before the token, no swallowed catch left", () => {
  const src = fs.readFileSync(path.join(__dirname, "../src/delegate_login.ts"), "utf8");
  const persist = src.indexOf("await persistDelegateSession(");
  const token = src.indexOf("createCustomToken(");
  assert.ok(persist > 0, "persistDelegateSession is called");
  assert.ok(persist < token, "before the custom token");
  // The old best-effort catches are gone from the login itself.
  assert.ok(!src.includes("membership write failed"));
  assert.ok(!src.includes("claims update failed"));
  // The call is not inside an `if (...)` (e.g. only for trimmed claims):
  // the statement before it ends a block or a statement.
  const before = src.slice(0, persist).replace(/\/\/[^\n]*\n/g, "").trimEnd();
  assert.ok(/[;}]$/.test(before), "persistDelegateSession runs unconditionally");
  assert.ok(!/if \(fitted\.dropped\.length > 0\) \{\s*$/.test(before));
});
