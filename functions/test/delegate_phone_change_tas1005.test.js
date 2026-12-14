// TAS-1005: the new number is proved on a probe user (phchg_<uid>).
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {decideProbeToken, probeUidFor, isProbeUid, PHONE_CHANGE_PROBE_CLAIM} =
  require("../lib/delegate_phone_change_logic");
const {ensureDelegatePhone, DelegatePhoneLinkError} = require("../lib/ensure_auth_user");

const created = 1_800_000_000_000;
const pending = {newPhone: "01000000002", createdAtMs: created};
const good = {
  uid: "phchg_d1", owner: "d1", [PHONE_CHANGE_PROBE_CLAIM]: true,
  phone_number: "+201000000002", auth_time: Math.floor(created / 1000) + 20,
  firebase: {sign_in_provider: "phone"},
};
const check = (decoded) => decideProbeToken({decoded, callerUid: "d1", pending});

describe("decideProbeToken", () => {
  test("accepts the caller's probe, phone sign-in, same number, after the request", () => {
    assert.deepEqual(check(good), {ok: true});
  });
  const refused = (label, decoded) => test(label, () => {
    const r = check(decoded);
    assert.equal(r.ok, undefined);
    assert.equal(r.reason, "phone_not_verified");
  });
  refused("no token", null);
  refused("another delegate's probe", {...good, uid: "phchg_d2"});
  refused("owner claim of someone else", {...good, owner: "d2"});
  refused("not a probe user", {...good, [PHONE_CHANGE_PROBE_CLAIM]: undefined});
  refused("a token with a role claim", {...good, role: "delegate"});
  refused("not a phone sign-in", {...good, firebase: {sign_in_provider: "custom"}});
  refused("another number", {...good, phone_number: "+201000000003"});
  refused("signed in before the request", {...good, auth_time: Math.floor(created / 1000) - 1});
  test("the UAE form of the same number counts", () => {
    const r = decideProbeToken({decoded: {...good, phone_number: "+971501234567"}, callerUid: "d1",
      pending: {newPhone: "0501234567", createdAtMs: created}});
    assert.deepEqual(r, {ok: true});
  });
  test("probe uid helpers", () => {
    assert.equal(probeUidFor("d1"), "phchg_d1");
    assert.equal(isProbeUid("phchg_d1"), true);
    assert.equal(isProbeUid("dlg_x"), false);
  });
});

describe("ensureDelegatePhone and probe users (TAS-1005)", () => {
  function auth(holderClaims) {
    const users = new Map([
      ["dlg_1", {uid: "dlg_1", customClaims: {role: "delegate"}}],
      ["phchg_d9", {uid: "phchg_d9", phoneNumber: "+201000000002", customClaims: holderClaims}],
    ]);
    return {
      users,
      async getUser(uid) { const u = users.get(uid); if (!u) throw {code: "auth/user-not-found"}; return u; },
      async getUserByPhoneNumber(p) { const u = [...users.values()].find((x) => x.phoneNumber === p); if (!u) throw {code: "auth/user-not-found"}; return u; },
      async updateUser(uid, {phoneNumber}) {
        const other = [...users.values()].find((x) => x.phoneNumber === phoneNumber && x.uid !== uid);
        if (phoneNumber && other) throw {code: "auth/phone-number-already-exists"};
        users.get(uid).phoneNumber = phoneNumber;
      },
      async deleteUser(uid) { users.delete(uid); },
    };
  }
  test("a probe past its TTL gives the number up", async () => {
    const a = auth({phone_change_probe: true, owner: "d9", expiresAtMs: Date.now() - 1000});
    assert.equal(await ensureDelegatePhone(a, "dlg_1", ["d1"], "+201000000002"), "moved");
    assert.equal(a.users.has("phchg_d9"), false);
    assert.equal(a.users.get("dlg_1").phoneNumber, "+201000000002");
  });
  test("a live probe keeps it", async () => {
    const a = auth({phone_change_probe: true, owner: "d9", expiresAtMs: Date.now() + 60_000});
    await assert.rejects(ensureDelegatePhone(a, "dlg_1", ["d1"], "+201000000002"),
      (e) => e instanceof DelegatePhoneLinkError && e.reason === "phone_linked_elsewhere");
    assert.equal(a.users.has("phchg_d9"), true);
  });
});
