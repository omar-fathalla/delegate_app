/**
 * TAS-984: «محتاج مراجعة». The decision on a paid request is the server's
 * (resolveNeedsReviewRequest): no client, the super admin included, writes
 * needsReview or reviewResolution on delegate_requests, and the company's
 * credit (company_billing/{c}/credits) is read by the super admin only and
 * written by nobody from a client.
 *
 *   bash scripts/emulators_exec.sh --only firestore --project demo-tas984 \
 *     "node --test test/rules/tas984-needs-review.test.js"
 *   (or: npm run test:rules:tas984)
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {doc, getDoc, getDocs, updateDoc, setDoc, collection, query, where} = require("firebase/firestore");

const PROJECT_ID = "demo-tas984";
const CO = "seed-fake-tas984-co";
const REQ = {
  requestType: "new_delegate", status: "pending", paymentMethod: "paymob", paymentStatus: "paid",
  companyUID: CO, organizationUID: "seed-fake-tas984-org", needsReview: true,
  autoApproveBlocked: "delegate_deleted", paymob: {transactionId: "t1", amountCents: 41667},
};

describe("TAS-984 needs-review decision is server-only", () => {
  let env;
  const as = (uid, claims = {}) =>
    env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}, ...claims}).firestore();
  const sa = () => as("sa", {role: "super-admin"});
  const acc = () => as("acc", {role: "accountant"});

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
    });
  });
  after(async () => env.cleanup());

  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc("users/sa").set({role: "super-admin"});
      await db.doc("users/acc").set({role: "accountant"});
      await db.doc("delegate_requests/r1").set(REQ);
      await db.doc(`company_billing/${CO}`).set({balanceCents: 0, creditBalanceCents: 41667});
      await db.doc(`company_billing/${CO}/credits/r1`).set({requestId: "r1", amountCents: 41667});
    });
  });

  test("the super admin cannot clear needsReview from the client", async () => {
    await assertFails(updateDoc(doc(sa(), "delegate_requests/r1"), {needsReview: false}));
  });

  test("the super admin cannot forge a reviewResolution from the client", async () => {
    await assertFails(updateDoc(doc(sa(), "delegate_requests/r1"),
      {reviewResolution: {action: "refunded", byUid: "sa"}}));
  });

  test("an accountant cannot write the decision either", async () => {
    await assertFails(updateDoc(doc(acc(), "delegate_requests/r1"), {reviewResolution: {action: "credit"}}));
    await assertFails(updateDoc(doc(acc(), "delegate_requests/r1"), {needsReview: false}));
  });

  test("the super admin's needsReview query on the top-level collection is allowed", async () => {
    await assertSucceeds(getDocs(query(collection(sa(), "delegate_requests"), where("needsReview", "==", true))));
  });

  test("company credit: super admin reads, accountant does not, no client writes", async () => {
    await assertSucceeds(getDoc(doc(sa(), `company_billing/${CO}/credits/r1`)));
    await assertFails(getDoc(doc(acc(), `company_billing/${CO}/credits/r1`)));
    await assertFails(setDoc(doc(sa(), `company_billing/${CO}/credits/r2`), {amountCents: 1}));
    await assertFails(updateDoc(doc(sa(), `company_billing/${CO}`), {creditBalanceCents: 999999}));
  });
});
