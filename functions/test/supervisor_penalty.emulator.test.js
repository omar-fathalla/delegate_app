/**
 * Emulator test (TAS-424): createSupervisorPenalty is for the company
 * supervisor / HR only (user decisions 2026-11-28). A delegate token is
 * refused whatever its position; a staff account of another company or with
 * another role is refused; the company supervisor writes an ISSUED penalty.
 *
 *   npm run test:rules:tas424-penalty
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

test("only the company supervisor / HR records a penalty", {skip: !live}, async () => {
  const admin = require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas424"});
  const {createSupervisorPenalty} = require("../lib/supervisor_penalty");
  const db = admin.firestore();
  const ORG = "tas424-o1";
  const CO = "tas424-c1";
  const co = db.doc(`organizations/${ORG}/companies/${CO}`);
  await co.set({name: "شركة TAS-424"});
  await co.collection("delegates").doc("tas424-d1").set({fullName: "مندوب 1", status: "active", position: "Promoter"});
  await co.collection("delegates").doc("tas424-sup-del").set({fullName: "مندوب بوظيفة مشرف", status: "active", position: "Supervisor"});
  const staff = (uid, role, companyUID = CO, extra = {}) =>
    db.doc(`users/${uid}`).set({role, companyUID, organizationUID: ORG, name: uid, ...extra});
  await staff("tas424-boss", "supervisor");
  await staff("tas424-hr", "hr");
  await staff("tas424-other", "supervisor", "tas424-c2");
  await staff("tas424-mkt", "marketing");
  await staff("tas424-off", "supervisor", CO, {isActive: false});

  const body = {organizationUID: ORG, companyUID: CO, targetDelegateId: "tas424-d1",
    title: "تأخير", category: "PROTOCOL_BREACH", fineAmount: 1};
  const call = (uid, token) => createSupervisorPenalty.run(body, {auth: {uid, token}});
  const refused = async (uid, token, reason) => {
    await assert.rejects(call(uid, token), (e) => e.code === "permission-denied" && e.details?.reason === reason,
      `${uid} should be refused with ${reason}`);
  };

  // There is no supervisor delegate: a delegate token is refused (TAS-424).
  await refused("tas424-sup-del", {role: "delegate", orgId: ORG, companyId: CO, delegateId: "tas424-sup-del"}, "delegate");
  await refused("tas424-other", {role: "supervisor"}, "other_company");
  await refused("tas424-mkt", {role: "marketing"}, "not_company_supervisor");
  await refused("tas424-off", {role: "supervisor"}, "inactive");
  await assert.rejects(createSupervisorPenalty.run(body, {}), (e) => e.code === "unauthenticated");

  const before = (await db.collection("penalties").where("targetDelegateId", "==", "tas424-d1").get()).size;
  const okBoss = await call("tas424-boss", {role: "supervisor"});
  const okHr = await call("tas424-hr", {role: "hr"});
  assert.equal(okBoss.ok, true);
  assert.equal(okHr.ok, true);
  const p = (await db.doc(`penalties/${okBoss.penaltyId}`).get()).data();
  assert.equal(p.status, "ISSUED");
  assert.equal(p.createdById, "tas424-boss");
  assert.equal(p.createdByRole, "company_supervisor");
  assert.equal(p.companyUID, CO);
  assert.equal(p.fineAmount, 1);
  assert.equal((await db.collection("penalties").where("targetDelegateId", "==", "tas424-d1").get()).size, before + 2);
});
