"use strict";

/**
 * TAS-984: «محتاج مراجعة» (needs_review_logic + needs_review). The classifier,
 * the resolve transaction (super admin decision, idempotent, credit refused on
 * money Paymob already returned, superseded records closed with it), and the
 * Paymob webhook not re-flagging a request after the decision (Grok point 4).
 */
const {describe, it, beforeEach} = require("node:test");
const assert = require("node:assert/strict");
const path = require("path");
const {MemoryFirestore, Timestamp} = require("./helpers/memory_firestore");

process.env.GCLOUD_PROJECT = process.env.GCLOUD_PROJECT || "test-project";

const logic = require(path.join(__dirname, "../lib/needs_review_logic.js"));
const nr = require(path.join(__dirname, "../lib/needs_review.js"));
const jobs = require(path.join(__dirname, "../lib/subscription_jobs.js"));

const CO = "seed-fake-tas984-co";
const SA = {uid: "seed-fake-tas984-sa", name: "سوبر أدمن تجريبي"};

const paid = (extra = {}) => ({
  requestType: "new_delegate", status: "pending", paymentMethod: "paymob", paymentStatus: "paid",
  companyUID: CO, companyName: "شركة 984", fullName: "مندوب 984", nationalId: "29001010109841",
  phoneNumber: "01000009841", needsReview: true,
  paymob: {transactionId: "t1", amountCents: 41667, success: true}, amountPaid: 416.67, ...extra,
});

describe("classifyNeedsReview", () => {
  const c = logic.classifyNeedsReview;
  it("delegate deleted while paid: both decisions, closes the open request", () => {
    const r = c(paid({autoApproveBlocked: "delegate_deleted"}));
    assert.equal(r.reason, "delegate_deleted");
    assert.deepEqual(r.actions, ["refunded", "credit"]);
    assert.equal(r.amountCents, 41667);
    assert.equal(r.closesRequest, true);
  });
  it("refunded / voided by Paymob: refunded only (a credit would pay twice)", () => {
    for (const s of ["refunded", "voided"]) {
      const r = c(paid({paymentStatus: s, reversal: {amountCents: 41667}}));
      assert.equal(r.reason, "reversed");
      assert.deepEqual(r.actions, ["refunded"]);
    }
  });
  it("duplicate payment: only the extra money, the request stays", () => {
    const r = c(paid({status: "approved", duplicatePayments: [{transactionId: "t2", amountCents: 41667}]}));
    assert.equal(r.reason, "duplicate_payment");
    assert.equal(r.amountCents, 41667);
    assert.equal(r.closesRequest, false);
  });
  it("rejected after the card was charged", () => {
    const r = c(paid({paymentStatus: "failed", paymentError: "amount_mismatch"}));
    assert.equal(r.reason, "rejected_after_paid");
    assert.deepEqual(r.actions, ["refunded", "credit"]);
  });
  it("a failed payment that took no money is not a refund", () => {
    const r = c(paid({paymentStatus: "failed", paymentError: "payment_failed", paymob: {success: false},
      amountPaid: 0}));
    assert.notEqual(r.reason, "rejected_after_paid");
    assert.deepEqual(r.actions, []);
  });
  it("company deduction apply failure / partial apply: no money decision", () => {
    assert.deepEqual(c(paid({paymentMethod: "company_deduction", status: "approved", applyState: "failed",
      applyError: "x"})).actions, []);
    assert.equal(c(paid({status: "approved", applyError: "partial_apply"})).reason, "apply_failed");
  });
  it("auto-approve blocked: listed while pending, hidden once approved by hand (Grok point 2)", () => {
    const pending = c(paid({autoApproveBlocked: "org_company_check_not_ok"}));
    assert.equal(pending.reason, "auto_approve_blocked");
    assert.deepEqual(pending.actions, []);
    assert.equal(pending.listed, true);
    assert.equal(c(paid({status: "approved", autoApproveBlocked: "org_company_check_not_ok"})).listed, false);
  });
  it("payment after a refund: the superseded money", () => {
    const r = c(paid({paymentStatus: "refunded", refusedAfterReversal: true}), [{id: "t9", amountCents: 500}]);
    assert.equal(r.reason, "payment_after_reversal");
    assert.equal(r.amountCents, 500);
  });
  it("superseded money on a request no longer flagged", () => {
    const r = c(paid({needsReview: false}), [{id: "t9", amountCents: 700}]);
    assert.equal(r.reason, "superseded_payment");
    assert.equal(r.listed, true);
  });
  it("already decided: not listed", () => {
    assert.equal(c(paid({reviewResolution: {action: "refunded"}})).listed, false);
  });
});

