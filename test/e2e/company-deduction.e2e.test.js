/**
 * TAS-711: «يخصم من الشركة» against the Firestore emulator (real admin SDK).
 * npm run test:e2e:company-deduction. Fake data only.
 *
 * - the super admin's approval (new_delegate and renewal): request paid +
 *   billedToCompany, coverage paid (method company_deduction), the delegate
 *   active with a "paid" subscription map, one billing entry per delegate;
 * - what is refused: a Paymob checkout on a company_deduction request,
 *   approving a Paymob request here, a delegate already covered, the staff
 *   approval path (technical support);
 * - a pending company_deduction renewal does not expire at the checkout TTL,
 *   only when its period can no longer be paid;
 * - the period-end suspension: approved = covered, pending = suspended;
 * - «تم التحصيل»: balance to zero, next cycle, refused when the balance changed;
 * - the 15-minute job that finishes a crashed apply: approved + paid only,
 *   gives up after MAX_FINISH_ATTEMPTS, never re-sends a read notice.
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {getFirestore} = require("../../functions/node_modules/firebase-admin/lib/firestore");

let cd;
let jobs;
let tx;
let db;
const del = (org, co, uid) => `organizations/${org}/companies/${co}/delegates/${uid}`;
// 10 Feb 2027, Cairo noon: period 2027_H1, 5 months left = 416.67 EGP.
const AT = new Date("2027-02-10T10:00:00.000Z");
const FEE = 416.67;
const CENTS = 41667;
const SUPER = {uid: "sa-fake", name: "Fake Super Admin"};

let nidSeq = 0;
const nids = {};
const nidFor = (rid) => (nids[rid] ??= `290010101${String(++nidSeq).padStart(3, "0")}73`);

function pendingDocs() {
  return [
    {documentKey: "personalPhoto", documentStatus: "pending", documentURL: "p0", uploadedAt: "2027-02-01"},
    {documentKey: "nationalityId", documentStatus: "pending", documentURL: "f0", secondaryURL: "b0",
      uploadedAt: "2027-02-01"},
  ];
}

async function seedNewDelegate(rid, over = {}) {
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "new_delegate", paymentMethod: "company_deduction", paymentStatus: "pending",
    supervisorUid: "sup", createdBy: "sup", companyUID: "c1", companyName: "Fake Co",
    organizationUID: "o1", organizationName: "Chain One", organizationUIDs: ["o1"], organizationNames: ["Chain One"],
    firstName: "Fake", secondName: "Deduct", thirdName: "Delegate", fullName: `Fake ${rid}`,
    phoneNumber: "01500071101", nationalId: nidFor(rid), profileImageUrl: "p0", nationalIdFrontUrl: "f0",
    nationalIdBackUrl: "b0", periodCode: "2027_H1", subscriptionCycle: "2027_H1", fee: FEE, amountDue: FEE,
    orgCompanyCheck: "ok", createdAt: new Date("2027-02-10T08:00:00.000Z"), ...over,
  });
  await db.doc(del("o1", "c1", rid)).set({
    uid: rid, status: "pending", companyUID: "c1", organizationUID: "o1", fullName: `Fake ${rid}`,
    nationalId: nidFor(rid), documents: pendingDocs(),
    subscription: {registrationRequestId: rid, periodCode: "2027_H1", amountDue: FEE, paymentStatus: "pending"},
  });
}

/** An app-added delegate from the free period (approved, waived 2026_H2), active. */
async function seedOldDelegate(uid) {
  await db.doc(`delegate_requests/${uid}`).set({
    status: "approved", requestType: "new_delegate", paymentMethod: "free_promotion", paymentStatus: "waived",
    supervisorUid: "sup", companyUID: "c1", organizationUID: "o1", periodCode: "2026_H2", fullName: `Fake ${uid}`,
  });
  await db.doc(del("o1", "c1", uid)).set({
    uid, status: "active", companyUID: "c1", organizationUID: "o1", fullName: `Fake ${uid}`,
    subscription: {registrationRequestId: uid, periodCode: "2026_H2", paymentStatus: "waived"},
  });
}

