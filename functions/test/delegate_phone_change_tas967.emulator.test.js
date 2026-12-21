/**
 * Emulator test (TAS-967): confirmDelegatePhoneChange finishes a change whose
 * number is already on Auth past the 15 min TTL, writes once when two confirms
 * race, and refuses when staff changed the number after the request.
 *
 *   npm run test:e2e:tas967-phone-change
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_AUTH_EMULATOR_HOST;

const ORG = "seed-fake-tas967-org";
const CO = "seed-fake-tas967-co";
const NID = "29001010109671";

test("late confirm, racing confirms and a staff edit", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas967"});
  const {confirmDelegatePhoneChange} = require("../lib/delegate_phone_change");
  const db = getFirestore();
  const auth = getAuth();
  const ts = Timestamp;

  const seed = async (id, oldPhone, newPhone, pendingExtra = {}) => {
    await auth.deleteUser(id).catch(() => undefined);
    await auth.createUser({uid: id, phoneNumber: `+2${newPhone}`});
    const claims = {role: "delegate", delegateId: id, phones: [oldPhone, `+2${oldPhone}`]};
    await auth.setCustomUserClaims(id, claims);
    await db.doc(`organizations/${ORG}/companies/${CO}/delegates/${id}`).set({
      uid: id, organizationUID: ORG, companyUID: CO, nationalityID: NID, phoneNumber: oldPhone, status: "active",
    });
    const now = Date.now();
    await db.doc(`delegate_phone_changes/${id}`).set({
      uid: id, newPhone, status: "pending", probeUid: null, oldPhone,
      createdAt: ts.fromMillis(now - 60 * 60 * 1000), expiresAt: ts.fromMillis(now - 45 * 60 * 1000),
      ...pendingExtra,
    });
    return {auth: {uid: id, token: claims}};
  };
  const audits = async (id) =>
    (await db.collection("delegate_profile_audit_logs").where("authUid", "==", id).get()).size;
  const reason = async (p) => {
    try {
      await p;
      return "ok";
    } catch (e) {
      return e.details?.reason || e.message;
    }
  };

  // 1) Auth already on the new number, 45 min past the TTL: finishes.
  const c1 = await seed("tas967-d1", "01009670001", "01009670002");
  const r1 = await confirmDelegatePhoneChange.run({}, c1);
  assert.equal(r1.phoneNumber, "01009670002");
  const doc1 = await db.doc(`organizations/${ORG}/companies/${CO}/delegates/tas967-d1`).get();
  assert.equal(doc1.get("phoneNumber"), "01009670002");
  assert.equal((await db.doc("delegate_phone_changes/tas967-d1").get()).get("status"), "done");
  assert.deepEqual((await auth.getUser("tas967-d1")).customClaims.phones.includes("01009670002"), true);

  // Old request (no oldPhone) keeps the TTL.
  const c2 = await seed("tas967-d2", "01009670003", "01009670004", {oldPhone: null});
  assert.equal(await reason(confirmDelegatePhoneChange.run({}, c2)), "expired");

  // 2) Two confirms at once: one audit, both answer ok.
  const c3 = await seed("tas967-d3", "01009670005", "01009670006");
  const both = await Promise.all([
    reason(confirmDelegatePhoneChange.run({}, c3)),
    reason(confirmDelegatePhoneChange.run({}, c3)),
  ]);
  assert.ok(both.includes("ok"), JSON.stringify(both));
  assert.equal(await audits("tas967-d3"), 1);

  // 3) Staff moved the number to another one after the request: refused.
  const c4 = await seed("tas967-d4", "01009670007", "01009670008");
  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/tas967-d4`).update({phoneNumber: "01009670009"});
  // The session still finds the copy by its stored phones.
  await auth.setCustomUserClaims("tas967-d4", {...c4.auth.token, phones: ["01009670007", "01009670009"]});
  assert.equal(await reason(confirmDelegatePhoneChange.run({}, c4)), "profile_changed");
  const doc4 = await db.doc(`organizations/${ORG}/companies/${CO}/delegates/tas967-d4`).get();
  assert.equal(doc4.get("phoneNumber"), "01009670009");
});