describe("resolveNeedsReviewTx", () => {
  let db;
  beforeEach(() => {
    db = new MemoryFirestore();
  });
  const seed = (id, data) => db.collection("delegate_requests").doc(id).set(data);
  const get = async (p) => (await db.doc(p).get()).data();

  it("refunded: closes the request, records who and when, releases coverage", async () => {
    await seed("r1", paid({autoApproveBlocked: "delegate_deleted", periodCode: "2027-02",
      coveredDelegateUids: ["r1"]}));
    await db.doc("subscription_coverage/2027-02_r1").set({requestId: "r1", status: "paid"});
    await db.doc("company_payment_history/r1_a1").set({requestId: "r1", companyUID: CO, status: "paid"});
    const r = await nr.resolveNeedsReviewTx(db, {requestId: "r1", action: "refunded", note: "اتحوّل كاش"}, SA);
    assert.equal(r.reason, "delegate_deleted");
    const req = await get("delegate_requests/r1");
    assert.equal(req.needsReview, undefined);
    assert.equal(req.status, "cancelled");
    assert.equal(req.statusReason, "refunded_after_review");
    assert.equal(req.reviewResolution.action, "refunded");
    assert.equal(req.reviewResolution.byUid, SA.uid);
    assert.ok(req.reviewResolution.at);
    assert.equal(req.paymentStatus, "paid", "no money moved: the payment record stays");
    assert.equal((await get("company_payment_history/r1_a1")).reviewResolution.action, "refunded");
    assert.equal((await get("subscription_coverage/2027-02_r1")).status, "failed", "coverage released");
  });

  it("a second tap (or a second device) is refused: already_resolved", async () => {
    // Two taps at once are serialised by the Firestore transaction (it re-reads
    // the request); the memory fake runs them one after the other.
    await seed("r2", paid({autoApproveBlocked: "delegate_deleted"}));
    const call = () => nr.resolveNeedsReviewTx(db, {requestId: "r2", action: "credit", note: ""}, SA);
    await call();
    await assert.rejects(call(), (e) => e.reason === "already_resolved");
    await assert.rejects(nr.resolveNeedsReviewTx(db, {requestId: "r2", action: "refunded", note: ""}, SA),
      (e) => e.reason === "already_resolved");
    const billing = await get(`company_billing/${CO}`);
    assert.equal(billing.creditBalanceCents, 41667, "credited once");
  });

  it("credit: the company's own credit field and entry, never the deduction debt", async () => {
    await db.doc(`company_billing/${CO}`).set({balanceCents: 10000});
    await seed("r3", paid({paymentStatus: "failed", paymentError: "amount_mismatch"}));
    await nr.resolveNeedsReviewTx(db, {requestId: "r3", action: "credit", note: ""}, SA);
    const billing = await get(`company_billing/${CO}`);
    assert.equal(billing.balanceCents, 10000, "the debt is untouched");
    assert.equal(billing.creditBalanceCents, 41667);
    const credit = await get(`company_billing/${CO}/credits/r3`);
    assert.equal(credit.amountCents, 41667);
    assert.equal(credit.createdByUid, SA.uid);
  });

  it("credit refused on money Paymob already returned", async () => {
    await seed("r4", paid({paymentStatus: "refunded", reversal: {amountCents: 41667}}));
    await assert.rejects(nr.resolveNeedsReviewTx(db, {requestId: "r4", action: "credit", note: ""}, SA),
      (e) => e.reason === "already_reversed");
    const r = await nr.resolveNeedsReviewTx(db, {requestId: "r4", action: "refunded", note: ""}, SA);
    assert.equal(r.closedRequest, false);
  });

  it("no decision on an approved request with no money matter", async () => {
    await seed("r5", paid({status: "approved", autoApproveBlocked: "org_company_check_not_ok"}));
    await assert.rejects(nr.resolveNeedsReviewTx(db, {requestId: "r5", action: "refunded", note: ""}, SA),
      (e) => e.reason === "already_resolved");
    await seed("r6", paid({status: "approved", applyError: "partial_apply"}));
    await assert.rejects(nr.resolveNeedsReviewTx(db, {requestId: "r6", action: "refunded", note: ""}, SA),
      (e) => e.reason === "action_not_allowed");
  });

  it("duplicate payment: the superseded refund record closes in the same decision (Grok point 3)", async () => {
    await seed("r7", paid({status: "approved", duplicatePayments: [{transactionId: "t2", amountCents: 41667}]}));
    await db.doc("paymob_superseded_payments/t2").set({requestId: "r7", needs_refund: true, amountCents: 41667,
      companyUID: CO, reason: "duplicate_payment"});
    await nr.resolveNeedsReviewTx(db, {requestId: "r7", action: "refunded", note: ""}, SA);
    const sup = await get("paymob_superseded_payments/t2");
    assert.equal(sup.needs_refund, false);
    assert.equal(sup.resolvedBy.uid, SA.uid);
    assert.equal((await get("delegate_requests/r7")).status, "approved", "the paid request stays");
  });

  it("bad action is refused", async () => {
    await seed("r8", paid({autoApproveBlocked: "delegate_deleted"}));
    await assert.rejects(nr.resolveNeedsReviewTx(db, {requestId: "r8", action: "delete", note: ""}, SA),
      (e) => e.reason === "bad_action");
  });

  it("list: classified cards with no national ID or phone; resolved ones drop out", async () => {
    await seed("l1", paid({autoApproveBlocked: "delegate_deleted"}));
    await seed("l2", paid({status: "approved", autoApproveBlocked: "org_company_check_not_ok"}));
    await seed("l3", paid({needsReview: false}));
    await db.doc("paymob_superseded_payments/t5").set({requestId: "l3", needs_refund: true, amountCents: 900,
      companyUID: CO});
    const {items} = await nr.listNeedsReview(db);
    const ids = items.map((i) => i.requestId).sort();
    assert.deepEqual(ids, ["l1", "l3"]);
    const json = JSON.stringify(items);
    assert.ok(!json.includes("29001010109841") && !json.includes("01000009841"), "no national ID / phone");
    await nr.resolveNeedsReviewTx(db, {requestId: "l1", action: "refunded", note: ""}, SA);
    assert.deepEqual((await nr.listNeedsReview(db)).items.map((i) => i.requestId), ["l3"]);
  });
});

