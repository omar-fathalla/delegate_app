"use strict";

/**
 * Paymob group-renewal scenario matrix. Webhooks are HMAC-signed with a
 * fake secret; no real Paymob keys are used.
 */
const {describe, it, beforeEach} = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("crypto");
const path = require("path");
const {MemoryFirestore, Timestamp} = require("./helpers/memory_firestore");

process.env.GCLOUD_PROJECT = process.env.GCLOUD_PROJECT || "test-project";
process.env.HOLDS_AUTHORITY_MODE = process.env.HOLDS_AUTHORITY_MODE || "shadow";

const hmac = require(path.join(__dirname, "../lib/paymob_hmac.js"));
const paymob = require(path.join(__dirname, "../lib/paymob_subscription.js"));
const jobs = require(path.join(__dirname, "../lib/subscription_jobs.js"));

const SECRET = "test-hmac-secret-not-real";
const TEST_INTEGRATION_ID = paymob.TASHIL_DEV_PAYMOB_INTEGRATION_ID;
const AT = new Date("2027-02-10T10:00:00.000Z"); // Cairo noon Feb 10: 5 months, 416.67
const FEE = 416.67;
const CENTS = 41667;

function sampleObj(overrides = {}) {
  return {
    amount_cents: CENTS,
    created_at: "2027-02-10T10:00:00.000000",
    currency: "EGP",
    error_occured: false,
    has_parent_transaction: false,
    id: 1001,
    integration_id: TEST_INTEGRATION_ID,
    is_3d_secure: true,
    is_auth: false,
    is_capture: false,
    is_refunded: false,
    is_standalone_payment: true,
    is_voided: false,
    order: {id: 5001, merchant_order_id: "ren1"},
    owner: 302852,
    pending: false,
    source_data: {pan: "2346", sub_type: "MasterCard", type: "card"},
    success: true,
    ...overrides,
  };
}

function sign(obj) {
  return crypto.createHmac("sha512", SECRET)
    .update(hmac.transactionPostHmacPayload(obj))
    .digest("hex");
}

async function seed({
  db,
  requestId = "ren1",
  uids = ["d1"],
  paymentStatus = "pending",
  status = "pending",
  quotedAt = AT,
  checkoutAt = null,
  companyUID = "co1",
} = {}) {
  await db.doc("users/sup1").set({
    role: "super-admin",
    organizationUID: "org1",
    companyUID,
  });
  for (const uid of uids) {
    await db.collection("delegate_requests").doc(uid).set({
      requestType: "new_delegate",
      status: "approved",
      supervisorUid: "sup1",
      companyUID,
      organizationUID: "org1",
    });
    await db.doc(`organizations/org1/companies/${companyUID}/delegates/${uid}`).set({
      uid,
      fullName: uid,
      status: "active",
    });
  }
  const data = {
    requestType: "renewal",
    status,
    paymentStatus,
    companyUID,
    organizationUID: "org1",
    supervisorUid: "sup1",
    periodCode: "2027_H1",
    coveredDelegateUids: uids,
    items: uids.map((uid) => ({uid, fee: FEE, fullName: uid})),
    amountDue: FEE * uids.length,
    fee: FEE * uids.length,
    remainingMonths: 5,
    quotedAt: Timestamp.fromDate(quotedAt),
    createdAt: Timestamp.fromDate(quotedAt),
  };
  if (checkoutAt) {
    data.paymobCheckout = {createdAt: Timestamp.fromDate(checkoutAt), amountCents: CENTS * uids.length};
  }
  await db.collection("delegate_requests").doc(requestId).set(data);
  return db;
}

async function webhook(db, overrides = {}) {
  const obj = sampleObj(overrides);
  return paymob.handlePaymobWebhook({
    obj,
    hmac: sign(obj),
    hmacSecret: SECRET,
    db,
    now: AT,
  });
}

async function req(db, id = "ren1") {
  return (await db.collection("delegate_requests").doc(id).get()).data();
}