async function seedRenewal(rid, uids, over = {}) {
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "renewal", paymentMethod: "company_deduction", paymentStatus: "pending",
    supervisorUid: "sup", createdBy: "sup", companyUID: "c1", companyName: "Fake Co",
    organizationUID: "o1", organizationName: "Chain One", periodCode: "2027_H1",
    coveredDelegateUids: uids, items: uids.map((u) => ({uid: u, fullName: `Fake ${u}`, fee: FEE})),
    amountDue: FEE * uids.length, createdAt: new Date("2027-02-10T08:00:00.000Z"), ...over,
  });
}

const billing = async () => (await db.doc("company_billing/c1").get()).data();

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  cd = require("../../functions/lib/company_deduction.js");
  jobs = require("../../functions/lib/subscription_jobs.js");
  tx = require("../../functions/lib/delegate_approval_tx.js");
  db = getFirestore();
  await db.doc("users/sup").set({role: "supervisor", organizationUID: "o1", organizationName: "Chain One",
    companyUID: "c1", fullName: "Fake Sup"});
  await db.doc("organizations/o1").set({name: "Org o1", code: "O1"});
  await db.doc("organizations/o1/companies/c1").set({name: "Fake Co", companyCodeInOrg: "C1", status: "active"});
});

test("new_delegate: approved, paid + billed to the company, delegate active, one entry", async () => {
  const rid = "tas711-new1";
  await seedNewDelegate(rid);
  const res = await cd.approveCompanyDeduction(db, rid, SUPER, AT);
  assert.equal(res.alreadyApproved, false);
  assert.equal(res.amountCents, CENTS);
  const req = (await db.doc(`delegate_requests/${rid}`).get()).data();
  assert.equal(req.status, "approved");
  assert.equal(req.paymentStatus, "paid");
  assert.equal(req.paymentMethod, "company_deduction");
  assert.equal(req.billedToCompany, true);
  assert.equal(req.billedAmountCents, CENTS);
  assert.equal(req.reviewedBy, SUPER.name);
  assert.equal(req.autoApprovedBy, "company_deduction");
  assert.equal(req.autoApproveFollowUps, "done");
  assert.equal(req.applyState, "applied");
  const d = (await db.doc(del("o1", "c1", rid)).get()).data();
  assert.equal(d.status, "active");
  assert.equal(d.subscription.paymentStatus, "paid");
  assert.equal(d.subscription.paymentMethod, "company_deduction");
  assert.equal(d.subscription.periodCode, "2027_H1");
  const cov = (await db.doc(`subscription_coverage/2027_H1_${rid}`).get()).data();
  assert.equal(cov.status, "paid");
  assert.equal(cov.method, "company_deduction");
  assert.equal(cov.requestId, rid);
  const b = await billing();
  assert.equal(b.balanceCents, CENTS);
  assert.equal(b.delegatesCount, 1);
  assert.equal(b.cycle, 1);
  const e = (await db.doc(`company_billing/c1/entries/${rid}_${rid}`).get()).data();
  assert.equal(e.amountCents, CENTS);
  assert.equal(e.month, "2027-02");
  assert.equal(e.cycle, 1);
  assert.equal(e.approvedByUid, SUPER.uid);
  const user = (await db.doc(`users/${rid}`).get()).data();
  assert.equal(user.status, "active");
  const note = await db.doc(`notifications/company_deduction_approved_${rid}_sup`).get();
  assert.ok(note.exists);
  assert.match(note.get("body"), /بالخصم من حساب الشركة/);
});

test("a second approval bills nothing again", async () => {
  const res = await cd.approveCompanyDeduction(db, "tas711-new1", SUPER, AT);
  assert.equal(res.alreadyApproved, true);
  assert.equal((await billing()).balanceCents, CENTS);
});

