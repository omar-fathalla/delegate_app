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
  await db.doc("users/sup").set({companyUID: "co1"});
  await db.doc("users/other").set({companyUID: "co2"});
  const pending = {status: "pending", actionType: "suspend", requestedBy: "sup", targetDelegateName: "x"};
  const back = {...pending, status: "action_required", rejectionReason: "r", reviewedAt: Timestamp.fromMillis(5)};
  const ids = {orgId: "base", companyId: "co1", requestId: "r1"};

  assert.equal(await notifyFathallaDecision(db, ids, pending, back), true);
  assert.equal(await notifyFathallaDecision(db, ids, pending, back), false, "retry");
  assert.equal(await notifyFathallaDecision(db, ids, back, pending), false, "sent again");
  assert.equal(await notifyFathallaDecision(db, ids, pending,
    {...back, reviewedAt: Timestamp.fromMillis(9)}), true, "sent back a second time");
  assert.equal(await notifyFathallaDecision(db, {...ids, orgId: "chainA"}, pending, back), false);

  for (const requestedBy of ["other", "nobody"]) {
    assert.equal(await notifyFathallaDecision(db, ids, {...pending, requestedBy},
      {...back, requestedBy, reviewedAt: Timestamp.fromMillis(11)}), false, `${requestedBy} is not of the company`);
  }

  const all = await db.collection("notifications").where("requestId", "==", "r1").get();
  assert.deepEqual(all.docs.map((d) => d.id).sort(),
    ["fathalla_req_r1_action_required_5", "fathalla_req_r1_action_required_9"]);
  assert.equal(all.docs[0].data().delegateUid, "sup");

  await db.doc("config/subscriptions").set({freeChainOrgUids: ["base"], baseChainOrgUid: "chainA"});
  assert.equal(await notifyFathallaDecision(db, {...ids, orgId: "chainA", requestId: "r3"}, pending, back), true, "explicit id wins");
  assert.equal(await notifyFathallaDecision(db, {...ids, requestId: "r2"}, pending, back), false);
});

test("an approved delete: the daily link does not bring the copy back", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1191"});
  const {notifyFathallaDecision} = require("../lib/fathalla_request_notify");
  const {reconcileCompanyChainLinks} = require("../lib/company_chain_autolink");
  const db = getFirestore();
  await db.doc("config/subscriptions").set({freeChainOrgUids: ["base", "chainA", "chainB"], baseChainOrgUid: "base"});
  for (const org of ["base", "chainA", "chainB"]) {
    await db.doc(`organizations/${org}`).set({name: org});
    await db.doc(`organizations/${org}/companies/co9`).set({name: "co9"});
  }
  // Approved at the base chain and linked to chainA; the base copy is gone.
  const copy = (org) => db.doc(`organizations/${org}/companies/co9/delegates/d9`);
  await copy("chainA").set({uid: "d9", companyUID: "co9", status: "active", autoLinked: true});
  const plan = (await reconcileCompanyChainLinks(db, "co9", {dryRun: true})).pairsMissing;
  assert.equal(plan, 2, "without the mark the base copy comes back");

  const before = {status: "pending", actionType: "delete", targetDelegateId: "d9"};
  const ids = {orgId: "base", companyId: "co9", requestId: "r9"};
  // No requester: no notification, the mark is still written.
  assert.equal(await notifyFathallaDecision(db, {...ids, orgId: "chainB"}, before, {...before, status: "approved"}), false);
  assert.equal((await copy("chainA").get()).data().baseChainExcluded, undefined, "another chain's request");
  await notifyFathallaDecision(db, ids, before, {...before, status: "approved"});
  assert.equal((await copy("chainA").get()).data().baseChainExcluded, true);

  await reconcileCompanyChainLinks(db, "co9");
  assert.equal((await copy("base").get()).exists, false);
  assert.equal((await copy("chainB").get()).data().baseChainExcluded, true);
});
