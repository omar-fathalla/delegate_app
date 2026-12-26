// TAS-1036: revoke old sessions after a phone change, behind a flag.
const {test} = require("node:test");
const assert = require("node:assert/strict");
const {applyPhoneChangeRevokes, parseRevokeOnPhoneChange} = require("../lib/phone_change_revoke");

function deps(claims, failOn = new Set()) {
  const revoked = [];
  return {
    revoked,
    revokeRefreshTokens: async (u) => {
      if (failOn.has(u)) throw new Error("boom");
      revoked.push(u);
    },
    storedClaims: async (u) => (u in claims ? claims[u] : null),
  };
}
const base = {enabled: true, callerUid: "dlg_a", sessionTokenMinted: true, siblingUids: ["d1"]};

test("flag off: nothing is revoked", async () => {
  const d = deps({d1: {role: "delegate"}});
  const r = await applyPhoneChangeRevokes(d, {...base, enabled: false});
  assert.deepEqual(d.revoked, []);
  assert.deepEqual(r, {callerRevoked: false, failures: 0});
});

test("caller revoked only when a session token was minted", async () => {
  const d1 = deps({});
  assert.equal((await applyPhoneChangeRevokes(d1, {...base, siblingUids: []})).callerRevoked, true);
  assert.deepEqual(d1.revoked, ["dlg_a"]);
  const d2 = deps({});
  const r = await applyPhoneChangeRevokes(d2, {...base, sessionTokenMinted: false, siblingUids: []});
  assert.equal(r.callerRevoked, false);
  assert.deepEqual(d2.revoked, []);
});

test("siblings: only delegate accounts, missing users skipped, never the caller", async () => {
  const d = deps({d1: {role: "delegate"}, s1: {role: "admin"}});
  await applyPhoneChangeRevokes(d, {...base, siblingUids: ["d1", "s1", "gone", "dlg_a"]});
  assert.deepEqual(d.revoked, ["dlg_a", "d1"]);
});

test("a failed revoke never throws and is counted", async () => {
  const d = deps({d1: {role: "delegate"}}, new Set(["d1", "dlg_a"]));
  const r = await applyPhoneChangeRevokes(d, base);
  assert.deepEqual(r, {callerRevoked: false, failures: 2});
});

test("flag parsing", () => {
  assert.equal(parseRevokeOnPhoneChange({revokeOnPhoneChange: true}), true);
  assert.equal(parseRevokeOnPhoneChange({revokeOnPhoneChange: "true"}), false);
  assert.equal(parseRevokeOnPhoneChange(null), false);
});
