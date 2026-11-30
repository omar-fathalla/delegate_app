// TAS-588: a Paymob payment that crosses midnight (month change) is applied
// at its checkout's quote, the sweeper keeps a started checkout for its TTL,
// and money refused after the charge is recorded for a refund.
const {describe, it, beforeEach} = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("crypto");
const path = require("path");
const {MemoryFirestore, Timestamp} = require("./helpers/memory_firestore");

const hmac = require(path.join(__dirname, "../lib/paymob_hmac.js"));
const paymob = require(path.join(__dirname, "../lib/paymob_subscription.js"));
const jobs = require(path.join(__dirname, "../lib/subscription_jobs.js"));
const logic = require(path.join(__dirname, "../lib/subscription_logic.js"));

const SECRET = "test-hmac-secret-not-real";
const INTEGRATION = paymob.TASHIL_DEV_PAYMOB_INTEGRATION_ID;
const REQ = "ren1";
const ATTEMPT = "1800000000001_midnight1";

// Cairo is UTC+2 in winter, UTC+3 in summer.
const JAN31_2350 = new Date("2027-01-31T21:50:00Z");
const FEB1_0005 = new Date("2027-01-31T22:05:00Z");
const FEB1_0000 = new Date("2027-01-31T22:00:00Z");
const JAN31_2100 = new Date("2027-01-31T19:00:00Z");
const JUN30_2350 = new Date("2027-06-30T20:50:00Z");
const JUL1_0005 = new Date("2027-06-30T21:05:00Z");

function sampleObj(overrides = {}) {
  return {
    amount_cents: 0, created_at: "2027-01-31T23:50:00.000000", currency: "EGP", error_occured: false,
    has_parent_transaction: false, id: 7001, integration_id: INTEGRATION, is_3d_secure: true,
    is_auth: false, is_capture: false, is_refunded: false, is_standalone_payment: true, is_voided: false,
    order: {id: 6001, merchant_order_id: paymob.buildPaymobSpecialReference(REQ, ATTEMPT)},
    owner: 302852, pending: false, source_data: {pan: "2346", sub_type: "MasterCard", type: "card"},
    success: true, ...overrides,
  };
}

function hook(db, obj, now) {
  const sig = crypto.createHmac("sha512", SECRET).update(hmac.transactionPostHmacPayload(obj)).digest("hex");
  return paymob.handlePaymobWebhook({obj, hmac: sig, hmacSecret: SECRET, integrationIds: [INTEGRATION], db, now});
}

/** A renewal checked out at `checkoutAt`: quote persisted, attempt stored like createSubscriptionCheckout. */
async function checkout(db, checkoutAt, periodCode, attemptFields = {}) {
  await db.doc("users/sup1").set({role: "supervisor", organizationUID: "org1", companyUID: "co1"});
  await db.doc("users/sa1").set({role: "super-admin", organizationUID: "org1"});
  await db.doc("organizations/org1/companies/co1").set({name: "شركة الاختبار"});
  await db.collection("delegate_requests").doc("d1").set({
    requestType: "new_delegate", status: "approved", supervisorUid: "sup1", companyUID: "co1", organizationUID: "org1",
  });
  await db.doc("organizations/org1/companies/co1/delegates/d1").set({uid: "d1", fullName: "d1", status: "active"});
  await db.collection("delegate_requests").doc(REQ).set({
    requestType: "renewal", status: "pending", paymentStatus: "pending", companyUID: "co1",
    organizationUID: "org1", supervisorUid: "sup1", periodCode, coveredDelegateUids: ["d1"],
    createdAt: Timestamp.fromDate(checkoutAt),
    paymobCheckout: {attemptId: ATTEMPT, createdAt: Timestamp.fromDate(checkoutAt)},
  });
  const quote = await jobs.quoteSubscriptionRequest(db, REQ, checkoutAt);
  await db.collection("delegate_requests").doc(REQ).collection("paymob_checkout_attempts").doc(ATTEMPT).set({
    attemptId: ATTEMPT, amountCents: quote.amountCents, periodCode: quote.periodCode,
    remainingMonths: quote.remainingMonths, items: quote.items.map((i) => ({uid: i.uid, fee: i.fee})),
    quotedAt: Timestamp.fromDate(checkoutAt), createdAt: Timestamp.fromDate(checkoutAt), ...attemptFields,
  });
  return quote;
}

const req = async (db) => (await db.collection("delegate_requests").doc(REQ).get()).data();

