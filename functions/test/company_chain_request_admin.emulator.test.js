/**
 * Emulator test (TAS-521): when a «سلسلة للشركة» request goes pending ->
 * approved, onCompanyChainRequestApproved makes its supervisor an admin of
 * the company in that chain. Fake data only.
 *
 *   npm run test:e2e:tas521-chain-admin
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const P = "seed-fake-tas521";
const ORG = `${P}-org`;
const CO = `${P}-co`;
const SUP = `${P}-sup`;

test("emulator present when required", () => {
  if (process.env.TAS521_REQUIRE_EMULATOR === "1") assert.ok(live, "FIRESTORE_EMULATOR_HOST is not set");
});

test("isApprovalTransition: pending -> approved only", () => {
  const {isApprovalTransition} = require("../lib/company_chain_request_admin");
  assert.equal(isApprovalTransition({status: "pending"}, {status: "approved"}), true);
  assert.equal(isApprovalTransition({status: "pending"}, {status: "rejected"}), false);
  assert.equal(isApprovalTransition({status: "approved"}, {status: "approved"}), false);
  assert.equal(isApprovalTransition(null, {status: "approved"}), false);
  assert.equal(isApprovalTransition({status: "pending"}, null), false);
});

test("applyChainRequestAdmin: admin created once, existing kept, skips stamped", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas521"});
  const {applyChainRequestAdmin} = require("../lib/company_chain_request_admin");
  const db = getFirestore();
  const company = (co = CO) => `organizations/${ORG}/companies/${co}`;
  const adminDoc = (co = CO, sup = SUP) => db.doc(`${company(co)}/admins/${sup}`).get();
  const reqDoc = (id) => db.doc(`company_chain_requests/${id}`);

  await db.doc(`organizations/${ORG}`).set({name: "سلسلة تجريبية", fake: true});
  await db.doc(company()).set({name: "شركة تجريبية", admins: 0, fake: true});
  await db.doc(`users/${SUP}`).set({role: "company-admin", companyUID: CO, phoneNumber: "01500000521", fake: true});

  const base = (extra = {}) => ({status: "approved", requestType: "company_join_chain",
    companyUID: CO, companyName: "شركة تجريبية", organizationUID: ORG, organizationName: "سلسلة تجريبية",
    supervisorUid: SUP, supervisorName: "مشرف تجريبي", fake: true, ...extra});
  const run = async (id, data) => {
    await reqDoc(id).set(data);
    return applyChainRequestAdmin(db, id, data);
  };

  // (a) technical support approved: admin created with the app's fields, phone from users.
  assert.deepEqual(await run(`${P}-ra`, base()), {result: "created"});
  const a = (await adminDoc()).data();
  assert.equal(a.uid, SUP);
  assert.equal(a.name, "مشرف تجريبي");
  assert.equal(a.phone, "01500000521");
  assert.equal(a.role, "company-admin");
  assert.equal(a.companyUID, CO);
  assert.equal(a.companyName, "شركة تجريبية");
  assert.equal(a.organizationUID, ORG);
  assert.equal(a.organizationName, "سلسلة تجريبية");
  assert.ok(a.updatedAt);
  assert.equal((await reqDoc(`${P}-ra`).get()).data().adminResult, "created");
  // No counter increment on the company record (TAS-492 point 6).
  assert.equal((await db.doc(company()).get()).data().admins, 0);

  // (b) retry on the same request: same result, the admin is not rewritten.
  const before = (await adminDoc()).updateTime;
  assert.deepEqual(await applyChainRequestAdmin(db, `${P}-ra`, base()), {result: "exists"});
  assert.equal((await adminDoc()).updateTime.isEqual(before), true);

  // (c) an existing admin (written by an old web build) is never overwritten.
  const CO2 = `${CO}2`;
  await db.doc(company(CO2)).set({name: "شركة 2", fake: true});
  await db.doc(`users/${SUP}-2`).set({role: "company-admin", companyUID: CO2, fake: true});
  await db.doc(`${company(CO2)}/admins/${SUP}-2`).set({uid: `${SUP}-2`, name: "قديم", fake: true});
  assert.deepEqual(await run(`${P}-rc`, base({companyUID: CO2, supervisorUid: `${SUP}-2`})), {result: "exists"});
  assert.equal((await adminDoc(CO2, `${SUP}-2`)).data().name, "قديم");

  // (d) supervisor moved to another company: no admin, stamped.
  await db.doc(`users/${SUP}-moved`).set({role: "company-admin", companyUID: "other", fake: true});
  assert.deepEqual(await run(`${P}-rd`, base({supervisorUid: `${SUP}-moved`})),
    {result: "skipped", reason: "supervisor_not_in_company"});
  assert.equal((await adminDoc(CO, `${SUP}-moved`)).exists, false);
  assert.equal((await reqDoc(`${P}-rd`).get()).data().adminSkipped, "supervisor_not_in_company");
  assert.equal((await reqDoc(`${P}-rd`).get()).data().status, "approved");

  // (e) users doc missing.
  assert.deepEqual(await run(`${P}-re`, base({supervisorUid: `${SUP}-ghost`})),
    {result: "skipped", reason: "supervisor_not_found"});
  assert.equal((await adminDoc(CO, `${SUP}-ghost`)).exists, false);

  // (f) company record missing in the chain: no admin.
  assert.deepEqual(await run(`${P}-rf`, base({companyUID: `${CO}-none`})),
    {result: "skipped", reason: "company_not_in_chain"});
  assert.equal((await db.doc(`${company(`${CO}-none`)}/admins/${SUP}`).get()).exists, false);

  // (g) no supervisorUid.
  assert.deepEqual(await run(`${P}-rg`, base({supervisorUid: ""})),
    {result: "skipped", reason: "no_supervisor"});
});
