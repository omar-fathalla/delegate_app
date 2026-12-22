// TAS-541 (TAS-1006): a hold that suspends the delegate closes the session on
// both Auth uids (legacy doc id and dlg_<hash>), and one failure does not skip
// the other or undo the hold.
const test = require("node:test");
const assert = require("node:assert/strict");
const path = require("node:path");
// The console the firebase-functions logger writes its JSON lines to.
const {UNPATCHED_CONSOLE} = require(path.join(path.dirname(require.resolve("firebase-functions/logger")), "common.js"));
const H = require("../lib/holds");
const {applyHoldChange} = require("../lib/holds_apply");
const {stableDelegateAuthUid, delegateAuthUid} = require("../lib/delegate_login_logic");

function fakeDb(data) {
  const writes = [];
  const ref = (path) => ({path, collection: (c) => ({doc: () => ref(`${path}/${c}/auto`)})});
  return {
    writes,
    doc: (path) => ref(path),
    runTransaction: async (fn) => fn({
      get: async () => ({exists: true, data: () => data}),
      update: (r, u) => writes.push({op: "update", path: r.path, u}),
      set: (r, u) => writes.push({op: "set", path: r.path, u}),
    }),
  };
}

const args = (revoke) => ({
  orgId: "o1", companyId: "c1", uid: "d1", op: "add", hold: H.HOLD_ADMIN_SUSPEND,
  actor: "sup", mode: "authoritative", at: "2026-12-15T10:00:00.000Z", revokeRefreshTokens: revoke,
});

test("suspend revokes the legacy uid and the dlg_ uid", async () => {
  const revoked = [];
  const db = fakeDb({status: "active", holds: {}});
  await applyHoldChange(db, args(async (u) => { revoked.push(u); }));
  assert.deepEqual(revoked.sort(), [stableDelegateAuthUid("d1"), delegateAuthUid("d1", "dlg")].sort());
  assert.ok(revoked.some((u) => u.startsWith("dlg_")));
});

test("user-not-found on one uid still revokes the other and keeps the hold", async () => {
  const revoked = [];
  const db = fakeDb({status: "active", holds: {}});
  const plan = await applyHoldChange(db, args(async (u) => {
    if (u === "d1") throw Object.assign(new Error("no user"), {code: "auth/user-not-found"});
    revoked.push(u);
  }));
  assert.equal(plan.ok, true);
  assert.deepEqual(revoked, [delegateAuthUid("d1", "dlg")]);
  assert.ok(db.writes.some((w) => w.op === "update" && w.u.holds && w.u.holds[H.HOLD_ADMIN_SUSPEND]));
});

test("shadow mode revokes nothing", async () => {
  const revoked = [];
  await applyHoldChange(fakeDb({status: "active", holds: {}}),
    {...args(async (u) => { revoked.push(u); }), mode: "shadow"});
  assert.deepEqual(revoked, []);
});

// TAS-1119: a missing account is expected (debug); a real failure is a warning
// that says which account kind and why, never the uid.
async function logsOf(t, revoke) {
  const logs = [];
  for (const method of ["debug", "info", "warn", "error"]) {
    t.mock.method(UNPATCHED_CONSOLE, method, (json) => {
      const {severity, message, ...line} = JSON.parse(json);
      logs.push({level: severity, text: message, line});
    });
  }
  const plan = await applyHoldChange(fakeDb({status: "active", holds: {}}), args(revoke));
  assert.equal(plan.ok, true);
  return logs;
}
const authError = (code) => Object.assign(new Error("failed for uid d1"), {code});

test("no Auth account at all: hold succeeds and nothing is a warning", async (t) => {
  const logs = await logsOf(t, async () => { throw authError("auth/user-not-found"); });
  assert.deepEqual(logs.map((l) => [l.level, l.line]).sort((a, b) => a[1].scheme < b[1].scheme ? -1 : 1), [
    ["DEBUG", {scheme: "dlg", code: "auth/user-not-found"}],
    ["DEBUG", {scheme: "legacy", code: "auth/user-not-found"}],
  ]);
});

test("a real revoke failure warns with scheme and code, without the uid", async (t) => {
  const logs = await logsOf(t, async (u) => {
    if (u.startsWith("dlg_")) throw authError("auth/insufficient-permission");
  });
  assert.equal(logs.length, 1);
  assert.equal(logs[0].level, "WARNING");
  assert.deepEqual(logs[0].line, {scheme: "dlg", code: "auth/insufficient-permission"});
  assert.doesNotMatch(JSON.stringify(logs), /d1|dlg_/);
});

test("an error without a code still warns", async (t) => {
  const logs = await logsOf(t, async () => { throw new Error("network d1"); });
  assert.deepEqual(logs.map((l) => [l.level, l.line.code]), [["WARNING", "unknown"], ["WARNING", "unknown"]]);
});

test("both accounts exist: no log", async (t) => {
  assert.deepEqual(await logsOf(t, async () => {}), []);
});

test("a doc id that starts with dlg_ is still the legacy account", async (t) => {
  const schemes = [];
  t.mock.method(UNPATCHED_CONSOLE, "debug", (json) => { schemes.push(JSON.parse(json).scheme); });
  await applyHoldChange(fakeDb({status: "active", holds: {}}),
    {...args(async () => { throw authError("auth/user-not-found"); }), uid: "dlg_dev_test_1"});
  assert.deepEqual(schemes.sort(), ["dlg", "legacy"]);
});