test("renewal: current-period hold lifted, one entry per delegate, balance grows", async () => {
  await seedOldDelegate("tas711-old1");
  await seedOldDelegate("tas711-old2");
  // 10 Feb: after the grace, the expiry job suspends them (shadow: the hold).
  await jobs.runSubscriptionSuspension(db, AT);
  assert.ok((await db.doc(del("o1", "c1", "tas711-old1")).get()).get("holds.subscription_expired"));
  await seedRenewal("tas711-ren1", ["tas711-old1", "tas711-old2"]);
  const res = await cd.approveCompanyDeduction(db, "tas711-ren1", SUPER, AT);
  assert.equal(res.delegates, 2);
  assert.equal(res.amountCents, 2 * CENTS);
  const req = (await db.doc("delegate_requests/tas711-ren1").get()).data();
  assert.equal(req.status, "approved");
  assert.equal(req.paymentStatus, "paid");
  for (const u of ["tas711-old1", "tas711-old2"]) {
    const d = (await db.doc(del("o1", "c1", u)).get()).data();
    assert.equal(d.holds && d.holds.subscription_expired, undefined, u);
    assert.equal(d.subscription.paymentMethod, "company_deduction", u);
    assert.equal(d.subscription.renewalRequestId, "tas711-ren1", u);
    assert.ok((await db.doc(`company_billing/c1/entries/tas711-ren1_${u}`).get()).exists, u);
  }
  const b = await billing();
  assert.equal(b.balanceCents, 3 * CENTS);
  assert.equal(b.delegatesCount, 3);
  assert.ok((await db.doc("notifications/company_deduction_renewal_tas711-ren1").get()).exists);
  // The next run of the expiry job leaves them alone (covered).
  await jobs.runSubscriptionSuspension(db, AT);
  assert.equal((await db.doc(del("o1", "c1", "tas711-old1")).get()).get("holds.subscription_expired"), undefined);
});

test("a pending company_deduction renewal: suspended at the period end, no Paymob checkout", async () => {
  await seedOldDelegate("tas711-old3");
  await seedRenewal("tas711-ren-pending", ["tas711-old3"]);
  await jobs.runSubscriptionSuspension(db, AT);
  assert.ok((await db.doc(del("o1", "c1", "tas711-old3")).get()).get("holds.subscription_expired"));
  await assert.rejects(jobs.quoteSubscriptionRequest(db, "tas711-ren-pending", AT), {reason: "not_payable"});
  const r = (await db.doc("delegate_requests/tas711-ren-pending").get()).data();
  assert.equal(r.paymentStatus, "pending");
  assert.equal((await db.doc("subscription_coverage/2027_H1_tas711-old3").get()).exists, false);
});

test("a pending company_deduction renewal outlives the checkout TTL, expires with its period", async () => {
  await jobs.expireAbandonedRenewals(db, AT);
  assert.equal((await db.doc("delegate_requests/tas711-ren-pending").get()).get("paymentStatus"), "pending");
  await jobs.expireAbandonedRenewals(db, new Date("2027-07-10T10:00:00.000Z"));
  assert.equal((await db.doc("delegate_requests/tas711-ren-pending").get()).get("paymentStatus"), "expired");
});

test("refused: a Paymob request, a delegate already covered, the staff path", async () => {
  await seedNewDelegate("tas711-paymob", {paymentMethod: "paymob"});
  await assert.rejects(cd.approveCompanyDeduction(db, "tas711-paymob", SUPER, AT),
    {reason: "not_company_deduction"});
  // tas711-old1 is covered by tas711-ren1 already.
  await seedRenewal("tas711-ren-dup", ["tas711-old1"]);
  await assert.rejects(cd.approveCompanyDeduction(db, "tas711-ren-dup", SUPER, AT), {reason: "already_covered"});
  assert.equal((await db.doc("delegate_requests/tas711-ren-dup").get()).get("status"), "pending");
  // Technical support (staff callable path) never approves a pending company_deduction.
  await seedNewDelegate("tas711-tech");
  await assert.rejects(db.runTransaction((t) => tx.approveRequestTx(db, t, {
    requestId: "tas711-tech", organizationUIDs: ["o1"], reviewerName: "Fake Tech",
    actor: {kind: "staff", role: "tech_support", uid: "tech-fake"},
  })), {reason: "company_deduction_needs_decision"});
  assert.equal((await db.doc(del("o1", "c1", "tas711-tech")).get()).get("status"), "pending");
  assert.equal((await billing()).balanceCents, 3 * CENTS);
});

