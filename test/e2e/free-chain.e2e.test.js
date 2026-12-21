/**
 * TAS-727: «مجاني (السلسلة الأساسية)» against the Firestore emulator.
 * npm run test:e2e:free-chain. Fake data only.
 *
 * - a company only in the base chain: the free_chain request becomes waived,
 *   is approvable, never priced, and its base-chain copy is never suspended;
 * - a company also in a paid chain: the request is rejected (not_free_chain),
 *   with a notification, and no longer blocks a new request (Grok point 1);
 * - the trigger is idempotent; getCompanySubscriptionTerms scoping;
 * - a company that joins a paid chain later is no longer free (Grok point 6).
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {getFirestore} = require("../../functions/node_modules/firebase-admin/lib/firestore");

let fc;
let jobs;
let appr;
let dup;
let db;
const del = (org, co, uid) => `organizations/${org}/companies/${co}/delegates/${uid}`;
const FEB_2027 = new Date("2027-02-10T10:00:00.000Z");

async function seedRequest(rid, co, over = {}) {
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "new_delegate", paymentMethod: "free_chain", paymentStatus: "pending",
    supervisorUid: `sup-${co}`, createdBy: `sup-${co}`, companyUID: co, companyName: `Fake ${co}`,
    organizationUID: "base", organizationName: "Base Chain", organizationUIDs: ["base"],
    fullName: `Fake ${rid}`, nationalId: `2900101${rid.length}000073`, periodCode: "2027_H1",
    orgCompanyCheck: "ok", createdAt: "2027-02-10T08:00:00.000Z", ...over,
  });
  await db.doc(del("base", co, rid)).set({
    uid: rid, status: "pending", companyUID: co, organizationUID: "base", fullName: `Fake ${rid}`,
    subscription: {registrationRequestId: rid, periodCode: "2027_H1", paymentStatus: "pending",
      paymentMethod: "free_chain"},
  });
}

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  fc = require("../../functions/lib/free_chain.js");
  jobs = require("../../functions/lib/subscription_jobs.js");
  appr = require("../../functions/lib/approve_delegate_documents_logic.js");
  dup = require("../../functions/lib/check_delegate_duplicate_logic.js");
  db = getFirestore();
  await db.doc("config/subscriptions").set({freeChainOrgUids: ["base"]});
  await db.doc("organizations/base").set({name: "Base Chain"});
  await db.doc("organizations/paid1").set({name: "Paid Chain"});
  // cFree: base chain only. cPaid: base + a paid chain.
  await db.doc("organizations/base/companies/cFree").set({name: "Fake cFree"});
  await db.doc("organizations/base/companies/cPaid").set({name: "Fake cPaid"});
  await db.doc("organizations/paid1/companies/cPaid").set({name: "Fake cPaid"});
  for (const co of ["cFree", "cPaid", "cNew"]) {
    await db.doc(`users/sup-${co}`).set({role: "supervisor", companyUID: co, organizationUID: "paid1"});
  }
});

test("base-chain-only company: waived, approvable, never priced", async () => {
  await seedRequest("fc-free1", "cFree");
  assert.equal(await fc.verifyFreeChain(db, "fc-free1"), "waived");
  const req = (await db.doc("delegate_requests/fc-free1").get()).data();
  assert.equal(req.paymentStatus, "waived");
  assert.equal(req.waivedReason, "free_chain");
  assert.equal(req.status, "pending");
  assert.deepEqual(appr.checkRequestState("fc-free1", req), {ok: true});
  await assert.rejects(jobs.quoteSubscriptionRequest(db, "fc-free1", FEB_2027), /not_payable/);
  await assert.rejects(jobs.computeQuote(db, "fc-free1", FEB_2027), /not_payable/);
  // A retry (the trigger runs again) changes nothing.
  assert.equal(await fc.verifyFreeChain(db, "fc-free1"), "skipped");
});

test("an approved base-chain copy is never suspended at the period end", async () => {
  await db.doc("delegate_requests/fc-free1").update({status: "approved"});
  await db.doc(del("base", "cFree", "fc-free1")).update({status: "active"});
  const res = await jobs.runSubscriptionSuspension(db, new Date("2027-07-20T10:00:00.000Z"));
  assert.ok(res.skippedFreeChainDocs >= 1, JSON.stringify(res));
  const d = (await db.doc(del("base", "cFree", "fc-free1")).get()).data();
  assert.equal(d.status, "active");
  assert.equal((d.holds || {}).subscription_expired, undefined);
});

test("company also in a paid chain: rejected with a notification, no longer blocks a new request", async () => {
  await seedRequest("fc-paid1", "cPaid");
  assert.equal(await fc.verifyFreeChain(db, "fc-paid1"), "rejected");
  const req = (await db.doc("delegate_requests/fc-paid1").get()).data();
  assert.equal(req.status, "rejected");
  assert.equal(req.statusReason, "not_free_chain");
  assert.match(req.rejectionReason, /سلسلة مدفوعة/);
  assert.equal(req.paymentStatus, "pending");
  assert.equal(dup.isOpenRequestStatus(req.status), false);
  assert.equal((await db.doc(del("base", "cPaid", "fc-paid1")).get()).get("status"), "rejected");
  const note = await db.doc("notifications/free_chain_rejected_fc-paid1").get();
  assert.equal(note.get("delegateUid"), "sup-cPaid");
  assert.equal(note.get("type"), "subscription_rejected");
  assert.equal(await fc.verifyFreeChain(db, "fc-paid1"), "skipped");
});

test("a request on a paid chain itself, or a renewal, is not free", async () => {
  await seedRequest("fc-free2", "cFree", {organizationUID: "paid1", organizationUIDs: ["paid1"]});
  assert.equal(await fc.verifyFreeChain(db, "fc-free2"), "rejected");
  await seedRequest("fc-ren1", "cFree", {requestType: "renewal", coveredDelegateUids: ["fc-free1"]});
  assert.equal(await fc.verifyFreeChain(db, "fc-ren1"), "rejected");
  // Other methods are left alone.
  await seedRequest("fc-pm1", "cFree", {paymentMethod: "paymob"});
  assert.equal(await fc.verifyFreeChain(db, "fc-pm1"), "skipped");
});

test("getCompanySubscriptionTerms: scoped to the caller's company; a new company is base-only", async () => {
  assert.deepEqual(await fc.companySubscriptionTerms(db, "sup-cFree", false, "cFree"), {freeChainOnly: true});
  assert.deepEqual(await fc.companySubscriptionTerms(db, "sup-cPaid", false, "cPaid"), {freeChainOnly: false});
  assert.deepEqual(await fc.companySubscriptionTerms(db, "sup-cNew", false, "cNew"), {freeChainOnly: true});
  assert.deepEqual(await fc.companySubscriptionTerms(db, "anyone", true, "cPaid"), {freeChainOnly: false});
  await assert.rejects(fc.companySubscriptionTerms(db, "sup-cFree", false, "cPaid"), /مش مسموح/);
  await db.doc("users/acc").set({role: "accountant", companyUID: "cFree"});
  await assert.rejects(fc.companySubscriptionTerms(db, "acc", false, "cFree"), /مش مسموح/);
});

test("Grok point 6: the company joins a paid chain later, it is no longer free", async () => {
  await db.doc("organizations/paid1/companies/cFree").set({name: "Fake cFree"});
  // companyChains caches the org list 60 s per instance; the company docs are read live.
  assert.deepEqual(await fc.companySubscriptionTerms(db, "sup-cFree", false, "cFree"), {freeChainOnly: false});
  await seedRequest("fc-free3", "cFree");
  assert.equal(await fc.verifyFreeChain(db, "fc-free3"), "rejected");
});
