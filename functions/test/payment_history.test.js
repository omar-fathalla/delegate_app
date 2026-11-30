"use strict";

/**
 * TAS-591: company payment history (company_payment_history).
 * In-memory Firestore + HMAC-signed fake webhooks; no real Paymob keys.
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
const history = require(path.join(__dirname, "../lib/payment_history.js"));

const SECRET = "test-hmac-secret-not-real";
const AT = new Date("2027-02-10T10:00:00.000Z"); // 5 months left, 416.67 per delegate
const CENTS = 41667;
const REQ = "ren1";
const A1 = "1798000000000_aaa111";
const A2 = "1798000060000_bbb222";

function ref(attemptId) {
  return attemptId ? `${REQ}${paymob.PAYMOB_SPECIAL_REF_DELIMITER}${attemptId}` : REQ;
}

function sampleObj(overrides = {}, attemptId = A1) {
  return {
    amount_cents: CENTS,
    created_at: "2027-02-10T10:00:00.000000",
    currency: "EGP",
    error_occured: false,
    has_parent_transaction: false,
    id: 1001,
    integration_id: paymob.TASHIL_DEV_PAYMOB_INTEGRATION_ID,
    is_3d_secure: true,
    is_auth: false,
    is_capture: false,
    is_refunded: false,
    is_standalone_payment: true,
    is_voided: false,
    order: {id: 5001, merchant_order_id: ref(attemptId)},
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

async function webhook(db, overrides = {}, attemptId = A1) {
  const obj = sampleObj(overrides, attemptId);
  return paymob.handlePaymobWebhook({obj, hmac: sign(obj), hmacSecret: SECRET, db, now: AT});
}

async function seed(db, {companyUID = "co1", currentAttempt = A1} = {}) {
  await db.doc("users/sup1").set({role: "supervisor", name: "مشرف واحد", companyUID, organizationUID: "org1"});
  await db.doc("users/sup2").set({role: "supervisor", name: "مشرف تاني", companyUID, organizationUID: "org1"});
  await db.collection("delegate_requests").doc("d1").set({
    requestType: "new_delegate", status: "approved", supervisorUid: "sup1",
    companyUID, organizationUID: "org1",
  });
  await db.doc(`organizations/org1/companies/${companyUID}/delegates/d1`).set({
    uid: "d1", fullName: "مندوب واحد", status: "active",
  });
  await db.collection("delegate_requests").doc(REQ).set({
    requestType: "renewal",
    status: "pending",
    paymentStatus: "pending",
    companyUID,
    companyName: "شركة تجربة",
    organizationUID: "org1",
    supervisorUid: "sup1",
    periodCode: "2027_H1",
    coveredDelegateUids: ["d1"],
    items: [{uid: "d1", fee: 416.67, fullName: "مندوب واحد"}],
    amountDue: 416.67,
    fee: 416.67,
    remainingMonths: 5,
    quotedAt: Timestamp.fromDate(AT),
    createdAt: Timestamp.fromDate(AT),
    paymobCheckout: {attemptId: currentAttempt, createdAt: Timestamp.fromDate(AT), amountCents: CENTS},
  });
  for (const a of [A1, A2]) {
    await db.collection("delegate_requests").doc(REQ).collection("paymob_checkout_attempts").doc(a).set({
      attemptId: a, specialReference: ref(a), amountCents: CENTS,
    });
  }
}

async function entry(db, attemptId = A1) {
  return (await db.collection(history.PAYMENT_HISTORY).doc(`${REQ}_${attemptId}`).get()).data();
}

async function checkout(db, attemptId, callerUid = "sup1", requestId = REQ) {
  // Same call shape as createSubscriptionCheckout: the request is read inside
  // the transaction, never from a stale snapshot.
  const payload = {attemptId, specialReference: `${requestId}__${attemptId}`, amountCents: CENTS};
  await history.recordCheckoutAttempt(db, {
    requestId, attemptId, callerUid, amountCents: CENTS,
    remainingMonths: 5, periodCode: "2027_H1", now: AT,
    requestUpdate: {paymobCheckout: {...payload, createdAt: Timestamp.fromDate(AT)}},
    attemptDoc: {path: "paymob_checkout_attempts", data: payload},
  });
}

describe("nextHistoryStatus", () => {
  const tx = (o) => ({kind: "transaction", txId: "t", amountCents: 1, currency: "EGP", at: AT, success: false, ...o});
  it("success pays an open attempt", () => {
    assert.equal(history.nextHistoryStatus("pending", tx({success: true})), "paid");
    assert.equal(history.nextHistoryStatus("", tx({success: true})), "paid");
    assert.equal(history.nextHistoryStatus("failed", tx({success: true})), "paid");
  });
  it("a failure never overwrites money that moved", () => {
    for (const s of ["paid", "superseded", "refunded", "voided"]) {
      assert.equal(history.nextHistoryStatus(s, tx({success: false})), s);
    }
    assert.equal(history.nextHistoryStatus("pending", tx({success: false})), "failed");
  });
  it("only a real refund / void reverses a payment", () => {
    assert.equal(history.nextHistoryStatus("paid", tx({isRefunded: true})), "refunded");
    assert.equal(history.nextHistoryStatus("paid", tx({isVoided: true})), "voided");
    assert.equal(history.nextHistoryStatus("superseded", tx({isRefunded: true})), "refunded");
    assert.equal(history.nextHistoryStatus("pending", tx({isVoided: true})), "failed");
  });
  it("a late success does not undo a refund that arrived first", () => {
    assert.equal(history.nextHistoryStatus("refunded", tx({success: true})), "refunded");
  });
  it("terminal reasons and replaced close only an open attempt", () => {
    assert.equal(history.nextHistoryStatus("pending", {kind: "terminal", reason: "staff_rejected"}), "rejected");
    assert.equal(history.nextHistoryStatus("pending", {kind: "terminal", reason: "expired"}), "expired");
    assert.equal(history.nextHistoryStatus("paid", {kind: "terminal", reason: "expired"}), "paid");
    assert.equal(history.nextHistoryStatus("pending", {kind: "replaced"}), "replaced");
    assert.equal(history.nextHistoryStatus("failed", {kind: "replaced"}), "failed");
  });
});

describe("company payment history (webhook + checkout)", () => {
  let db;
  beforeEach(async () => {
    db = new MemoryFirestore();
    db._now = () => AT;
    await seed(db);
  });

  it("checkout writes a pending entry owned by the company, with who started it", async () => {
    await checkout(db, A1);
    const e = await entry(db);
    assert.equal(e.status, "pending");
    assert.equal(e.companyUID, "co1");
    assert.equal(e.organizationUID, "org1");
    assert.equal(e.requestType, "renewal");
    assert.equal(e.amountCents, CENTS);
    assert.equal(e.periodCode, "2027_H1");
    assert.deepEqual(e.delegateUids, ["d1"]);
    assert.deepEqual(e.delegateNames, ["مندوب واحد"]);
    assert.equal(e.delegateCount, 1);
    assert.deepEqual(e.initiatedBy, {uid: "sup1", name: "مشرف واحد", role: "supervisor"});
  });

  it("a second checkout on the same request marks the earlier attempt replaced", async () => {
    await checkout(db, A1);
    await checkout(db, A2, "sup2");
    assert.equal((await entry(db, A1)).status, "replaced");
    const e2 = await entry(db, A2);
    assert.equal(e2.status, "pending");
    assert.equal(e2.initiatedBy.uid, "sup2");
  });

  it("paid webhook marks the entry paid, inside the payment transaction", async () => {
    await checkout(db, A1);
    assert.equal((await webhook(db, {id: 3001})).outcome, "paid");
    const e = await entry(db);
    assert.equal(e.status, "paid");
    assert.equal(e.paymobTransactionId, "3001");
    assert.equal(e.paymobOrderId, "5001");
    assert.equal(e.transactions["3001"].kind, "payment");
    assert.ok(e.paidAt);
  });

  it("the entry is complete even when the checkout write never landed", async () => {
    assert.equal((await webhook(db, {id: 3002})).outcome, "paid");
    const e = await entry(db);
    assert.equal(e.status, "paid");
    assert.equal(e.companyUID, "co1");
    assert.equal(e.delegateCount, 1);
  });

  it("failed then paid on the same attempt ends paid", async () => {
    await checkout(db, A1);
    assert.equal((await webhook(db, {id: 3101, success: false})).outcome, "failed");
    assert.equal((await entry(db)).status, "failed");
    // The request is failed now; Paymob's page lets the card be retried on the same attempt.
    await db.collection("delegate_requests").doc(REQ).update({paymentStatus: "pending"});
    assert.equal((await webhook(db, {id: 3102})).outcome, "paid");
    const e = await entry(db);
    assert.equal(e.status, "paid");
    assert.deepEqual(Object.keys(e.transactions).sort(), ["3101", "3102"]);
  });

  it("a plain failure after paid (ignored_after_paid, kind failed) keeps it paid", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3201});
    assert.equal((await webhook(db, {id: 3202, success: false})).outcome, "ignored_after_paid");
    const e = await entry(db);
    assert.equal(e.status, "paid");
    assert.equal(e.transactions["3202"].kind, "failed");
    assert.equal(e.refundedAt, undefined);
  });

  // Paymob refund / void callbacks in their real shape (TAS-591 review 2.1):
  // a NEW child transaction with is_refund / is_void, has_parent_transaction
  // and parent_transaction, reporting success: true.
  const refundChild = (id, parent, cents = CENTS, kind = "is_refund") => ({
    id, [kind]: true, has_parent_transaction: true, parent_transaction: parent,
    success: true, amount_cents: cents,
  });

  it("a full refund (child transaction) after paid marks it refunded", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3301});
    assert.equal((await webhook(db, refundChild(3302, 3301))).outcome, "reversed_after_paid");
    const e = await entry(db);
    assert.equal(e.status, "refunded");
    assert.ok(e.refundedAt);
    assert.equal(e.refundedAmountCents, CENTS);
    assert.equal(e.paymobTransactionId, "3301");
    assert.equal(e.transactions["3302__refund"].kind, "refund");
  });

  it("a void (child transaction) after paid marks it voided", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3311});
    assert.equal((await webhook(db, refundChild(3312, 3311, CENTS, "is_void"))).outcome, "reversed_after_paid");
    assert.equal((await entry(db)).status, "voided");
  });

  it("a refund callback on the original transaction marks it refunded", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3321});
    const r = await webhook(db, {id: 3321, is_refunded: true, refunded_amount_cents: CENTS});
    assert.equal(r.outcome, "reversed_after_paid");
    assert.equal((await entry(db)).status, "refunded");
  });

  it("the same refund twice (child, then callback on the original) changes nothing more", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3331});
    await webhook(db, refundChild(3332, 3331));
    const before = await entry(db);
    const r = await webhook(db, {id: 3331, is_refunded: true, refunded_amount_cents: CENTS});
    assert.equal(r.outcome, "already_reversed");
    assert.deepEqual(await entry(db), before);
  });

  it("a partial refund keeps it paid and records the refunded amount", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3341});
    assert.equal((await webhook(db, refundChild(3342, 3341, 10000))).outcome, "ignored_after_paid");
    const e = await entry(db);
    assert.equal(e.status, "paid");
    assert.equal(e.refundedAmountCents, 10000);
  });

  it("a replayed webhook does not change the entry", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3401});
    const before = await entry(db);
    assert.equal((await webhook(db, {id: 3401})).outcome, "duplicate");
    assert.deepEqual(await entry(db), before);
  });

  it("amount mismatch: the card was charged, so it is under review (not a failure)", async () => {
    await checkout(db, A1);
    assert.equal((await webhook(db, {id: 3501, amount_cents: 100})).outcome, "rejected");
    const e = await entry(db);
    assert.equal(e.status, "under_review");
    assert.equal(e.failureReason, "amount_mismatch");
    assert.equal(e.amountCents, 100);
    assert.equal(e.paymobTransactionId, "3501");
  });

  it("checkout writes the request pointer and attempt doc in the same transaction", async () => {
    await checkout(db, A1);
    const r = (await db.collection("delegate_requests").doc(REQ).get()).data();
    assert.equal(r.paymobCheckout.attemptId, A1);
    const a = await db.collection("delegate_requests").doc(REQ).collection("paymob_checkout_attempts").doc(A1).get();
    assert.equal(a.exists, true);
  });

  it("the previous attempt is read from the request inside the transaction", async () => {
    await checkout(db, A1);
    await checkout(db, A2, "sup2");
    const A3 = "1798000120000_ccc333";
    await checkout(db, A3, "sup1");
    assert.equal((await entry(db, A1)).status, "replaced");
    assert.equal((await entry(db, A2)).status, "replaced");
    assert.equal((await entry(db, A3)).status, "pending");
  });

  it("a success on an older attempt is superseded, and its refund (child) marks it refunded", async () => {
    await checkout(db, A1);
    await checkout(db, A2);
    assert.equal((await webhook(db, {id: 3601}, A1)).outcome, "superseded_needs_refund");
    assert.equal((await entry(db, A1)).status, "superseded");
    const alertsBefore = (await db.collection("paymob_superseded_payments").get()).size;
    assert.equal((await webhook(db, refundChild(3602, 3601), A1)).outcome, "ignored_stale_attempt");
    assert.equal((await entry(db, A1)).status, "refunded");
    assert.equal((await entry(db, A2)).status, "pending");
    // The refund child is not a new superseded payment needing a refund.
    assert.equal((await db.collection("paymob_superseded_payments").get()).size, alertsBefore);
  });

  it("TAS-614: only the callback on the original (superseded) transaction marks it refunded", async () => {
    await checkout(db, A1);
    await checkout(db, A2);
    await webhook(db, {id: 3701}, A1);
    assert.equal((await entry(db, A1)).status, "superseded");
    await webhook(db, {id: 3701, is_refunded: true, refunded_amount_cents: CENTS}, A1);
    const e = await entry(db, A1);
    assert.equal(e.status, "refunded");
    assert.equal(e.refundedAmountCents, CENTS);
    assert.equal(e.transactions["3701"].kind, "payment");
    assert.equal(e.transactions["3701__refund"].kind, "refund");
  });

  it("TAS-614: a partial refund of a superseded payment keeps it superseded", async () => {
    await checkout(db, A1);
    await checkout(db, A2);
    await webhook(db, {id: 3711}, A1);
    await webhook(db, refundChild(3712, 3711, 10000), A1);
    const e = await entry(db, A1);
    assert.equal(e.status, "superseded");
    assert.equal(e.refundedAmountCents, 10000);
  });

  it("TAS-614: two partial refunds add up, and the parent callback does not double count", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3721});
    await webhook(db, refundChild(3722, 3721, 10000));
    await webhook(db, refundChild(3723, 3721, 15000));
    let e = await entry(db);
    assert.equal(e.status, "paid");
    assert.equal(e.refundedAmountCents, 25000);
    // Paymob's callback on the original carries the cumulative amount.
    await webhook(db, {id: 3721, is_refunded: true, refunded_amount_cents: 25000});
    e = await entry(db);
    assert.equal(e.refundedAmountCents, 25000);
  });

  it("TAS-614: refundedTotal sums children, uses the cumulative callback as a floor", () => {
    const t = (kind, cents, cumulative = false) => ({kind, reversalCents: cents, cumulative});
    assert.equal(history.refundedTotal({a: t("refund", 100), b: t("refund", 50)}), 150);
    assert.equal(history.refundedTotal({a: t("refund", 100), p: t("refund", 300, true)}), 300);
    assert.equal(history.refundedTotal({a: t("refund", 100), b: t("refund", 100), p: t("refund", 200, true)}), 200);
    assert.equal(history.refundedTotal({x: {kind: "payment", amountCents: 999}}), 0);
  });

  it("TAS-635: a second, larger cumulative callback on a superseded payment raises the refunded amount", async () => {
    await checkout(db, A1);
    await checkout(db, A2);
    await webhook(db, {id: 3801}, A1);
    await webhook(db, {id: 3801, is_refunded: true, refunded_amount_cents: 10000}, A1);
    let e = await entry(db, A1);
    assert.equal(e.status, "superseded");
    assert.equal(e.refundedAmountCents, 10000);
    await webhook(db, {id: 3801, is_refunded: true, refunded_amount_cents: 20000}, A1);
    e = await entry(db, A1);
    assert.equal(e.refundedAmountCents, 20000);
    // A smaller or equal one changes nothing.
    await webhook(db, {id: 3801, is_refunded: true, refunded_amount_cents: 15000}, A1);
    assert.equal((await entry(db, A1)).refundedAmountCents, 20000);
  });

  it("TAS-635: an entry refunded before TAS-614 (no reversalCents) never goes down", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3811});
    const ref = db.collection(history.PAYMENT_HISTORY).doc(`${REQ}_${A1}`);
    const cur = (await ref.get()).data();
    await ref.set({...cur, refundedAmountCents: 30000,
      transactions: {...cur.transactions, "3810__refund": {kind: "refund", amountCents: 30000, currency: "EGP"}}});
    await webhook(db, refundChild(3812, 3811, 5000));
    assert.equal((await entry(db)).refundedAmountCents, 30000);
  });

  // TAS-636 (user decision 30 Nov): partial refunds that add up to the
  // payment are a full refund (was: kept paid, TAS-635).
  it("TAS-636: two partial refunds that add up to the payment mark it refunded", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3821});
    assert.equal((await webhook(db, refundChild(3822, 3821, 20000))).outcome, "ignored_after_paid");
    assert.equal((await entry(db)).status, "paid");
    assert.equal((await webhook(db, refundChild(3823, 3821, CENTS - 20000))).outcome, "reversed_after_paid");
    const e = await entry(db);
    assert.equal(e.status, "refunded");
    assert.ok(e.refundedAt);
    assert.equal(e.refundedAmountCents, CENTS);
  });

  it("TAS-636 (Grok point 1): a cumulative callback on the original that completes the refund marks it refunded", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 3831});
    const half = Math.floor(CENTS / 2);
    assert.equal((await webhook(db, {id: 3831, is_refunded: true, refunded_amount_cents: half})).outcome,
      "ignored_after_paid");
    assert.equal((await entry(db)).status, "paid");
    assert.equal((await webhook(db, {id: 3831, is_refunded: true, refunded_amount_cents: half})).outcome,
      "duplicate", "the same cumulative amount again");
    assert.equal((await webhook(db, {id: 3831, is_refunded: true, refunded_amount_cents: CENTS})).outcome,
      "reversed_after_paid");
    const e = await entry(db);
    assert.equal(e.status, "refunded");
    assert.ok(e.refundedAt);
    assert.equal(e.refundedAmountCents, CENTS);
  });

  it("a failure on an older attempt is written on that attempt", async () => {
    await checkout(db, A1);
    await checkout(db, A2);
    await webhook(db, {id: 3701, success: false}, A1);
    // A real card try on the old page is shown as a failure, not hidden as replaced.
    assert.equal((await entry(db, A1)).status, "failed");
    assert.equal((await entry(db, A1)).transactions["3701"].kind, "failed");
  });

  it("legacy reference without an attempt gets a tx-keyed entry", async () => {
    assert.equal((await webhook(db, {id: 3801}, "")).outcome, "paid");
    const e = (await db.collection(history.PAYMENT_HISTORY).doc(`${REQ}_tx_3801`).get()).data();
    assert.equal(e.status, "paid");
    assert.equal(e.companyUID, "co1");
  });

  it("staff rejection and expiry close the open attempt", async () => {
    await checkout(db, A1);
    await jobs.finalizeTerminalRenewal(db, REQ, "staff_rejected");
    const e = await entry(db);
    assert.equal(e.status, "rejected");
    assert.equal(e.closedReason, "staff_rejected");
  });

  it("expireAbandonedRenewals closes the attempt as expired", async () => {
    await checkout(db, A1);
    await jobs.expireAbandonedRenewals(db, new Date("2027-04-01T10:00:00.000Z"));
    assert.equal((await entry(db)).status, "expired");
  });

  it("a rejected / cancelled new_delegate request closes its open attempt", async () => {
    await db.collection("delegate_requests").doc("nd1").set({
      requestType: "new_delegate", status: "pending", paymentStatus: "pending",
      companyUID: "co1", organizationUID: "org1", supervisorUid: "sup1", fullName: "مندوب جديد",
    });
    await checkout(db, A1, "sup1", "nd1");
    const id = `nd1_${A1}`;
    assert.equal((await db.collection(history.PAYMENT_HISTORY).doc(id).get()).get("status"), "pending");
    assert.equal(await history.closeOpenHistoryForRequest(db, "nd1", "staff_rejected", AT), 1);
    const e = (await db.collection(history.PAYMENT_HISTORY).doc(id).get()).data();
    assert.equal(e.status, "rejected");
    assert.deepEqual(e.delegateNames, ["مندوب جديد"]);
    // A second call does nothing.
    assert.equal(await history.closeOpenHistoryForRequest(db, "nd1", "cancelled", AT), 0);
  });

  it("closing never touches a paid attempt", async () => {
    await checkout(db, A1);
    await webhook(db, {id: 4101});
    assert.equal(await history.closeOpenHistoryForRequest(db, REQ, "cancelled", AT), 0);
    assert.equal((await entry(db)).status, "paid");
  });

  it("an abandoned checkout of any type expires after the TTL, and a late success still wins", async () => {
    await db.collection("delegate_requests").doc("nd2").set({
      requestType: "new_delegate", status: "pending", paymentStatus: "pending",
      companyUID: "co1", organizationUID: "org1", supervisorUid: "sup1",
    });
    await checkout(db, A1, "sup1", "nd2");
    const ttl = 60 * 60 * 1000;
    assert.equal(await history.expireStaleHistoryAttempts(db, new Date(AT.getTime() + ttl - 1), ttl), 0);
    assert.equal(await history.expireStaleHistoryAttempts(db, new Date(AT.getTime() + ttl), ttl), 1);
    assert.equal((await db.collection(history.PAYMENT_HISTORY).doc(`nd2_${A1}`).get()).get("status"), "expired");
    assert.equal(history.nextHistoryStatus("expired", {
      kind: "transaction", txId: "t", success: true, amountCents: 1, currency: "EGP", at: AT,
    }), "paid");
  });

  it("no entry without a company (nobody could read it)", async () => {
    await db.collection("delegate_requests").doc(REQ).update({companyUID: ""});
    await webhook(db, {id: 3901});
    assert.equal((await db.collection(history.PAYMENT_HISTORY).get()).size, 0);
  });
});