// A rejected request is refused before anything is written (the quote says
// not_payable, the pending check request_not_pending).
const refusedAsNotPending = (e) => ["not_payable", "request_not_pending"].includes(e.reason);

test("rejected by the super admin: nothing billed, never approvable, the delegate can pay by Paymob", async () => {
  const before = await billing();
  // new_delegate: the app's reject button writes status rejected.
  await seedNewDelegate("tas711-rej-new");
  await db.doc("delegate_requests/tas711-rej-new").update({status: "rejected", rejectionReason: "fake reason",
    reviewedBy: "Fake Super Admin"});
  await assert.rejects(cd.approveCompanyDeduction(db, "tas711-rej-new", SUPER, AT), refusedAsNotPending);
  // renewal: rejected, then the status trigger runs as on the server.
  await seedOldDelegate("tas711-old-rej");
  await seedRenewal("tas711-ren-rej", ["tas711-old-rej"]);
  const pending = (await db.doc("delegate_requests/tas711-ren-rej").get()).data();
  await db.doc("delegate_requests/tas711-ren-rej").update({status: "rejected", rejectionReason: "fake reason"});
  const rejected = (await db.doc("delegate_requests/tas711-ren-rej").get()).data();
  await jobs.finalizeRenewalOnStatusChange(db, "tas711-ren-rej", pending, rejected);
  const after = (await db.doc("delegate_requests/tas711-ren-rej").get()).data();
  assert.equal(after.status, "rejected");
  assert.notEqual(after.paymentStatus, "paid");
  await assert.rejects(cd.approveCompanyDeduction(db, "tas711-ren-rej", SUPER, AT), refusedAsNotPending);
  // Nothing on the company's account.
  const b = await billing();
  assert.equal(b.balanceCents, before.balanceCents);
  assert.equal(b.delegatesCount, before.delegatesCount);
  assert.equal((await db.doc("company_billing/c1/entries/tas711-ren-rej_tas711-old-rej").get()).exists, false);
  // The delegate is not covered: the supervisor can renew by Paymob now.
  await seedRenewal("tas711-ren-paymob", ["tas711-old-rej"], {paymentMethod: "paymob"});
  const q = await jobs.computeQuote(db, "tas711-ren-paymob", AT);
  assert.ok(q, "a Paymob quote for the rejected delegate");
});

test("«تم التحصيل»: refused on a changed balance, then zero and the next cycle", async () => {
  await assert.rejects(cd.settleCompanyBalanceTx(db, {companyUID: "c1", expectedBalanceCents: CENTS, note: ""},
    SUPER), {reason: "balance_changed"});
  const r = await cd.settleCompanyBalanceTx(db, {companyUID: "c1", expectedBalanceCents: 3 * CENTS,
    note: "fake collection"}, SUPER);
  assert.equal(r.amountCents, 3 * CENTS);
  let b = await billing();
  assert.equal(b.balanceCents, 0);
  assert.equal(b.delegatesCount, 0);
  assert.equal(b.cycle, 2);
  assert.equal(b.totalSettledCents, 3 * CENTS);
  assert.equal(b.totalBilledCents, 3 * CENTS);
  const s = (await db.doc(`company_billing/c1/settlements/${r.settlementId}`).get()).data();
  assert.equal(s.amountCents, 3 * CENTS);
  assert.equal(s.cycle, 1);
  assert.equal(s.delegatesCount, 3);
  await assert.rejects(cd.settleCompanyBalanceTx(db, {companyUID: "c1", expectedBalanceCents: 1, note: ""},
    SUPER), {reason: "nothing_to_settle"});
  // A new approval counts again, in cycle 2.
  await seedNewDelegate("tas711-new2");
  await cd.approveCompanyDeduction(db, "tas711-new2", SUPER, AT);
  b = await billing();
  assert.equal(b.balanceCents, CENTS);
  assert.equal(b.delegatesCount, 1);
  assert.equal((await db.doc("company_billing/c1/entries/tas711-new2_tas711-new2").get()).get("cycle"), 2);
  // Nothing was suspended by the collection.
  assert.equal((await db.doc(del("o1", "c1", "tas711-new1")).get()).get("status"), "active");
});