describe("Paymob payment across midnight (TAS-588)", () => {
  let db;
  beforeEach(() => {
    db = new MemoryFirestore();
  });

  it("checkout 31/1 23:50, paid 1/2 00:05: paid at the checkout's amount, quote unchanged", async () => {
    const q = await checkout(db, JAN31_2350, "2027_H1");
    assert.equal(q.remainingMonths, 6);
    const r = await hook(db, sampleObj({amount_cents: q.amountCents}), FEB1_0005);
    assert.equal(r.outcome, "paid");
    const d = await req(db);
    assert.equal(d.paymentStatus, "paid");
    assert.equal(d.remainingMonths, 6, "not the 5 months of February");
    assert.equal(Math.round(d.amountDue * 100), q.amountCents);
    assert.equal(d.amountPaid * 100, q.amountCents);
  });

  it("a different amount than the attempt is still amount_mismatch, with a refund record", async () => {
    const q = await checkout(db, JAN31_2350, "2027_H1");
    const r = await hook(db, sampleObj({amount_cents: q.amountCents - 100}), FEB1_0005);
    assert.equal(r.outcome, "rejected");
    assert.equal((await req(db)).paymentError, "amount_mismatch");
    const s = (await db.collection("paymob_superseded_payments").doc("7001").get()).data();
    assert.equal(s.needs_refund, true);
    assert.equal(s.reason, "amount_mismatch");
  });

  it("a period that ended (30/6 -> 1/7) is refused period_mismatch and recorded for a refund", async () => {
    const q = await checkout(db, JUN30_2350, "2027_H1");
    const r = await hook(db, sampleObj({amount_cents: q.amountCents}), JUL1_0005);
    assert.equal(r.outcome, "rejected");
    assert.equal((await req(db)).paymentError, "period_mismatch");
    const s = (await db.collection("paymob_superseded_payments").doc("7001").get()).data();
    assert.equal(s.reason, "period_mismatch");
  });

  it("an attempt older than the limit, or one without quotedAt, keeps the payment-time quote", async () => {
    const q = await checkout(db, JAN31_2100, "2027_H1");
    const r = await hook(db, sampleObj({amount_cents: q.amountCents}), FEB1_0005); // 3h later
    assert.equal(r.outcome, "rejected");
    assert.equal((await req(db)).paymentError, "amount_mismatch");
    const db2 = new MemoryFirestore();
    const q2 = await checkout(db2, JAN31_2350, "2027_H1", {quotedAt: null, periodCode: null});
    assert.equal((await hook(db2, sampleObj({amount_cents: q2.amountCents}), FEB1_0005)).outcome, "rejected");
    assert.equal(await jobs.attemptQuoteTime(db2, {requestId: REQ, attemptId: ATTEMPT, paidAt: FEB1_0005})
      .then((x) => x.at.getTime()), FEB1_0005.getTime());
  });

  it("the sweeper keeps a started checkout for its TTL across midnight", () => {
    const data = {paymentStatus: "pending", periodCode: "2027_H1", quotedAt: JAN31_2350,
      paymobCheckout: {createdAt: JAN31_2350}};
    assert.equal(logic.isAwaitingPaymentExpired(data, FEB1_0000), false);
    assert.equal(logic.isAwaitingPaymentExpired(data, new Date(JAN31_2350.getTime() + 61 * 60 * 1000)), true);
    // No checkout yet: the quote still expires at the month end.
    assert.equal(logic.isAwaitingPaymentExpired({paymentStatus: "pending", periodCode: "2027_H1",
      quotedAt: JAN31_2350}, FEB1_0000), true);
  });

  it("the sweeper at 00:00 does not expire it, and the 00:05 webhook pays", async () => {
    const q = await checkout(db, JAN31_2350, "2027_H1");
    await jobs.expireAbandonedRenewals(db, FEB1_0000);
    assert.equal((await req(db)).paymentStatus, "pending");
    assert.equal((await hook(db, sampleObj({amount_cents: q.amountCents}), FEB1_0005)).outcome, "paid");
  });

  // Grok review 2 on TAS-588.
  it("(a) a delegate swapped after the checkout (same count) is refused delegates_changed", async () => {
    const q = await checkout(db, JAN31_2350, "2027_H1");
    await db.collection("delegate_requests").doc("d2").set({requestType: "new_delegate", status: "approved",
      supervisorUid: "sup1", companyUID: "co1", organizationUID: "org1"});
    await db.collection("delegate_requests").doc(REQ).update({coveredDelegateUids: ["d2"]});
    const r = await hook(db, sampleObj({amount_cents: q.amountCents}), FEB1_0005);
    assert.equal(r.outcome, "rejected");
    assert.equal((await req(db)).paymentError, "delegates_changed");
    assert.equal((await db.collection("paymob_superseded_payments").doc("7001").get()).data().reason,
      "delegates_changed");
  });

  it("(b) the refund record is written with the payment; a retried webhook re-sends a lost alert", async () => {
    const q = await checkout(db, JAN31_2350, "2027_H1");
    const obj = sampleObj({amount_cents: q.amountCents - 100});
    assert.equal((await hook(db, obj, FEB1_0005)).outcome, "rejected");
    assert.equal((await db.collection("paymob_superseded_payments").doc("7001").get()).data().needs_refund, true);
    // The alert was lost (e.g. the function died after the transaction).
    await db.collection("admin_alerts").doc("7001").delete();
    assert.equal((await hook(db, obj, FEB1_0005)).outcome, "duplicate");
    const alert = (await db.collection("admin_alerts").doc("7001").get()).data();
    assert.equal(alert.needs_refund, true);
    assert.equal(alert.reason, "amount_mismatch");
  });

  it("(d) a Paymob refund of the refused payment closes its needs_refund", async () => {
    const q = await checkout(db, JAN31_2350, "2027_H1");
    assert.equal((await hook(db, sampleObj({amount_cents: q.amountCents - 100}), FEB1_0005)).outcome, "rejected");
    await hook(db, sampleObj({id: 7101, amount_cents: q.amountCents - 100, is_refund: true,
      has_parent_transaction: true, parent_transaction: 7001}), FEB1_0005);
    assert.equal((await db.collection("paymob_superseded_payments").doc("7001").get()).data().needs_refund, false);
  });

  it("the refused-payment alert names the reason, a superseded one keeps its text", () => {
    const alert = require(path.join(__dirname, "../lib/paymob_superseded_alert.js"));
    assert.match(alert.refusedReasonText("period_mismatch"), /الفترة|فترة/);
    assert.equal(alert.refusedReasonText("x_unknown"), "x_unknown");
  });
});
