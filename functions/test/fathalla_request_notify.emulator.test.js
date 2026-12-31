/**
 * Emulator test (TAS-1191): one notification per decision at the base chain,
 * none for the same path in another chain.
 *
 *   npm run test:rules:tas1191-decisions
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

test("one notification per decision, base chain only", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1191"});
  const {notifyFathallaDecision} = require("../lib/fathalla_request_notify");
  const db = getFirestore();
  // Every chain is free on prod: the first one is the base chain.
  await db.doc("config/subscriptions").set({freeChainOrgUids: ["base", "chainA"]});
  const pending = {status: "pending", actionType: "suspend", requestedBy: "sup", targetDelegateName: "x"};
  const back = {...pending, status: "action_required", rejectionReason: "r", reviewedAt: Timestamp.fromMillis(5)};
  const ids = {orgId: "base", companyId: "co1", requestId: "r1"};

  assert.equal(await notifyFathallaDecision(db, ids, pending, back), true);
  assert.equal(await notifyFathallaDecision(db, ids, pending, back), false, "retry");
  assert.equal(await notifyFathallaDecision(db, ids, back, pending), false, "sent again");
  assert.equal(await notifyFathallaDecision(db, ids, pending,
    {...back, reviewedAt: Timestamp.fromMillis(9)}), true, "sent back a second time");
  assert.equal(await notifyFathallaDecision(db, {...ids, orgId: "chainA"}, pending, back), false);

  const all = await db.collection("notifications").where("requestId", "==", "r1").get();
  assert.deepEqual(all.docs.map((d) => d.id).sort(),
    ["fathalla_req_r1_action_required_5", "fathalla_req_r1_action_required_9"]);
  assert.equal(all.docs[0].data().delegateUid, "sup");

  await db.doc("config/subscriptions").set({freeChainOrgUids: ["base"], baseChainOrgUid: "chainA"});
  assert.equal(await notifyFathallaDecision(db, {...ids, orgId: "chainA", requestId: "r3"}, pending, back), true, "explicit id wins");
  assert.equal(await notifyFathallaDecision(db, {...ids, requestId: "r2"}, pending, back), false);
});