test("Grok point 2: the renewal's delegates are compared inside the transaction", () => {
  assert.equal(cd.sameDelegates({coveredDelegateUids: ["a", "b"]}, ["b", "a"]), true);
  assert.equal(cd.sameDelegates({coveredDelegateUids: ["a", "b", "c"]}, ["a", "b"]), false);
  assert.equal(cd.sameDelegates({items: [{uid: "a"}]}, ["a"]), true);
  assert.equal(cd.sameDelegates({items: [{uid: "a"}, {uid: "x"}]}, ["a"]), false);
  assert.equal(cd.sameDelegates({}, ["a"]), false);
});

test("Grok point 1: an approved renewal whose apply crashed is finished by the 15-minute job", async () => {
  await seedOldDelegate("tas711-old5");
  await jobs.runSubscriptionSuspension(db, AT);
  await seedRenewal("tas711-ren5", ["tas711-old5"]);
  await cd.approveCompanyDeduction(db, "tas711-ren5", SUPER, AT);
  // As if applyPaidRequest had crashed after the transaction: hold back, apply pending, no notice.
  await db.doc(del("o1", "c1", "tas711-old5")).update({"holds.subscription_expired": {at: AT.toISOString()}});
  await db.doc("delegate_requests/tas711-ren5").update({applyState: "pending"});
  await db.doc("notifications/company_deduction_renewal_tas711-ren5").delete();
  const before = (await billing()).balanceCents;
  // Too fresh: left to the callable that may still be running.
  assert.equal(await cd.finishUnfinishedCompanyDeductions(db, new Date(AT.getTime() + 60 * 1000)), 0);
  const later = new Date(AT.getTime() + 10 * 60 * 1000);
  assert.equal(await cd.finishUnfinishedCompanyDeductions(db, later), 1);
  const d = (await db.doc(del("o1", "c1", "tas711-old5")).get()).data();
  assert.equal(d.holds && d.holds.subscription_expired, undefined);
  assert.equal((await db.doc("delegate_requests/tas711-ren5").get()).get("applyState"), "applied");
  assert.ok((await db.doc("notifications/company_deduction_renewal_tas711-ren5").get()).exists);
  // Nothing is billed twice, and a second run finds nothing.
  assert.equal((await billing()).balanceCents, before);
  assert.equal(await cd.finishUnfinishedCompanyDeductions(db, later), 0);
});

test("review on 43ffb862, point 2: the job never turns a read renewal notice back into an unread one", async () => {
  await seedOldDelegate("tas711-old6");
  await jobs.runSubscriptionSuspension(db, AT);
  await seedRenewal("tas711-ren6", ["tas711-old6"]);
  await cd.approveCompanyDeduction(db, "tas711-ren6", SUPER, AT);
  const noteRef = db.doc("notifications/company_deduction_renewal_tas711-ren6");
  const readAt = new Date("2027-02-10T10:02:00.000Z");
  await noteRef.update({isRead: true, createdAt: readAt});
  // As if the apply had crashed after the notice went out.
  await db.doc("delegate_requests/tas711-ren6").update({applyState: "pending"});
  await cd.finishUnfinishedCompanyDeductions(db, new Date(AT.getTime() + 10 * 60 * 1000));
  assert.equal((await db.doc("delegate_requests/tas711-ren6").get()).get("applyState"), "applied");
  const note = (await noteRef.get()).data();
  assert.equal(note.isRead, true);
  assert.equal(note.createdAt.toDate().toISOString(), readAt.toISOString());
});

