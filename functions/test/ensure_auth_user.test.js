// TAS-303: delegate claims are stored on the Auth user, also on first login.
const {describe, test} = require("node:test");
const assert = require("node:assert/strict");
const {storeDelegateClaims} = require("../lib/ensure_auth_user");

function fakeAuth({exists = false, raceOnCreate = false} = {}) {
  const calls = [];
  return {
    calls,
    async getUser(uid) { calls.push(["get", uid]); if (!exists) throw {code: "auth/user-not-found"}; return {uid}; },
    async createUser(p) { calls.push(["create", p.uid]); if (raceOnCreate) throw {code: "auth/uid-already-exists"}; exists = true; },
    async setCustomUserClaims(uid, c) { calls.push(["claims", uid, c.role]); },
  };
}

describe("storeDelegateClaims", () => {
  test("first login: creates the user, then stores the claims", async () => {
    const a = fakeAuth();
    assert.equal(await storeDelegateClaims(a, "d1", {role: "delegate"}), "created_and_stored");
    assert.deepEqual(a.calls, [["get", "d1"], ["create", "d1"], ["claims", "d1", "delegate"]]);
  });
  test("existing user: only stores the claims", async () => {
    const a = fakeAuth({exists: true});
    assert.equal(await storeDelegateClaims(a, "d1", {role: "delegate"}), "stored");
    assert.deepEqual(a.calls.map((c) => c[0]), ["get", "claims"]);
  });
  test("a parallel login created it first: still stores the claims", async () => {
    const a = fakeAuth({raceOnCreate: true});
    assert.equal(await storeDelegateClaims(a, "d1", {role: "delegate"}), "stored");
    assert.deepEqual(a.calls.map((c) => c[0]), ["get", "create", "claims"]);
  });
  test("other errors are not swallowed", async () => {
    const a = fakeAuth();
    a.getUser = async () => { throw {code: "auth/internal-error"}; };
    await assert.rejects(storeDelegateClaims(a, "d1", {role: "delegate"}));
  });
});

// TAS-541: the Auth phone moves from the legacy account to the dlg_ account once.
{
  const {moveDelegatePhone} = require("../lib/ensure_auth_user");
  const t = require("node:test");
  const a = require("node:assert/strict");
  const phoneAuth = (users) => ({
    calls: [],
    async getUser(uid) { if (!users[uid]) throw {code: "auth/user-not-found"}; return users[uid]; },
    async updateUser(uid, p) { this.calls.push([uid, p.phoneNumber]); users[uid].phoneNumber = p.phoneNumber; },
  });
  t.test("TAS-541: moves a delegate's linked phone to the new account", async () => {
    const au = phoneAuth({d1: {phoneNumber: "+20101", customClaims: {role: "delegate"}}, dlg_x: {customClaims: {role: "delegate"}}});
    a.equal(await moveDelegatePhone(au, "d1", "dlg_x"), "moved");
    a.deepEqual(au.calls, [["d1", null], ["dlg_x", "+20101"]]);
  });
  t.test("TAS-541: no legacy user, no phone, same uid, or new one already has a phone: nothing", async () => {
    a.equal(await moveDelegatePhone(phoneAuth({dlg_x: {}}), "d1", "dlg_x"), "none");
    a.equal(await moveDelegatePhone(phoneAuth({d1: {customClaims: {role: "delegate"}}, dlg_x: {}}), "d1", "dlg_x"), "none");
    a.equal(await moveDelegatePhone(phoneAuth({}), "d1", "d1"), "none");
    const au = phoneAuth({d1: {phoneNumber: "+1", customClaims: {role: "delegate"}}, dlg_x: {phoneNumber: "+2"}});
    a.equal(await moveDelegatePhone(au, "d1", "dlg_x"), "none");
    a.deepEqual(au.calls, []);
  });
  t.test("TAS-541: a staff legacy account is never touched", async () => {
    const au = phoneAuth({d1: {phoneNumber: "+1", customClaims: {role: "hr"}}, dlg_x: {}});
    a.equal(await moveDelegatePhone(au, "d1", "dlg_x"), "skipped");
    a.deepEqual(au.calls, []);
  });
  t.test("TAS-541: if the new account refuses the phone, it goes back", async () => {
    const users = {d1: {phoneNumber: "+1", customClaims: {role: "delegate"}}, dlg_x: {customClaims: {role: "delegate"}}};
    const au = phoneAuth(users);
    const orig = au.updateUser.bind(au);
    au.updateUser = async (uid, p) => { if (uid === "dlg_x") throw {code: "auth/phone-number-already-exists"}; return orig(uid, p); };
    await a.rejects(moveDelegatePhone(au, "d1", "dlg_x"));
    a.equal(users.d1.phoneNumber, "+1");
  });
}

// TAS-541 (Grok round 2): the phone goes back to the legacy account when an older build signs in.
{
  const {moveDelegatePhone} = require("../lib/ensure_auth_user");
  const t = require("node:test");
  const a = require("node:assert/strict");
  const phoneAuth = (users) => ({
    calls: [],
    async getUser(uid) { if (!users[uid]) throw {code: "auth/user-not-found"}; return users[uid]; },
    async updateUser(uid, p) { this.calls.push([uid, p.phoneNumber]); users[uid].phoneNumber = p.phoneNumber; },
  });
  t.test("TAS-541: dlg_ -> legacy moves the phone back", async () => {
    const users = {d1: {customClaims: {role: "delegate"}}, dlg_x: {phoneNumber: "+20101", customClaims: {role: "delegate"}}};
    const au = phoneAuth(users);
    a.equal(await moveDelegatePhone(au, "dlg_x", "d1"), "moved");
    a.equal(users.d1.phoneNumber, "+20101");
    a.equal(users.dlg_x.phoneNumber, null);
  });
  t.test("TAS-541: a target without delegate claims is never given the phone", async () => {
    for (const target of [{}, {customClaims: {role: "hr"}}]) {
      const au = phoneAuth({d1: {phoneNumber: "+1", customClaims: {role: "delegate"}}, dlg_x: target});
      a.equal(await moveDelegatePhone(au, "d1", "dlg_x"), "skipped");
      a.deepEqual(au.calls, []);
    }
  });
}
