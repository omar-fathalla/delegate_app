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

// TAS-580: one penalty per requestId; a changed retry or another writer is a
// conflict; two calls at once write one doc; no requestId keeps the old path.
test("same requestId writes one penalty", {skip: !live}, async () => {
  const admin = require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas424"});
  const {createSupervisorPenalty} = require("../lib/supervisor_penalty");
  const db = admin.firestore();
  const ORG = "tas580-o1";
  const CO = "tas580-c1";
  const co = db.doc(`organizations/${ORG}/companies/${CO}`);
  await co.set({name: "شركة TAS-580"});
  await co.collection("delegates").doc("tas580-d1").set({fullName: "مندوب 580", status: "active", position: "Promoter"});
  for (const uid of ["tas580-boss", "tas580-hr"]) {
    await db.doc(`users/${uid}`).set({role: uid.endsWith("hr") ? "hr" : "supervisor", companyUID: CO,
      organizationUID: ORG, name: uid});
  }
  const body = {organizationUID: ORG, companyUID: CO, targetDelegateId: "tas580-d1",
    title: "تأخير", category: "PROTOCOL_BREACH", fineAmount: 100};
  const call = (b, uid = "tas580-boss") =>
    createSupervisorPenalty.run(b, {auth: {uid, token: {role: uid.endsWith("hr") ? "hr" : "supervisor"}}});
  const count = async () =>
    (await db.collection("penalties").where("targetDelegateId", "==", "tas580-d1").get()).size;

  const requestId = "tas580-req-0001";
  const first = await call({...body, requestId});
  const retry = await call({...body, requestId});
  assert.equal(first.penaltyId, `sp_${requestId}`);
  assert.equal(retry.penaltyId, first.penaltyId);
  assert.equal(retry.already, true);
  assert.equal(await count(), 1);

  // Edited amount, or another supervisor, on the same requestId: refused.
  const conflict = (e) => e.code === "failed-precondition" && e.details?.reason === "request_conflict";
  await assert.rejects(call({...body, requestId, fineAmount: 50}), conflict);
  await assert.rejects(call({...body, requestId}, "tas580-hr"), conflict);
  // A doc a client wrote at that id is not "this request".
  await db.doc("penalties/sp_tas580-req-client").set({...body, status: "PENDING", createdVia: "client"});
  await assert.rejects(call({...body, requestId: "tas580-req-client"}), conflict);

  // Two calls at once: one doc, nobody gets internal.
  const raced = await Promise.all([call({...body, requestId: "tas580-req-race"}),
    call({...body, requestId: "tas580-req-race"})]);
  assert.equal(raced[0].penaltyId, raced[1].penaltyId);
  assert.equal(await count(), 3); // first + the client-written doc + the race

  // Bad requestId refused; no requestId = old random id.
  await assert.rejects(call({...body, requestId: "a/b/c/d"}), (e) => e.code === "invalid-argument");
  const legacy = await call(body);
  assert.ok(!legacy.penaltyId.startsWith("sp_"));
  assert.equal(await count(), 4);
});

// TAS-827: a late-arrival penalty is written with LATE_ARRIVAL, and a retry
// with the same requestId returns the same penalty.
test("LATE_ARRIVAL penalty, retry returns the same doc", {skip: !live}, async () => {
  const admin = require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas424"});
  const {createSupervisorPenalty} = require("../lib/supervisor_penalty");
  const db = admin.firestore();
  const ORG = "tas827-o1";
  const CO = "tas827-c1";
  const co = db.doc(`organizations/${ORG}/companies/${CO}`);
  await co.set({name: "شركة TAS-827"});
  await co.collection("delegates").doc("tas827-d1").set({fullName: "مندوب 827", status: "active", position: "Promoter"});
  await db.doc("users/tas827-boss").set({role: "supervisor", companyUID: CO, organizationUID: ORG, name: "tas827-boss"});
  const body = {organizationUID: ORG, companyUID: CO, targetDelegateId: "tas827-d1",
    title: "تأخير عن الحضور", category: "late_arrival", fineAmount: 75, requestId: "tas827-req-0001"};
  const call = () =>
    createSupervisorPenalty.run(body, {auth: {uid: "tas827-boss", token: {role: "supervisor"}}});

  const first = await call();
  const retry = await call();
  assert.equal(first.penaltyId, "sp_tas827-req-0001");
  assert.equal(retry.penaltyId, first.penaltyId);
  assert.equal(retry.already, true);
  const doc = (await db.doc(`penalties/${first.penaltyId}`).get()).data();
  assert.equal(doc.category, "LATE_ARRIVAL");
  assert.equal(doc.status, "ISSUED");
});