test("review on 43ffb862, point 1: only approved + paid are read, a request that always fails gives up", async () => {
  // A sound one: approved, then its apply "crashed" (like tas711-ren5).
  await seedOldDelegate("tas711-old7");
  await seedOldDelegate("tas711-old8");
  await jobs.runSubscriptionSuspension(db, AT);
  await seedRenewal("tas711-ren7", ["tas711-old7"]);
  await cd.approveCompanyDeduction(db, "tas711-ren7", SUPER, AT);
  await db.doc("delegate_requests/tas711-ren7").update({applyState: "pending"});
  // One that fails on every try (approved + paid, its apply throws).
  await seedRenewal("tas711-ren8", ["tas711-old8"]);
  await cd.approveCompanyDeduction(db, "tas711-ren8", SUPER, AT);
  await db.doc("delegate_requests/tas711-ren8").update({applyState: "pending"});
  // Not approved yet (a stray applyState must not make the job touch it).
  await seedRenewal("tas711-ren9", ["tas711-old8"], {applyState: "pending"});
  const calls = [];
  const steps = {
    apply: async (d, id, now) => {
      calls.push(id);
      if (id === "tas711-ren8") throw new Error("fake apply crash");
      return jobs.applyPaidRequest(d, id, now);
    },
    followUps: async () => undefined,
  };
  const before = (await billing()).balanceCents;
  let at = AT.getTime() + 10 * 60 * 1000;
  for (let i = 1; i <= cd.MAX_FINISH_ATTEMPTS; i++) {
    await cd.finishUnfinishedCompanyDeductions(db, new Date(at), steps);
    at += 15 * 60 * 1000;
    const r8 = (await db.doc("delegate_requests/tas711-ren8").get()).data();
    assert.equal(r8.applyAttempts, i);
    assert.match(r8.applyError, /fake apply crash/);
    if (i < cd.MAX_FINISH_ATTEMPTS) {
      assert.equal(r8.applyState, "pending", `try ${i}`);
      assert.equal(r8.needsReview, undefined, `try ${i}`);
    } else {
      assert.equal(r8.applyState, "failed");
      assert.equal(r8.needsReview, true);
    }
  }
  // The sound one was finished on the first run, despite the failing one.
  assert.equal(calls.filter((c) => c === "tas711-ren7").length, 1);
  assert.equal((await db.doc("delegate_requests/tas711-ren7").get()).get("applyState"), "applied");
  // The pending request was never read.
  assert.equal(calls.includes("tas711-ren9"), false);
  assert.equal((await db.doc("delegate_requests/tas711-ren9").get()).get("applyAttempts"), undefined);
  // Given up: the next run leaves it alone. Still approved + paid, nothing billed twice.
  calls.length = 0;
  await cd.finishUnfinishedCompanyDeductions(db, new Date(at), steps);
  assert.deepEqual(calls.filter((c) => c === "tas711-ren8"), []);
  const r8 = (await db.doc("delegate_requests/tas711-ren8").get()).data();
  assert.equal(r8.status, "approved");
  assert.equal(r8.paymentStatus, "paid");
  assert.equal((await billing()).balanceCents, before);
});

test("finishFailureUpdate: counts the tries and gives up at MAX_FINISH_ATTEMPTS", () => {
  assert.deepEqual(cd.finishFailureUpdate(undefined, "boom"),
    {applyAttempts: 1, applyError: "finish_failed: boom", gaveUp: false});
  assert.equal(cd.finishFailureUpdate("x", "boom").applyAttempts, 1);
  assert.equal(cd.finishFailureUpdate(cd.MAX_FINISH_ATTEMPTS - 2, "boom").gaveUp, false);
  const last = cd.finishFailureUpdate(cd.MAX_FINISH_ATTEMPTS - 1, "boom");
  assert.equal(last.gaveUp, true);
  assert.equal(last.applyState, "failed");
  assert.equal(last.needsReview, true);
  assert.ok(cd.finishFailureUpdate(0, "e".repeat(1000)).applyError.length <= 300);
});

