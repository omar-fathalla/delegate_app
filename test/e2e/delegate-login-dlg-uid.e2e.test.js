/**
 * TAS-541 on the emulators (auth + firestore, project demo-tashil-e2e): the
 * dlg_ uid for builds that send uidScheme "dlg", the legacy uid for older
 * builds, the device binding inherited once, the Auth phone moved to the new
 * account, a colliding delegate id refused, and onDelegateLinkDeleted clearing
 * both uids. Real handlers from functions/lib, run in-process. Fake data only.
 */
const {test, before, after} = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("crypto");
const admin = require("../../functions/node_modules/firebase-admin");

const PHONE = "01011113333";
const NID = "29002021234567";
const ID = "e2e-dlg-del";
const DLG = "dlg_" + crypto.createHash("sha256").update(ID).digest("hex");
const PATH = `organizations/o1/companies/c1/delegates/${ID}`;

let fn; let fs; let auth;
before(async () => {
  fn = require("../../functions/lib/index.js");
  fs = admin.firestore(); auth = admin.auth();
  await fs.doc("organizations/o1").set({name: "O1"});
  await fs.doc("organizations/o1/companies/c1").set({name: "C1"});
  await fs.doc(PATH).set({uid: ID, phoneNumber: PHONE, nationalityID: NID, organizationUID: "o1",
    companyUID: "c1", status: "active", fullName: "E2E dlg Delegate"});
});
after(async () => { await Promise.all(admin.apps.map((a) => a && a.delete())); });

async function login(payload) {
  try {
    return {ok: await fn.delegateLoginV2.run(payload, {rawRequest: {ip: "127.0.0.1", headers: {}}})};
  } catch (e) {
    return {err: {code: e.code, reason: e.details && e.details.reason}};
  }
}
const claimsOf = async (uid) => (await auth.getUser(uid)).customClaims || {};
const uidOfToken = (token) => JSON.parse(Buffer.from(token.split(".")[1], "base64url").toString()).uid;

test("legacy build (no uidScheme): uid stays the doc id", async () => {
  const r = await login({phone: PHONE, nationalId: NID, deviceId: "dev-aaaa-0001"});
  assert.ok(r.ok, JSON.stringify(r.err));
  assert.equal(uidOfToken(r.ok.token), ID);
  assert.equal((await fs.doc(`deviceBindings/${ID}`).get()).get("deviceId"), "dev-aaaa-0001");
  // TAS-112: the legacy account has the phone linked.
  await auth.updateUser(ID, {phoneNumber: "+201011113333"});
});

test("dlg build: dlg_ uid, delegateId claim, binding inherited, phone moved", async () => {
  const r = await login({phone: PHONE, nationalId: NID, deviceId: "dev-aaaa-0001", uidScheme: "dlg"});
  assert.ok(r.ok, JSON.stringify(r.err));
  assert.equal(uidOfToken(r.ok.token), DLG);
  assert.equal(DLG.length, 68);
  const c = await claimsOf(DLG);
  assert.equal(c.role, "delegate");
  assert.equal(c.delegateId, ID);
  const b = (await fs.doc(`deviceBindings/${DLG}`).get()).data();
  assert.equal(b.deviceId, "dev-aaaa-0001");
  assert.equal(b.inheritedFromUid, ID);
  assert.ok((await fs.doc(`deviceBindings/${ID}`).get()).exists, "legacy binding kept for rollback");
  assert.equal((await auth.getUser(DLG)).phoneNumber, "+201011113333");
  assert.equal((await auth.getUser(ID)).phoneNumber, undefined);
});

test("dlg build on another phone: mismatch (the inherited binding holds)", async () => {
  const r = await login({phone: PHONE, nationalId: NID, deviceId: "dev-bbbb-0002", uidScheme: "dlg"});
  assert.equal(r.err && r.err.code, "failed-precondition");
});

test("legacy build again after the dlg login still signs in with the doc id", async () => {
  const r = await login({phone: PHONE, nationalId: NID, deviceId: "dev-aaaa-0001"});
  assert.ok(r.ok, JSON.stringify(r.err));
  assert.equal(uidOfToken(r.ok.token), ID);
});

test("a planted doc with the victim's id and another identity: both logins refused", async () => {
  const victim = "e2e-dlg-victim";
  await fs.doc("organizations/o1/companies/c1/delegates/" + victim).set({uid: victim, phoneNumber: "01011114444",
    nationalityID: "29003031234567", organizationUID: "o1", companyUID: "c1", status: "active", fullName: "Victim"});
  await fs.doc("organizations/o1/companies/c2").set({name: "C2"});
  await fs.doc("organizations/o1/companies/c2/delegates/" + victim).set({uid: victim, phoneNumber: "01011115555",
    nationalityID: "29004041234567", organizationUID: "o1", companyUID: "c2", status: "active", fullName: "Planted"});
  const planted = await login({phone: "01011115555", nationalId: "29004041234567", deviceId: "dev-cccc-0003",
    uidScheme: "dlg"});
  assert.equal(planted.err && planted.err.code, "permission-denied");
  assert.ok(!(await fs.doc(`deviceBindings/${victim}`).get()).exists);
  const legacy = await login({phone: "01011115555", nationalId: "29004041234567", deviceId: "dev-cccc-0003"});
  assert.equal(legacy.err && legacy.err.code, "permission-denied");
});

test("the same person in two companies (same id, same national ID) still signs in", async () => {
  const id = "e2e-dlg-two";
  for (const co of ["c1", "c2"]) {
    await fs.doc(`organizations/o1/companies/${co}/delegates/${id}`).set({uid: id, phoneNumber: "01011116666",
      nationalityID: "29005051234567", organizationUID: "o1", companyUID: co, status: "active", fullName: "Two"});
  }
  const r = await login({phone: "01011116666", nationalId: "29005051234567", deviceId: "dev-dddd-0004",
    uidScheme: "dlg"});
  assert.ok(r.ok, JSON.stringify(r.err));
  assert.ok(r.ok.delegateIds.length > 0 && r.ok.delegateIds.every((x) => x === id));
});

test("onDelegateLinkDeleted clears the binding and claims of both uids", async () => {
  const snap = await fs.doc(PATH).get();
  await fs.doc(PATH).delete();
  await fn.onDelegateLinkDeleted.run(snap, {params: {orgId: "o1", companyId: "c1", delegateId: ID}});
  assert.ok(!(await fs.doc(`deviceBindings/${ID}`).get()).exists);
  assert.ok(!(await fs.doc(`deviceBindings/${DLG}`).get()).exists);
  assert.equal((await claimsOf(ID)).role, undefined);
  assert.equal((await claimsOf(DLG)).role, undefined);
});