describe("Paymob webhook after the decision (Grok point 4)", () => {
  it("the refund callback is recorded but does not flag the request again", async () => {
    const db = new MemoryFirestore();
    await db.collection("delegate_requests").doc("w1").set(paid({autoApproveBlocked: "delegate_deleted"}));
    await nr.resolveNeedsReviewTx(db, {requestId: "w1", action: "refunded", note: ""}, SA);
    const out = await jobs.applyVerifiedSubscriptionPayment(db, {
      requestId: "w1", paymobTransactionId: "t1", paymobOrderId: "o1", amountCents: 41667, currency: "EGP",
      success: false, isRefunded: true, reversalOf: "t1", reversalCents: 41667,
      paidAt: new Date("2027-02-10T10:00:00Z"),
    });
    assert.equal(out, "reversed_after_paid");
    const req = (await db.doc("delegate_requests/w1").get()).data();
    assert.equal(req.paymentStatus, "refunded");
    assert.equal(req.needsReview, undefined, "stays out of the tab");
  });

  it("without a decision the same refund still flags it", async () => {
    const db = new MemoryFirestore();
    await db.collection("delegate_requests").doc("w2").set(paid({needsReview: false}));
    await jobs.applyVerifiedSubscriptionPayment(db, {
      requestId: "w2", paymobTransactionId: "t1", paymobOrderId: "o1", amountCents: 41667, currency: "EGP",
      success: false, isRefunded: true, reversalOf: "t1", reversalCents: 41667,
      paidAt: Timestamp.fromDate(new Date("2027-02-10T10:00:00Z")).toDate(),
    });
    assert.equal((await db.doc("delegate_requests/w2").get()).data().needsReview, true);
  });
});
