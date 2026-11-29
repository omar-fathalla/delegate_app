/**
 * TAS-586: Paymob auto-approval of a paid new_delegate against the Firestore
 * emulator (real admin SDK). npm run test:e2e:paymob-auto-approve
 * Fake data only.
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const admin = require("../../functions/node_modules/firebase-admin");

let auto;
let jobs;
let db;
const del = (org, co, uid) => `organizations/${org}/companies/${co}/delegates/${uid}`;
// Fake national IDs: Cairo (01), 1990-01-01, digit 13 odd (male); one per request.
let nidSeq = 0;
const nids = {};
const nidFor = (rid) => (nids[rid] ??= `290010101${String(++nidSeq).padStart(3, "0")}71`);

function pendingDocs() {
  return [
    {documentKey: "personalPhoto", documentStatus: "pending", documentURL: "p0", uploadedAt: "2026-11-01"},
    {documentKey: "nationalityId", documentStatus: "pending", documentURL: "f0", secondaryURL: "b0",
      uploadedAt: "2026-11-01"},
  ];
}

async function seedRequest(rid, over = {}) {
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "new_delegate", paymentMethod: "paymob", paymentStatus: "paid",
    supervisorUid: "sup", createdBy: "sup", companyUID: "c1", companyName: "Fake Co",
    organizationUID: "o1", organizationName: "Chain One", organizationUIDs: ["o1"], organizationNames: ["Chain One"],
    firstName: "Fake", secondName: "Paymob", thirdName: "Delegate", fullName: "Fake Paymob Delegate",
    phoneNumber: "01500058601", nationalId: nidFor(rid), profileImageUrl: "p0", nationalIdFrontUrl: "f0",
    nationalIdBackUrl: "b0", subscriptionCycle: "2026_H2", cycleStartDate: "2026-07-01T00:00:00.000Z",
    fee: 166.67, orgCompanyCheck: "ok", autoApproveQueue: "pending", ...over,
  });
}

async function seedPlaceholder(org, rid, over = {}) {
  await db.doc(del(org, "c1", rid)).set({
    uid: rid, status: "pending", companyUID: "c1", organizationUID: org, fullName: "Fake Paymob Delegate",
    nationalId: nidFor(rid), documents: pendingDocs(),
    subscription: {registrationRequestId: rid, periodCode: "2026_H2", amountDue: 166.67}, ...over,
  });
}

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  auto = require("../../functions/lib/paymob_auto_approve.js");
  jobs = require("../../functions/lib/subscription_jobs.js");
  db = admin.firestore();
  // Supervisor of c1 whose own chain (o5) is not a request chain: supervisor copy.
  await db.doc("users/sup").set({role: "supervisor", organizationUID: "o5", organizationName: "Sup Chain",
    companyUID: "c1", fullName: "Fake Sup"});
  for (const o of ["o1", "o2", "o5"]) await db.doc(`organizations/${o}`).set({name: `Org ${o}`, code: o.toUpperCase()});
  await db.doc("organizations/o1/companies/c1").set({name: "Fake Co", companyCodeInOrg: "C1", status: "active"});
  await db.doc("organizations/o5/companies/c1").set({name: "Fake Co", companyCodeInOrg: "C1", status: "active"});
});

test("paid Paymob new_delegate: approved, every target active, users/{uid} written, supervisor notified", async () => {
  const rid = "tas586-ok";
  await seedRequest(rid, {organizationUIDs: ["o1", "o2"], organizationNames: ["Chain One", "Chain Two"]});
  await seedPlaceholder("o1", rid);
  // o2: company not in that chain yet, no placeholder (TAS-487); o5: supervisor copy, missing.
  const res = await auto.autoApprovePaidNewDelegate(db, rid);
  assert.equal(res.outcome, "approved");
  assert.equal(res.activated, 3);
  const req = (await db.doc(`delegate_requests/${rid}`).get()).data();
  assert.equal(req.status, "approved");
  assert.equal(req.reviewedBy, "Paymob");
  assert.equal(req.autoApprovedBy, "paymob");
  assert.equal(req.autoApproveFollowUps, "done");
  for (const o of ["o1", "o2", "o5"]) {
    const d = (await db.doc(del(o, "c1", rid)).get()).data();
    assert.equal(d.status, "active", o);
    assert.equal(d.approvedRequestId, rid, o);
    assert.ok(d.documents.every((e) => e.documentStatus === "approved"), o);
    assert.equal(d.subscription.paymentStatus, "paid", o);
    assert.equal(d.position, "Promoter", o);
  }
  const co2 = (await db.doc("organizations/o2/companies/c1").get()).data();
  assert.equal(co2.registeredVia, "add_organization_approval");
  assert.equal(co2.registeredFromRequestId, rid);
  assert.equal(co2.companyCodeInOrg, "C1");
  assert.ok((await db.doc("organizations/o2/companies/c1/admins/sup").get()).exists, "supervisor admin in o2");
  const user = (await db.doc(`users/${rid}`).get()).data();
  assert.equal(user.role, "delegate");
  assert.equal(user.status, "active");
  assert.equal(user.phoneNumber, "01500058601");
  const sup = await db.doc(`notifications/paymob_approved_${rid}_sup`).get();
  assert.ok(sup.exists);
  assert.equal(sup.get("type"), "subscription_approved");
  assert.ok((await db.doc(`notifications/paymob_approved_${rid}_${rid}`).get()).exists);
  // City / gender from the fake national ID, as the app writes them.
  const o2 = (await db.doc(del("o2", "c1", rid)).get()).data();
  assert.equal(o2.city, "القاهرة");
  assert.equal(o2.gender, "male");
});

test("a second call writes nothing new", async () => {
  const rid = "tas586-ok";
  const before = (await db.doc(`delegate_requests/${rid}`).get()).updateTime;
  const res = await auto.autoApprovePaidNewDelegate(db, rid);
  assert.equal(res.outcome, "already_approved");
  const after = (await db.doc(`delegate_requests/${rid}`).get()).updateTime;
  assert.ok(before.isEqual(after));
});

test("company_deduction and unpaid Paymob are never touched", async () => {
  await seedRequest("tas586-cd", {paymentMethod: "company_deduction"});
  await seedPlaceholder("o1", "tas586-cd");
  assert.equal((await auto.autoApprovePaidNewDelegate(db, "tas586-cd")).outcome, "skipped");
  await seedRequest("tas586-unpaid", {paymentStatus: "pending"});
  assert.equal((await auto.autoApprovePaidNewDelegate(db, "tas586-unpaid")).outcome, "skipped");
  for (const rid of ["tas586-cd", "tas586-unpaid"]) {
    const r = (await db.doc(`delegate_requests/${rid}`).get()).data();
    assert.equal(r.status, "pending");
    assert.equal(r.needsReview, undefined);
  }
  assert.equal((await db.doc(del("o1", "c1", "tas586-cd")).get()).get("status"), "pending");
});

test("orgCompanyCheck not ok: blocked, nothing active, the sweep approves once it turns ok", async () => {
  const rid = "tas586-late-check";
  await seedRequest(rid, {orgCompanyCheck: "pending"});
  await seedPlaceholder("o1", rid);
  const res = await auto.autoApprovePaidNewDelegate(db, rid);
  assert.deepEqual(res, {outcome: "blocked", reason: "org_company_check_not_ok"});
  let r = (await db.doc(`delegate_requests/${rid}`).get()).data();
  assert.equal(r.status, "pending");
  assert.equal(r.needsReview, true);
  assert.equal(r.autoApproveBlocked, "org_company_check_not_ok");
  assert.ok(r.autoApproveBlockedText);
  assert.equal((await db.doc(del("o1", "c1", rid)).get()).get("status"), "pending");
  await db.doc(`delegate_requests/${rid}`).update({orgCompanyCheck: "ok"});
  await auto.sweepPaymobAutoApprovals(db);
  r = (await db.doc(`delegate_requests/${rid}`).get()).data();
  assert.equal(r.status, "approved");
  assert.equal((await db.doc(del("o1", "c1", rid)).get()).get("status"), "active");
});

test("an active delegate with the same national ID from another request blocks it", async () => {
  await db.doc(del("o1", "c1", "someone-else")).set({uid: "someone-else", status: "active", companyUID: "c1",
    organizationUID: "o1", nationalId: "29001010199999"});
  const rid = "tas586-dup";
  await seedRequest(rid, {nationalId: "29001010199999"});
  await seedPlaceholder("o1", rid, {nationalId: "29001010199999"});
  const res = await auto.autoApprovePaidNewDelegate(db, rid);
  assert.deepEqual(res, {outcome: "blocked", reason: "duplicate_national_id"});
  assert.equal((await db.doc(del("o1", "c1", rid)).get()).get("status"), "pending");
});

test("a document URL that does not match the request blocks it with no partial activation", async () => {
  const rid = "tas586-url";
  await seedRequest(rid, {organizationUIDs: ["o1", "o2"], organizationNames: ["Chain One", "Chain Two"]});
  await seedPlaceholder("o1", rid, {documents: [{documentKey: "personalPhoto", documentStatus: "pending",
    documentURL: "evil", uploadedAt: "2026-11-01"}]});
  const res = await auto.autoApprovePaidNewDelegate(db, rid);
  assert.deepEqual(res, {outcome: "blocked", reason: "document_url_mismatch"});
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).get("status"), "pending");
  for (const o of ["o1", "o2"]) {
    const s = await db.doc(del(o, "c1", rid)).get();
    if (s.exists) assert.equal(s.get("status"), "pending", o);
  }
});

test("follow-ups left unfinished by a crash are finished by the sweep", async () => {
  const rid = "tas586-crash";
  await seedRequest(rid);
  await seedPlaceholder("o1", rid);
  await auto.autoApprovePaidNewDelegate(db, rid);
  // Simulate a crash after the transaction: follow-ups not done, users doc missing.
  await db.doc(`delegate_requests/${rid}`).update({autoApproveFollowUps: "pending"});
  await db.doc(`users/${rid}`).delete();
  await auto.sweepPaymobAutoApprovals(db);
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).get("autoApproveFollowUps"), "done");
  assert.equal((await db.doc(`users/${rid}`).get()).get("role"), "delegate");
});

test("manual approval in the meantime: the auto path does nothing", async () => {
  const rid = "tas586-race";
  await seedRequest(rid, {status: "approved", reviewedBy: "Fake TS"});
  const res = await auto.autoApprovePaidNewDelegate(db, rid);
  assert.equal(res.outcome, "skipped");
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).get("reviewedBy"), "Fake TS");
});

test("refund after the auto-approval suspends the delegate at once and tells the supervisor", async () => {
  const rid = "tas586-refund";
  await seedRequest(rid);
  await seedPlaceholder("o1", rid);
  assert.equal((await auto.autoApprovePaidNewDelegate(db, rid)).outcome, "approved");
  const refund = {requestId: rid, paymobTransactionId: "tas586-refund-tx", success: true, isRefunded: true,
    amountCents: 16667, currency: "EGP", paidAt: new Date()};
  assert.equal(await jobs.applyVerifiedSubscriptionPayment(db, refund), "ignored_after_paid");
  for (const o of ["o1", "o5"]) {
    const d = (await db.doc(del(o, "c1", rid)).get()).data();
    assert.equal(d.status, "suspended", o);
    assert.ok(d.holds && d.holds.subscription_expired, o);
    assert.equal(d.holds.subscription_expired.source, "paymob_refund", o);
    assert.equal(d.subscription.paymentStatus, "refunded", o);
  }
  const r = (await db.doc(`delegate_requests/${rid}`).get()).data();
  assert.equal(r.paymentStatus, "paid", "the payment record is not rewritten");
  assert.equal(r.refundSuspension.reason, "payment_refunded");
  assert.equal(r.refundSuspension.suspended, 2);
  assert.equal(r.laterPaymobEvent.kind, "refund");
  assert.equal((await db.doc(`users/${rid}`).get()).get("status"), "suspended");
  const n = await db.doc(`notifications/paymob_refund_${rid}_tas586-refund-tx`).get();
  assert.ok(n.exists);
  assert.equal(n.get("delegateUid"), "sup");
  // The same refund webhook again: duplicate, nothing new.
  assert.equal(await jobs.applyVerifiedSubscriptionPayment(db, refund), "duplicate");
  assert.equal(await jobs.suspendAfterPaymobRefund(db, rid, "tas586-refund-tx", "refund"), 0);
});

test("a plain failed webhook after paid does not suspend", async () => {
  const rid = "tas586-late-fail";
  await seedRequest(rid);
  await seedPlaceholder("o1", rid);
  await auto.autoApprovePaidNewDelegate(db, rid);
  const fail = {requestId: rid, paymobTransactionId: "tas586-late-fail-tx", success: false,
    amountCents: 16667, currency: "EGP", paidAt: new Date()};
  assert.equal(await jobs.applyVerifiedSubscriptionPayment(db, fail), "ignored_after_paid");
  assert.equal((await db.doc(del("o1", "c1", rid)).get()).get("status"), "active");
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).get("refundSuspension"), undefined);
});

// Grok review 2 (TAS-586).
test("point 1: forged auto-approval marks on a manual approval write nothing", async () => {
  const rid = "tas586-forged";
  await seedRequest(rid, {paymentMethod: "company_deduction", status: "approved", reviewedBy: "Fake TS",
    autoApprovedBy: "paymob", autoApproveFollowUps: "pending"});
  await db.doc(del("o1", "c1", rid)).set({uid: rid, status: "active", companyUID: "c1", organizationUID: "o1",
    approvedRequestId: rid, isDeductedFromCompany: true, subscription: {paymentMethod: "companyDeduction"}});
  await auto.sweepPaymobAutoApprovals(db);
  const d = (await db.doc(del("o1", "c1", rid)).get()).data();
  assert.equal(d.isDeductedFromCompany, true);
  assert.equal(d.subscription.paymentMethod, "companyDeduction");
  assert.equal((await db.doc(`users/${rid}`).get()).exists, false);
});

test("point 2: a payment whose coverage is held elsewhere is not auto-approved", async () => {
  // What the paid branch writes on stealsCoverage: paid + needsReview +
  // paymentError, and (TAS-586) no auto-approval queue mark. Even if the
  // mark were there, the paymentError keeps it out.
  const rid = "tas586-steal";
  await seedRequest(rid, {needsReview: true, paymentError: "coverage_held_elsewhere"});
  await seedPlaceholder("o1", rid);
  assert.equal((await auto.autoApprovePaidNewDelegate(db, rid)).outcome, "skipped");
  await auto.sweepPaymobAutoApprovals(db);
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).get("status"), "pending");
  assert.equal((await db.doc(del("o1", "c1", rid)).get()).get("status"), "pending");
});

test("point 2: a request with a later refund is not auto-approved on a replayed success", async () => {
  const rid = "tas586-refunded-pending";
  await seedRequest(rid, {laterPaymobEvent: {kind: "refund"}, needsReview: true});
  await seedPlaceholder("o1", rid);
  assert.equal((await auto.autoApprovePaidNewDelegate(db, rid)).outcome, "skipped");
  assert.equal((await db.doc(del("o1", "c1", rid)).get()).get("status"), "pending");
});

test("point 3: an approval after a late orgCompanyCheck clears needsReview", async () => {
  const r = (await db.doc("delegate_requests/tas586-late-check").get()).data();
  assert.equal(r.status, "approved");
  assert.equal(r.needsReview, undefined);
  assert.equal(r.autoApproveQueue, undefined);
});

test("point 5: a doc the transaction would refuse blocks before any new chain is registered", async () => {
  const rid = "tas586-precheck";
  await db.doc("organizations/o6").set({name: "Org o6"});
  await seedRequest(rid, {organizationUIDs: ["o1", "o6"], organizationNames: ["Chain One", "Chain Six"]});
  await seedPlaceholder("o1", rid, {statusReason: "delete"});
  const res = await auto.autoApprovePaidNewDelegate(db, rid);
  assert.deepEqual(res, {outcome: "blocked", reason: "delegate_marked_for_delete"});
  assert.equal((await db.doc("organizations/o6/companies/c1").get()).exists, false);
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).get("autoApproveQueue"), undefined);
});