describe("paymob scenario matrix (fake HMAC, no real keys)", () => {
  let db;
  beforeEach(async () => {
    db = new MemoryFirestore();
    await seed({db});
  });

  it("card declined / insufficient funds marks failed and releases coverage", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const result = await webhook(db, {success: false, error_occured: true, id: 2001});
    assert.equal(result.status, 200);
    assert.equal(result.outcome, "failed");
    const r = await req(db);
    assert.equal(r.paymentStatus, "failed");
    assert.equal(r.paymentError, "payment_failed");
    const cov = await db.doc("subscription_coverage/2027_H1_d1").get();
    assert.equal(cov.exists, true);
    assert.equal(cov.get("status"), "failed");
  });

  it("3DS failed is a failed (non-pending) webhook", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const result = await webhook(db, {success: false, is_3d_secure: true, id: 2002});
    assert.equal(result.outcome, "failed");
    assert.equal((await req(db)).paymentStatus, "failed");
  });

  it("a verified pending (abandoned 3DS / still open iframe) is ignored", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const result = await webhook(db, {pending: true, success: false, id: 2003});
    assert.equal(result.outcome, "ignored_pending");
    assert.equal((await req(db)).paymentStatus, "pending");
  });

  it("success webhook after a charge still applies if it arrives late", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const result = await webhook(db, {success: true, id: 3001});
    assert.equal(result.outcome, "paid");
    assert.equal((await req(db)).paymentStatus, "paid");
  });

  it("duplicate HMAC-signed success is idempotent on the Paymob tx id", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const first = await webhook(db, {success: true, id: 3002});
    const second = await webhook(db, {success: true, id: 3002});
    assert.equal(first.outcome, "paid");
    assert.equal(second.outcome, "duplicate");
    assert.equal((await req(db)).paymentStatus, "paid");
  });

  it("a later failed event after success must not unpay the request", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3003})).outcome, "paid");
    const failed = await webhook(db, {success: false, id: 3999});
    assert.equal(failed.outcome, "ignored_after_paid");
    const r = await req(db);
    assert.equal(r.paymentStatus, "paid");
    assert.equal(r.needsReview, true);
  });

  it("void or refund after paid is flagged for review and does not unpay", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3004})).outcome, "paid");
    const voided = await webhook(db, {success: true, is_voided: true, id: 4001});
    assert.equal(voided.outcome, "ignored_after_paid");
    const refunded = await webhook(db, {success: true, is_refunded: true, id: 4002});
    assert.equal(refunded.outcome, "ignored_after_paid");
    assert.equal((await req(db)).paymentStatus, "paid");
  });

  // TAS-586 (Grok review 3): Paymob's real refund shapes.
  // A refund is a NEW child transaction reporting success: true, with
  // has_parent_transaction and parent_transaction = the paid one.
  it("a full refund child transaction unpays the request and releases its coverage", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3005})).outcome, "paid");
    const child = {success: true, id: 5101, is_refund: true, has_parent_transaction: true,
      parent_transaction: 3005};
    assert.equal((await webhook(db, child)).outcome, "reversed_after_paid");
    const r = await req(db);
    assert.equal(r.paymentStatus, "refunded");
    assert.equal(r.laterPaymobEvent.ofTransaction, "3005");
    assert.equal(r.needsReview, true);
    // Coverage released and the request no longer covers the period, so the
    // M1 job does not lift the refund suspension and a new renewal can pay.
    const cov = (await db.collection("subscription_coverage").doc(`${r.periodCode}_d1`).get()).data();
    assert.equal(cov.status, "failed");
    const logic = require(path.join(__dirname, "../lib/subscription_logic.js"));
    assert.equal(logic.requestCoversPeriod(r, r.periodCode), false);
    // The same child callback again is a duplicate (one suspension only).
    assert.equal((await webhook(db, child)).outcome, "duplicate");
  });

  it("a refund callback on the original transaction (same id) is not a duplicate", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3006})).outcome, "paid");
    const parent = {success: true, id: 3006, is_refunded: true, refunded_amount_cents: CENTS};
    assert.equal((await webhook(db, parent)).outcome, "reversed_after_paid");
    assert.equal((await req(db)).paymentStatus, "refunded");
  });

  // Grok review 4: the same refund reported twice, in both orders.
  for (const order of ["child-then-parent", "parent-then-child"]) {
    it(`a refund reported twice (${order}) unpays once and keeps the paid record`, async () => {
      await jobs.quoteSubscriptionRequest(db, "ren1", AT);
      const payId = order === "child-then-parent" ? 3010 : 3011;
      assert.equal((await webhook(db, {success: true, id: payId})).outcome, "paid");
      const child = {success: true, id: payId + 2000, is_refund: true, has_parent_transaction: true,
        parent_transaction: payId};
      const parent = {success: true, id: payId, is_refunded: true, refunded_amount_cents: CENTS};
      const [first, second] = order === "child-then-parent" ? [child, parent] : [parent, child];
      assert.equal((await webhook(db, first)).outcome, "reversed_after_paid");
      assert.equal((await webhook(db, second)).outcome, "already_reversed");
      const r = await req(db);
      assert.equal(r.paymentStatus, "refunded");
      assert.equal(r.paymob.transactionId, String(payId), "the paying transaction is kept");
      assert.equal(r.repeatedReversal.ofTransaction, String(payId));
      // An approved (renewal) request is never paid again: a new renewal is.
      await assert.rejects(jobs.quoteSubscriptionRequest(db, "ren1", AT), (e) => e.reason === "not_payable");
    });
  }

  // TAS-609 (Grok review 5 point 3).
  it("after a refund, a failed callback or a refused success keeps the refund record", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3020})).outcome, "paid");
    assert.equal((await webhook(db, {success: true, id: 5120, is_refund: true, has_parent_transaction: true,
      parent_transaction: 3020})).outcome, "reversed_after_paid");
    assert.equal((await webhook(db, {success: false, id: 3021})).outcome, "ignored_after_reversal");
    let r = await req(db);
    assert.equal(r.paymentStatus, "refunded");
    assert.equal(r.paymob.transactionId, "3020");
    assert.equal(r.eventsAfterReversal[0].kind, "failed");
    assert.equal(r.laterPaymobEvent.kind, "refund", "the reversal record is never overwritten");
    assert.equal(r.reversal.ofTransaction, "3020");
    // A success (any amount) on the still refunded request is not a payment of it.
    assert.equal((await webhook(db, {success: true, id: 3022, amount_cents: 1})).outcome, "ignored_after_reversal");
    r = await req(db);
    assert.equal(r.paymentStatus, "refunded");
    assert.equal(r.paymob.transactionId, "3020");
    assert.equal(r.eventsAfterReversal[1].kind, "refused_success");
    assert.equal(r.eventsAfterReversal[1].reason, "payment_after_reversal");
    assert.equal(r.needsReview, true);
    assert.equal(r.refusedAfterReversal, true);
    const s = (await db.collection("paymob_superseded_payments").doc("3022").get()).data();
    assert.equal(s.needs_refund, true);
    // TAS-616 (#725 Grok minor points 1, 2, 4): the record has its real reason.
    assert.equal(s.reason, "payment_after_reversal");
    assert.equal((await db.collection("admin_alerts").doc("3022").get()).data().reason, "payment_after_reversal");
  });

  // TAS-609 (Grok review 6 point 3).
  it("a second, different successful payment of a paid request is recorded for a refund", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3030})).outcome, "paid");
    assert.equal((await webhook(db, {success: true, id: 3031})).outcome, "duplicate_payment");
    const r = await req(db);
    assert.equal(r.paymob.transactionId, "3030");
    assert.equal(r.needsReview, true);
    assert.equal(r.duplicatePayments[0].transactionId, "3031");
    const ref = db.collection("paymob_superseded_payments").doc("3031");
    assert.equal((await ref.get()).data().needs_refund, true);
    // TAS-616 (#725 Grok minor points 1, 2, 4): its real reason, on the record and the alert.
    assert.equal((await ref.get()).data().reason, "duplicate_payment");
    assert.equal((await db.collection("admin_alerts").doc("3031").get()).data().reason, "duplicate_payment");
    // The same payment replayed is still a duplicate event, not a new charge.
    assert.equal((await webhook(db, {success: true, id: 3030})).outcome, "duplicate");
  });

  // TAS-616 (#725 Grok minor points 3, 4).
  it("a retried refused payment re-sends a missed alert but never reopens a closed refund record", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3040})).outcome, "paid");
    assert.equal((await webhook(db, {success: true, id: 3041})).outcome, "duplicate_payment");
    const ref = db.collection("paymob_superseded_payments").doc("3041");
    const alertRef = db.collection("admin_alerts").doc("3041");
    // The alert got lost: the retry sends it again, with the recorded reason.
    await alertRef.delete();
    assert.equal((await webhook(db, {success: true, id: 3041})).outcome, "duplicate");
    assert.equal((await alertRef.get()).data().reason, "duplicate_payment");
    assert.equal((await ref.get()).data().needs_refund, true);
    // Refunded by hand and closed: a later retry leaves it closed and sends nothing.
    await ref.set({needs_refund: false}, {merge: true});
    await alertRef.delete();
    assert.equal((await webhook(db, {success: true, id: 3041})).outcome, "duplicate");
    assert.equal((await ref.get()).data().needs_refund, false);
    assert.equal((await alertRef.get()).exists, false);
    assert.equal((await ref.get()).data().reason, "duplicate_payment");
  });

  it("a void child transaction unpays the request as voided", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3007})).outcome, "paid");
    const child = {success: true, id: 5102, is_void: true, has_parent_transaction: true,
      parent_transaction: {id: 3007}};
    assert.equal((await webhook(db, child)).outcome, "reversed_after_paid");
    assert.equal((await req(db)).paymentStatus, "voided");
  });

  it("a partial refund, or a refund of another payment, only flags the request", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 3008})).outcome, "paid");
    const partial = {success: true, id: 5103, amount_cents: 100, is_refund: true,
      has_parent_transaction: true, parent_transaction: 3008};
    assert.equal((await webhook(db, partial)).outcome, "ignored_after_paid");
    let r = await req(db);
    assert.equal(r.paymentStatus, "paid");
    assert.equal(r.laterPaymobEvent.partial, true);
    const other = {success: true, id: 5104, is_refund: true, has_parent_transaction: true,
      parent_transaction: 999999};
    assert.equal((await webhook(db, other)).outcome, "ignored_after_paid");
    r = await req(db);
    assert.equal(r.paymentStatus, "paid");
  });

  // TAS-636 (user decision 30 Nov): partial refunds of the paying transaction add up.
  const child = (id, parent, cents) => ({success: true, id, amount_cents: cents, is_refund: true,
    has_parent_transaction: true, parent_transaction: parent});
  const half = Math.floor(CENTS / 2);

  it("TAS-636: two partial child refunds that reach the amount unpay, release coverage and suspend", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 6001})).outcome, "paid");
    await db.doc("organizations/org1/companies/co1/delegates/d1").set({companyUID: "co1"}, {merge: true});
    assert.equal((await webhook(db, child(6101, 6001, half))).outcome, "ignored_after_paid");
    let r = await req(db);
    assert.equal(r.paymentStatus, "paid");
    assert.equal(r.partialReversals["6101"].reversalCents, half);
    assert.equal((await webhook(db, child(6101, 6001, half))).outcome, "duplicate", "same child again");
    assert.equal((await webhook(db, child(6102, 6001, CENTS - half))).outcome, "reversed_after_paid");
    r = await req(db);
    assert.equal(r.paymentStatus, "refunded");
    assert.equal(r.reversal.transactionId, "6102");
    assert.equal(r.reversal.amountCents, CENTS);
    const cov = (await db.collection("subscription_coverage").doc(`${r.periodCode}_d1`).get()).data();
    assert.equal(cov.status, "failed");
    assert.equal(r.refundSuspension.transactionId, "6102");
    assert.equal(r.refundSuspension.suspended, 1);
    const d1 = (await db.doc("organizations/org1/companies/co1/delegates/d1").get()).data();
    assert.equal(d1.status, "suspended");
  });

  it("TAS-636: a child plus the cumulative callback for the same refund is not counted twice", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 6002})).outcome, "paid");
    assert.equal((await webhook(db, child(6201, 6002, half))).outcome, "ignored_after_paid");
    assert.equal((await webhook(db, {success: true, id: 6002, is_refunded: true, refunded_amount_cents: half}))
      .outcome, "ignored_after_paid");
    assert.equal((await req(db)).paymentStatus, "paid");
    // The second refund comes on the original with the cumulative amount.
    assert.equal((await webhook(db, {success: true, id: 6002, is_refunded: true, refunded_amount_cents: CENTS}))
      .outcome, "reversed_after_paid");
    assert.equal((await req(db)).paymentStatus, "refunded");
  });

  it("TAS-636 (Grok point 3): a smaller cumulative callback arriving late never lowers the sum", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 6003})).outcome, "paid");
    await webhook(db, {success: true, id: 6003, is_refunded: true, refunded_amount_cents: 20000});
    await webhook(db, {success: true, id: 6003, is_refunded: true, refunded_amount_cents: 10000});
    const r = await req(db);
    assert.equal(r.paymentStatus, "paid");
    assert.equal(r.partialReversals["6003"].reversalCents, 20000);
  });

  it("TAS-636: refunds of another payment never add up with the paying one", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 6004})).outcome, "paid");
    assert.equal((await webhook(db, child(6401, 999999, half))).outcome, "ignored_after_paid");
    assert.equal((await webhook(db, child(6402, 6004, CENTS - half))).outcome, "ignored_after_paid");
    assert.equal((await req(db)).paymentStatus, "paid");
  });

  it("TAS-636 (Grok point 3): after a full refund and a new payment, a partial refund keeps it paid", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 6005})).outcome, "paid");
    assert.equal((await webhook(db, child(6501, 6005, half))).outcome, "ignored_after_paid");
    assert.equal((await webhook(db, child(6502, 6005, CENTS - half))).outcome, "reversed_after_paid");
    // A clean new payment of the same request (not yet approved, so payable again).
    await db.collection("delegate_requests").doc("ren1").set({status: "pending"}, {merge: true});
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 6006})).outcome, "paid");
    let r = await req(db);
    assert.equal(r.partialReversals, undefined, "the old payment's partial refunds are gone");
    assert.equal((await webhook(db, child(6601, 6006, 100))).outcome, "ignored_after_paid");
    r = await req(db);
    assert.equal(r.paymentStatus, "paid");
    assert.deepEqual(Object.keys(r.partialReversals), ["6601"]);
  });

  it("TAS-636 (Grok point 4): a partial refund recorded before TAS-636 still counts", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal((await webhook(db, {success: true, id: 6007})).outcome, "paid");
    // Only laterPaymobEvent, as the old code wrote it.
    await db.collection("delegate_requests").doc("ren1").set({
      laterPaymobEvent: {transactionId: "6701", kind: "refund", ofTransaction: "6007", amountCents: half,
        partial: true},
    }, {merge: true});
    assert.equal((await webhook(db, child(6702, 6007, CENTS - half))).outcome, "reversed_after_paid");
    assert.equal((await req(db)).paymentStatus, "refunded");
  });

  it("paymobReversal reads the child and the parent shapes, and nothing else", () => {
    assert.deepEqual(paymob.paymobReversal(sampleObj({id: 9, is_refund: true, has_parent_transaction: true,
      parent_transaction: 8, amount_cents: 500})), {kind: "refund", parentTxId: "8", cents: 500});
    assert.deepEqual(paymob.paymobReversal(sampleObj({id: 9, is_void: true, has_parent_transaction: true,
      parent_transaction: {id: 7}})), {kind: "void", parentTxId: "7", cents: CENTS});
    assert.deepEqual(paymob.paymobReversal(sampleObj({id: 6, is_refunded: true, refunded_amount_cents: 300})),
      {kind: "refund", parentTxId: "6", cents: 300});
    assert.equal(paymob.paymobReversal(sampleObj({id: 5})), null);
    // A child without is_refund / is_void (e.g. a capture) is not a reversal.
    assert.equal(paymob.paymobReversal(sampleObj({id: 4, has_parent_transaction: true, parent_transaction: 3})), null);
  });

  it("void of a still-pending transaction marks the request failed", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const result = await webhook(db, {success: true, is_voided: true, id: 4003});
    assert.equal(result.outcome, "failed");
    assert.equal((await req(db)).paymentStatus, "failed");
    assert.equal((await req(db)).paymentError, "voided");
  });

  it("amount mismatch fails closed and does not activate anyone", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const result = await webhook(db, {success: true, amount_cents: 1, id: 5002});
    assert.equal(result.outcome, "rejected");
    const r = await req(db);
    assert.equal(r.paymentStatus, "failed");
    assert.equal(r.paymentError, "amount_mismatch");
    assert.equal(r.needsReview, true);
  });

  it("currency mismatch fails closed", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const result = await webhook(db, {success: true, currency: "USD", id: 5003});
    assert.equal(result.outcome, "rejected");
    assert.equal((await req(db)).paymentError, "currency_mismatch");
  });

  it("an awaiting request auto-expires after the 60-minute checkout TTL", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const later = new Date(AT.getTime() + 61 * 60 * 1000);
    const res = await jobs.expireAbandonedRenewals(db, later);
    assert.equal(res.expired, 1);
    const r = await req(db);
    assert.equal(r.paymentStatus, "expired");
    const cov = await db.doc("subscription_coverage/2027_H1_d1").get();
    assert.equal(cov.get("status"), "failed");
  });

  it("a late success after TTL expire still marks the original request paid", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    await jobs.expireAbandonedRenewals(db, new Date(AT.getTime() + 61 * 60 * 1000));
    assert.equal((await req(db)).paymentStatus, "expired");
    const result = await webhook(db, {success: true, id: 6001});
    assert.equal(result.outcome, "paid");
    assert.equal((await req(db)).paymentStatus, "paid");
  });

  it("the same request can be retried after failed or expired", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    await webhook(db, {success: false, id: 7001});
    assert.equal((await req(db)).paymentStatus, "failed");
    const again = await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    assert.equal(again.amountCents, CENTS);
    assert.equal((await req(db)).paymentStatus, "pending");
  });

  it("a second renewal is blocked while one is still awaiting payment", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    await seed({db, requestId: "ren2", quotedAt: AT});
    await assert.rejects(
      () => jobs.quoteSubscriptionRequest(db, "ren2", AT),
      (e) => e.reason === "already_covered",
    );
  });

  it("a stale awaiting request is released so a new renewal can be quoted", async () => {
    await jobs.quoteSubscriptionRequest(db, "ren1", AT);
    const later = new Date(AT.getTime() + 61 * 60 * 1000);
    await seed({db, requestId: "ren2", quotedAt: later});
    const quote = await jobs.quoteSubscriptionRequest(db, "ren2", later);
    assert.equal(quote.amountCents, CENTS);
    assert.equal((await req(db, "ren1")).paymentStatus, "expired");
  });

  it("a delegate cannot be included in two live requests", async () => {
    await seed({db, requestId: "renA", uids: ["d1", "d2"]});
    await seed({db, requestId: "renB", uids: ["d2", "d3"]});
    await jobs.quoteSubscriptionRequest(db, "renA", AT);
    await assert.rejects(
      () => jobs.quoteSubscriptionRequest(db, "renB", AT),
      (e) => e.reason === "already_covered",
    );
  });

  it("partial success: a deleted delegate is skipped and needsReview is set", async () => {
    await seed({db, requestId: "renP", uids: ["d1", "gone"]});
    // Remove the gone delegate doc only (registration stays so quote can pass).
    db._store.delete("organizations/org1/companies/co1/delegates/gone");
    await jobs.quoteSubscriptionRequest(db, "renP", AT);
    const result = await webhook(db, {
      success: true,
      id: 8001,
      amount_cents: CENTS * 2,
      order: {id: 5001, merchant_order_id: "renP"},
    });
    assert.equal(result.outcome, "paid");
    const r = await req(db, "renP");
    assert.equal(r.paymentStatus, "paid");
    assert.equal(r.needsReview, true);
    assert.equal(r.applyError, "partial_apply");
    assert.deepEqual(r.missingDelegateUids, ["gone"]);
  });

  it("isCheckoutInProgress refuses a double-tap within 20 seconds", () => {
    const now = new Date("2027-02-10T10:00:10.000Z");
    const fresh = {
      paymentStatus: "pending",
      paymobCheckout: {createdAt: new Date("2027-02-10T10:00:00.000Z")},
    };
    const stale = {
      paymentStatus: "pending",
      paymobCheckout: {createdAt: new Date("2027-02-10T09:59:00.000Z")},
    };
    assert.equal(paymob.isCheckoutInProgress(fresh, now), true);
    assert.equal(paymob.isCheckoutInProgress(stale, now), false);
  });
});
