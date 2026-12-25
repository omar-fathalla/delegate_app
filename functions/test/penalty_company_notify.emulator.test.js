/**
 * Emulator test (TAS-1138): onPenaltyCreated notifies the company's staff by
 * name once, a retried event adds nothing, and a confidential penalty never
 * reaches them.
 *
 *   npm run test:rules:tas365-penalty-notify
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

test("company staff hear of a new penalty once", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas365"});
  const {onPenaltyCreated} = require("../lib/penalty_notify");
  const db = getFirestore();
  const user = (id, data) => db.doc(`users/tas1138-${id}`).set(
    {organizationUID: "tas1138-o", companyUID: "tas1138-c", ...data});
  await Promise.all([
    user("sup", {role: "supervisor", phoneNumber: "0100"}), user("hr", {role: "hr"}),
    user("maker", {role: "supervisor"}), user("off", {role: "hr", isActive: false}),
    user("chain", {role: "organizationAdmin", companyUID: ""}),
    user("other", {role: "hr", companyUID: "tas1138-c2"}),
  ]);
  const run = async (id, extra = {}) => {
    const ref = db.doc(`penalties/${id}`);
    await ref.set({companyId: "tas1138-c", organizationId: "tas1138-o", createdById: "tas1138-maker",
      title: "تأخير", fineAmount: 50, status: "PENDING_BRANCHES_MARKETING", category: "OTHER", ...extra});
    await onPenaltyCreated.run(await ref.get(),
      {params: {penaltyId: id}, timestamp: new Date().toISOString()});
  };
  const targets = async (id) => (await db.collection("notifications").where("penaltyId", "==", id).get())
    .docs.map((d) => d.id).sort();

  await run("tas1138-p1");
  const expected = ["penalty_tas1138-p1_co_tas1138-hr", "penalty_tas1138-p1_co_tas1138-sup",
    "penalty_tas1138-p1_mgr_tas1138-chain"];
  assert.deepEqual(await targets("tas1138-p1"), expected);
  await run("tas1138-p1");
  assert.deepEqual(await targets("tas1138-p1"), expected);
  const doc = await db.doc("notifications/penalty_tas1138-p1_co_tas1138-sup").get();
  assert.equal(doc.get("delegateUid"), "tas1138-sup");
  assert.equal(doc.get("phoneNumber"), undefined);

  await run("tas1138-p2", {isConfidential: true});
  assert.deepEqual(await targets("tas1138-p2"), ["penalty_tas1138-p2_mgr_tas1138-chain"]);
});
