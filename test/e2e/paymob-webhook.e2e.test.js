/**
 * TAS-590: the Paymob success path end to end on the Firestore emulator,
 * through handlePaymobWebhook with an HMAC-signed payload (fake secret, no
 * real keys). The tashil-dev test integration refuses every card
 * («Merchant Transaction Frequency»), so this is where success is proven.
 * npm run test:e2e:paymob-webhook
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const crypto = require("crypto");
const {deleteApp, getApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getFirestore, Timestamp} = require("../../functions/node_modules/firebase-admin/lib/firestore");

process.env.HOLDS_AUTHORITY_MODE = "authoritative";
const SECRET = "test-hmac-secret-not-real";
const AT = new Date("2027-02-10T10:00:00.000Z"); // 5 months left in 2027_H1: 416.67
const CENTS = 41667;
let db; let paymob; let hmac; let jobs;

const delPath = (uid) => `organizations/o590/companies/c590/delegates/${uid}`;
function obj(over = {}) {
  return {
    amount_cents: CENTS, created_at: "2027-02-10T10:00:00.000000", currency: "EGP", error_occured: false,
    has_parent_transaction: false, id: 1, integration_id: paymob.TASHIL_DEV_PAYMOB_INTEGRATION_ID,
    is_3d_secure: true, is_auth: false, is_capture: false, is_refunded: false, is_standalone_payment: true,
    is_voided: false, order: {id: 5001, merchant_order_id: "ren590"}, owner: 1, pending: false,
    source_data: {pan: "2346", sub_type: "MasterCard", type: "card"}, success: true, ...over,
  };
}
const sign = (o) => crypto.createHmac("sha512", SECRET).update(hmac.transactionPostHmacPayload(o)).digest("hex");
const hook = (over = {}, signature) => {
  const o = obj(over);
  return paymob.handlePaymobWebhook({obj: o, hmac: signature ?? sign(o), hmacSecret: SECRET, db,
    integrationIds: [paymob.TASHIL_DEV_PAYMOB_INTEGRATION_ID], now: AT});
};
const req = async () => (await db.doc("delegate_requests/ren590").get()).data();
const del = async () => (await db.doc(delPath("d590")).get()).data();

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  require("../../functions/lib/index.js");
  paymob = require("../../functions/lib/paymob_subscription.js");
  hmac = require("../../functions/lib/paymob_hmac.js");
  jobs = require("../../functions/lib/subscription_jobs.js");
  db = getFirestore();
  const T = Timestamp;
  await db.doc("users/sup590").set({role: "supervisor", organizationUID: "o590", companyUID: "c590"});
  await db.doc("organizations/o590").set({name: "O590"});
  await db.doc("organizations/o590/companies/c590").set({name: "C590"});
  await db.doc("delegate_requests/d590").set({requestType: "new_delegate", status: "approved",
    supervisorUid: "sup590", companyUID: "c590", organizationUID: "o590"});
  // An app delegate suspended by the expiry job (the period is unpaid).
  await db.doc(delPath("d590")).set({uid: "d590", fullName: "d590", status: "suspended",
    statusReason: "subscription_expired", organizationUID: "o590", companyUID: "c590", delegateSource: "app",
    holds: {subscription_expired: {at: "2027-01-16T00:05:00Z", by: "system", source: "suspendExpiredSubscriptions",
      periodCode: "2027_H1"}}, statusVersion: 1});
  await db.doc("delegate_requests/ren590").set({requestType: "renewal", status: "pending", paymentStatus: "pending",
    companyUID: "c590", organizationUID: "o590", supervisorUid: "sup590", periodCode: "2027_H1",
    coveredDelegateUids: ["d590"], items: [{uid: "d590", fee: 416.67, fullName: "d590"}], amountDue: 416.67,
    fee: 416.67, remainingMonths: 5, quotedAt: T.fromDate(AT), createdAt: T.fromDate(AT)});
  await jobs.quoteSubscriptionRequest(db, "ren590", AT);
});
test.after(async () => { await Promise.all(getApps().map((a) => deleteApp(a))); });

test("a wrong HMAC is refused with 401 and changes nothing", async () => {
  const r = await hook({id: 9001}, "0".repeat(128));
  assert.deepEqual(r, {status: 401, outcome: "invalid_hmac"});
  assert.equal((await req()).paymentStatus, "pending");
});

test("another integration id is refused", async () => {
  const r = await hook({id: 9002, integration_id: 123});
  assert.equal(r.outcome, "rejected_integration");
  assert.equal((await req()).paymentStatus, "pending");
});

test("a signed success pays the request, claims coverage and brings the delegate back", async () => {
  const r = await hook({id: 9003});
  assert.deepEqual(r, {status: 200, outcome: "paid"});
  const q = await req();
  assert.equal(q.paymentStatus, "paid");
  assert.equal(q.paymob.transactionId, "9003");
  assert.equal(q.amountPaid, CENTS / 100);
  assert.equal((await db.doc("subscription_coverage/2027_H1_d590").get()).get("status"), "paid");
  const d = await del();
  assert.equal(d.status, "active");
  assert.equal((d.holds || {}).subscription_expired, undefined);
});

test("the same success again is a duplicate; a later failed event does not unpay", async () => {
  assert.equal((await hook({id: 9003})).outcome, "duplicate");
  assert.equal((await hook({id: 9004, success: false})).outcome, "ignored_after_paid");
  assert.equal((await req()).paymentStatus, "paid");
  assert.equal((await del()).status, "active");
});

test("a full refund of the paying transaction unpays and suspends the delegate again", async () => {
  const r = await hook({id: 9005, is_refund: true, has_parent_transaction: true, parent_transaction: 9003});
  assert.equal(r.outcome, "reversed_after_paid");
  assert.equal((await req()).paymentStatus, "refunded");
  assert.equal((await db.doc("subscription_coverage/2027_H1_d590").get()).get("status"), "failed");
  assert.equal((await del()).status, "suspended");
});
