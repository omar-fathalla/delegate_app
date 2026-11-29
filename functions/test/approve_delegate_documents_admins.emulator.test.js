/**
 * Emulator test (TAS-492): approveDelegateDocuments makes the request's
 * supervisor an admin (companies/{co}/admins/{supUid}) in every chain of the
 * request where it is not one, in the approval transaction. Technical support
 * could not write admins from the app (firestore.rules), so these approvals
 * stopped with "تعذر تسجيل الشركة في السلسلة الجديدة".
 *
 *   npm run test:e2e:tas492-admins
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;
// npm run test:e2e:tas492-admins sets TAS492_REQUIRE_EMULATOR: there a missing
// emulator is a failure, not a silent skip (Grok review on #667, point 1).
test("emulator present when required", () => {
  if (process.env.TAS492_REQUIRE_EMULATOR === "1") assert.ok(live, "FIRESTORE_EMULATOR_HOST is not set");
});

const P = "seed-fake-tas492";
const ORG1 = `${P}-org1`;
const ORG2 = `${P}-org2`;
const SUP_ORG = `${P}-suporg`;
const CO = `${P}-co`;
const SUP = `${P}-sup`;
const TS = {uid: `${P}-ts`, token: {role: "technical_support"}};
const SA = {uid: `${P}-sa`, token: {role: "super_admin"}};

test("approveDelegateDocuments: supervisor admin per request chain, nothing partial", {skip: !live}, async () => {
  const admin = require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas492"});
  const {approveDelegateDocuments} = require("../lib/approve_delegate_documents");
  const db = admin.firestore();
  const call = (data, auth = TS) => approveDelegateDocuments.run(data, {auth, app: {}});
  const company = (org, co = CO) => `organizations/${org}/companies/${co}`;
  const adminDoc = (org, co = CO, sup = SUP) => db.doc(`${company(org, co)}/admins/${sup}`).get();
  const delegate = (org, id, co = CO) => db.doc(`${company(org, co)}/delegates/${id}`);
  const reason = (r) => (e) => {
    assert.equal(e.details?.reason, r, String(e.message));
    return true;
  };

  for (const org of [ORG1, ORG2, SUP_ORG]) {
    await db.doc(`organizations/${org}`).set({name: org});
    await db.doc(company(org)).set({name: "شركة تجريبية", status: "active"});
  }
  await db.doc(`users/${SUP}`).set({role: "company-admin", companyUID: CO, organizationUID: SUP_ORG,
    fullName: "مشرف تجريبي"});
  // Already an admin in ORG1: must not be touched.
  await db.doc(`${company(ORG1)}/admins/${SUP}`).set({uid: SUP, name: "قديم", role: "company-admin"});

  const baseReq = (extra = {}) => ({
    requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok",
    companyUID: CO, companyName: "شركة تجريبية",
    supervisorUid: SUP, supervisorName: "مشرف تجريبي", supervisorPhone: "01500000999",
    organizationUID: ORG1, organizationName: "سلسلة 1",
    organizationUIDs: [ORG1, ORG2], organizationNames: ["سلسلة 1", "سلسلة 2"],
    paymentMethod: "cash", ...extra,
  });
  const pending = (org, id, co = CO, extra = {}) =>
    delegate(org, id, co).set({uid: id, status: "pending", companyUID: co, organizationUID: org, ...extra});

  // (a) technical support, new_delegate on ORG1 + ORG2, supervisor copy in SUP_ORG.
  const A = `${P}-ra`;
  await db.doc(`delegate_requests/${A}`).set(baseReq());
  for (const org of [ORG1, ORG2, SUP_ORG]) await pending(org, A);
  const ra = await call({requestId: A, organizationUIDs: [ORG1, ORG2, SUP_ORG], reviewerName: "دعم فني"});
  assert.equal(ra.alreadyApproved, false);
  assert.equal(ra.adminsCreated, 1);
  assert.equal(ra.adminSkipped, undefined);
  assert.equal((await db.doc(`delegate_requests/${A}`).get()).get("status"), "approved");
  const a2 = (await adminDoc(ORG2)).data();
  assert.deepEqual(
    {uid: a2.uid, name: a2.name, phone: a2.phone, role: a2.role, companyUID: a2.companyUID,
      companyName: a2.companyName, organizationUID: a2.organizationUID, organizationName: a2.organizationName},
    {uid: SUP, name: "مشرف تجريبي", phone: "01500000999", role: "company-admin", companyUID: CO,
      companyName: "شركة تجريبية", organizationUID: ORG2, organizationName: "سلسلة 2"});
  assert.ok(a2.updatedAt);
  assert.equal((await adminDoc(ORG1)).get("name"), "قديم", "existing admin untouched");
  assert.equal((await adminDoc(SUP_ORG)).exists, false, "no admin in the supervisor-copy chain");
  for (const org of [ORG1, ORG2, SUP_ORG]) assert.equal((await delegate(org, A).get()).get("status"), "active");

  // (a) retry after success: alreadyApproved, nothing written.
  const before = (await adminDoc(ORG2)).updateTime;
  const retry = await call({requestId: A, organizationUIDs: [ORG1, ORG2, SUP_ORG]});
  assert.equal(retry.alreadyApproved, true);
  assert.equal(retry.adminsCreated, 0);
  assert.equal((await adminDoc(ORG2)).updateTime.isEqual(before), true);

  // (b) add_organization: only organizationUID is a request chain (organizationUIDs ignored).
  const CO_B = `${P}-cob`;
  const D_B = `${P}-db`;
  const B = `${P}-rb`;
  await db.doc(company(ORG2, CO_B)).set({name: "ب"});
  await db.doc(company(ORG1, CO_B)).set({name: "ب"});
  await db.doc(`users/${SUP}-b`).set({role: "company-admin", companyUID: CO_B});
  await delegate(ORG1, D_B, CO_B).set({uid: D_B, status: "active", companyUID: CO_B, organizationUID: ORG1,
    nationalId: "29001010101010"});
  await pending(ORG2, D_B, CO_B);
  await db.doc(`delegate_requests/${B}`).set(baseReq({requestType: "add_organization", existingDelegateUid: D_B,
    companyUID: CO_B, supervisorUid: `${SUP}-b`, organizationUID: ORG2, organizationName: "سلسلة 2",
    organizationUIDs: [ORG2, SUP_ORG], organizationNames: ["سلسلة 2", "مش سلسلة طلب"]}));
  const rb = await call({requestId: B, organizationUIDs: [ORG2]});
  assert.equal(rb.adminsCreated, 1);
  assert.equal((await adminDoc(ORG2, CO_B, `${SUP}-b`)).get("organizationName"), "سلسلة 2");
  assert.equal((await adminDoc(SUP_ORG, CO_B, `${SUP}-b`)).exists, false);
  assert.equal((await adminDoc(ORG1, CO_B, `${SUP}-b`)).exists, false);

  // (c) company record missing in a request chain: refused, nothing written.
  const ORG3 = `${P}-org3`;
  const C = `${P}-rc`;
  await db.doc(`organizations/${ORG3}`).set({name: ORG3});
  await db.doc(`delegate_requests/${C}`).set(baseReq({organizationUIDs: [ORG1, ORG3],
    organizationNames: ["سلسلة 1", "سلسلة 3"], supervisorUid: `${SUP}-c`}));
  await db.doc(`users/${SUP}-c`).set({role: "company-admin", companyUID: CO});
  await pending(ORG1, C);
  await pending(ORG3, C);
  await assert.rejects(call({requestId: C, organizationUIDs: [ORG1, ORG3]}), reason("company_not_in_chain"));
  assert.equal((await db.doc(`delegate_requests/${C}`).get()).get("status"), "pending");
  assert.equal((await adminDoc(ORG1, CO, `${SUP}-c`)).exists, false);
  assert.equal((await delegate(ORG1, C).get()).get("status"), "pending");

  // (d) a later failure (subscription_mismatch on the second doc): no admin, no approval.
  const D = `${P}-rd`;
  await db.doc(`users/${SUP}-d`).set({role: "company-admin", companyUID: CO});
  await db.doc(`delegate_requests/${D}`).set(baseReq({supervisorUid: `${SUP}-d`}));
  await pending(ORG1, D);
  await pending(ORG2, D, CO, {subscription: {registrationRequestId: "another-request", amountDue: 0}});
  await assert.rejects(call({requestId: D, organizationUIDs: [ORG1, ORG2]}), reason("subscription_mismatch"));
  assert.equal((await db.doc(`delegate_requests/${D}`).get()).get("status"), "pending");
  for (const org of [ORG1, ORG2]) {
    assert.equal((await adminDoc(org, CO, `${SUP}-d`)).exists, false);
    assert.equal((await delegate(org, D).get()).get("status"), "pending");
  }

  // (e) supervisor of another company: approval goes on, no admin.
  const E = `${P}-re`;
  await db.doc(`users/${SUP}-e`).set({role: "company-admin", companyUID: "another-company"});
  await db.doc(`delegate_requests/${E}`).set(baseReq({supervisorUid: `${SUP}-e`}));
  await pending(ORG1, E);
  await pending(ORG2, E);
  const re = await call({requestId: E, organizationUIDs: [ORG1, ORG2]});
  assert.equal(re.adminsCreated, 0);
  assert.equal(re.adminSkipped, "supervisor_not_in_company");
  assert.equal((await db.doc(`delegate_requests/${E}`).get()).get("status"), "approved");
  for (const org of [ORG1, ORG2]) assert.equal((await adminDoc(org, CO, `${SUP}-e`)).exists, false);

  // (f) no supervisorUid: approval goes on, no admin.
  const F = `${P}-rf`;
  await db.doc(`delegate_requests/${F}`).set(baseReq({supervisorUid: ""}));
  await pending(ORG1, F);
  await pending(ORG2, F);
  const rf = await call({requestId: F, organizationUIDs: [ORG1, ORG2]});
  assert.equal(rf.adminSkipped, "no_supervisor");
  assert.equal((await db.doc(`delegate_requests/${F}`).get()).get("status"), "approved");

  // (g) super-admin through the callable: same result.
  const G = `${P}-rg`;
  await db.doc(`users/${SUP}-g`).set({role: "company-admin", companyUID: CO});
  await db.doc(`delegate_requests/${G}`).set(baseReq({supervisorUid: `${SUP}-g`}));
  await pending(ORG1, G);
  await pending(ORG2, G);
  const rg = await call({requestId: G, organizationUIDs: [ORG1, ORG2]}, SA);
  assert.equal(rg.adminsCreated, 2);
  for (const org of [ORG1, ORG2]) assert.equal((await adminDoc(org, CO, `${SUP}-g`)).get("role"), "company-admin");
});