test("TAS-725: a supervisor on another chain, request on the base chain: approved, and Paymob quotes it", async () => {
  // Since TAS-254 every new delegate is requested on the base chain, whatever
  // the supervisor's own chain. Company staff are scoped by company only,
  // like createDelegateRequestOk (isCoStaff).
  await db.doc("users/sup9").set({role: "supervisor", organizationUID: "o9", companyUID: "c9", fullName: "Fake Sup 9"});
  await db.doc("organizations/base").set({name: "Base Chain", code: "BASE"});
  await db.doc("organizations/base/companies/c9").set({name: "Fake Co 9", companyCodeInOrg: "C9", status: "active"});
  const onBase = {supervisorUid: "sup9", createdBy: "sup9", companyUID: "c9", companyName: "Fake Co 9",
    organizationUID: "base", organizationName: "Base Chain", organizationUIDs: ["base"], organizationNames: ["Base Chain"]};
  for (const rid of ["tas725-cd", "tas725-pm"]) {
    await seedNewDelegate(rid, {...onBase, ...(rid === "tas725-pm" ? {paymentMethod: "paymob"} : {})});
    await db.doc(del("o1", "c1", rid)).delete();
    await db.doc(del("base", "c9", rid)).set({
      uid: rid, status: "pending", companyUID: "c9", organizationUID: "base", fullName: `Fake ${rid}`,
      nationalId: nidFor(rid), documents: pendingDocs(),
      subscription: {registrationRequestId: rid, periodCode: "2027_H1", amountDue: FEE, paymentStatus: "pending"},
    });
  }
  const res = await cd.approveCompanyDeduction(db, "tas725-cd", SUPER, AT);
  assert.equal(res.amountCents, CENTS);
  const req = (await db.doc("delegate_requests/tas725-cd").get()).data();
  assert.equal(req.status, "approved");
  assert.equal(req.paymentStatus, "paid");
  assert.equal((await db.doc(del("base", "c9", "tas725-cd")).get()).get("status"), "active");
  assert.equal((await db.doc("company_billing/c9").get()).get("balanceCents"), CENTS);
  const q = await jobs.quoteSubscriptionRequest(db, "tas725-pm", AT);
  assert.equal(q.amountCents, CENTS);
});

test("TAS-725: assertCreatorScope by role", async () => {
  const reqOn = (org, co, creator) => ({supervisorUid: creator, organizationUID: org, companyUID: co});
  const users = {
    "sc-sup": {role: "supervisor", organizationUID: "o9", companyUID: "c9"},
    "sc-coadmin": {role: "company-admin", organizationUID: "o9", companyUID: "c9"},
    "sc-hr": {role: "hr", organizationUID: "o9", companyUID: "c9"},
    "sc-oa": {role: "organization-admin", organizationUID: "o9", companyUID: "c9"},
    "sc-other": {role: "accountant", organizationUID: "o9", companyUID: "c9"},
    "sc-sa": {role: "super-admin"},
  };
  for (const [uid, u] of Object.entries(users)) await db.doc(`users/${uid}`).set(u);
  // Company staff: any chain, own company only.
  for (const uid of ["sc-sup", "sc-coadmin", "sc-hr"]) {
    await jobs.assertCreatorScope(db, reqOn("base", "c9", uid));
    await jobs.assertCreatorScope(db, reqOn("o9", "c9", uid));
    await assert.rejects(jobs.assertCreatorScope(db, reqOn("base", "c1", uid)), /creator_wrong_company/);
  }
  // Org admin and any other role: own chain and own company, as before.
  for (const uid of ["sc-oa", "sc-other"]) {
    await jobs.assertCreatorScope(db, reqOn("o9", "c9", uid));
    await assert.rejects(jobs.assertCreatorScope(db, reqOn("base", "c9", uid)), /creator_wrong_org/);
    await assert.rejects(jobs.assertCreatorScope(db, reqOn("o9", "c1", uid)), /creator_wrong_company/);
  }
  await jobs.assertCreatorScope(db, reqOn("base", "c1", "sc-sa"));
  await assert.rejects(jobs.assertCreatorScope(db, reqOn("base", "c9", "nobody")), /creator_missing/);
});
