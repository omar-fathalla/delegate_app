/**
 * TAS-591: company_payment_history (read: that company's staff by claims; write: server only).
 * Emulator: npm run test:rules:payment-history
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {collection, doc, getDoc, getDocs, query, where, orderBy, limit, setDoc, updateDoc, deleteDoc,
  getAggregateFromServer, sum, count} = require("firebase/firestore");

const PROJECT_ID = "demo-payment-history";
const C1 = "co1";
const C2 = "co2"; // another company in the same chain
const ENTRY = (companyUID, status = "paid") => ({
  companyUID,
  organizationUID: "org1",
  requestId: "ren1",
  attemptId: "1798000000000_aaa111",
  status,
  amountCents: 41667,
  currency: "EGP",
  periodCode: "2027_H1",
  createdAt: new Date("2027-02-10T10:00:00Z"),
});

describe("company_payment_history rules", () => {
  let env;
  const as = (uid, claims) => env.authenticatedContext(uid, {
    firebase: {sign_in_provider: "password"},
    ...claims,
  }).firestore();
  const sup = () => as("sup1", {role: "supervisor", orgId: "org1", companyId: C1});
  const sup2 = () => as("sup2", {role: "supervisor", orgId: "org1", companyId: C1});
  const companyAdmin = () => as("ca1", {role: "company-admin", orgId: "org1", companyId: C1});
  const hr = () => as("hr1", {role: "hr", orgId: "org1", companyId: C1});
  const otherSup = () => as("supX", {role: "supervisor", orgId: "org1", companyId: C2});
  const orgAdmin = () => as("oa1", {role: "organization-admin", orgId: "org1"});
  const sa = () => as("sa1", {role: "super-admin"});
  const ts = () => as("ts1", {role: "technical_support"});
  const delegate = () => as("d1", {role: "delegate", orgId: "org1", companyId: C1});
  const accountant = () => as("acc1", {role: "accountant", orgId: "org1", companyId: C1});
  const marketing = () => as("mk1", {role: "marketing", orgId: "org1", companyId: C1});
  // users doc says supervisor of co1, but the token has no staff claim.
  const forged = () => as("forged1", {});
  // claims say co2, the users doc was edited to say co1.
  const forgedCompany = () => as("supX2", {role: "supervisor", orgId: "org1", companyId: C2});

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
      await setDoc(doc(db, "users/forged1"), {role: "supervisor", companyUID: C1, organizationUID: "org1"});
      await setDoc(doc(db, "users/supX2"), {role: "supervisor", companyUID: C1, organizationUID: "org1"});
      await setDoc(doc(db, "company_payment_history/c1_a"), ENTRY(C1));
      await setDoc(doc(db, "company_payment_history/c1_b"), ENTRY(C1, "failed"));
      await setDoc(doc(db, "company_payment_history/c2_a"), ENTRY(C2));
    });
  });

  const listCompany = (db, co) => getDocs(query(
    collection(db, "company_payment_history"),
    where("companyUID", "==", co),
    orderBy("createdAt", "desc"),
    limit(30),
  ));

  test("supervisor, company admin and HR read their company's entries (get and list)", async () => {
    for (const db of [sup(), sup2(), companyAdmin(), hr()]) {
      await assertSucceeds(getDoc(doc(db, "company_payment_history/c1_a")));
      await assertSucceeds(listCompany(db, C1));
    }
  });

  test("a different supervisor of the same company sees the same records", async () => {
    const snap = await listCompany(sup2(), C1);
    if (snap.size !== 2) throw new Error(`expected 2 entries, got ${snap.size}`);
  });

  test("company staff cannot read another company in the same chain", async () => {
    await assertFails(getDoc(doc(sup(), "company_payment_history/c2_a")));
    await assertFails(listCompany(sup(), C2));
    await assertFails(listCompany(otherSup(), C1));
  });

  test("a list without the companyUID filter is refused", async () => {
    await assertFails(getDocs(query(collection(sup(), "company_payment_history"), limit(10))));
  });

  test("super admin and technical support read every company", async () => {
    for (const db of [sa(), ts()]) {
      await assertSucceeds(getDoc(doc(db, "company_payment_history/c2_a")));
      await assertSucceeds(listCompany(db, C2));
    }
  });

  test("delegate, accountant, marketing and chain admin are refused", async () => {
    for (const db of [delegate(), accountant(), marketing(), orgAdmin()]) {
      await assertFails(getDoc(doc(db, "company_payment_history/c1_a")));
    }
  });

  test("an edited users doc without a matching claim gives no access", async () => {
    await assertFails(getDoc(doc(forged(), "company_payment_history/c1_a")));
    await assertFails(getDoc(doc(forgedCompany(), "company_payment_history/c1_a")));
    await assertFails(listCompany(forgedCompany(), C1));
  });

  // TAS-635: the page summary is an AggregateQuery (count + sums).
  const summaryOf = (db, co) => getAggregateFromServer(
    query(
      collection(db, "company_payment_history"),
      where("companyUID", "==", co),
      where("status", "==", "paid"),
      where("periodCode", "==", "2027_H1"),
    ),
    {n: count(), paid: sum("amountCents"), refunded: sum("refundedAmountCents")},
  );

  test("the period summary aggregate passes for the company's own staff only", async () => {
    await assertSucceeds(summaryOf(companyAdmin(), C1));
    await assertSucceeds(summaryOf(hr(), C1));
    await assertFails(summaryOf(companyAdmin(), C2));
    await assertFails(summaryOf(otherSup(), C1));
    await assertFails(summaryOf(delegate(), C1));
  });

  test("no client writes, not even super admin", async () => {
    for (const db of [sup(), sa(), ts()]) {
      await assertFails(setDoc(doc(db, "company_payment_history/new"), ENTRY(C1)));
      await assertFails(updateDoc(doc(db, "company_payment_history/c1_a"), {status: "refunded"}));
      await assertFails(deleteDoc(doc(db, "company_payment_history/c1_a")));
    }
  });
});
