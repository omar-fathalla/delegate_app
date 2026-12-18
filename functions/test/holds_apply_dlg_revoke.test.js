// TAS-541 (TAS-1006): a hold that suspends the delegate closes the session on
// both Auth uids (legacy doc id and dlg_<hash>), and one failure does not skip
// the other or undo the hold.
const test = require("node:test");
const assert = require("node:assert/strict");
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
