/**
 * TAS-336: approveDelegateDocuments against the Firestore emulator (real admin).
 * npm run test:e2e:approve-docs
 * Fake data only.
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {getFirestore} = require("../../functions/node_modules/firebase-admin/lib/firestore");

let fn;
let db;
const ctx = (uid, role) => ({
  auth: {uid, token: {...(role ? {role} : {}), firebase: {sign_in_provider: "password"}}},
  app: {appId: "fake"},
  rawRequest: {headers: {}},
});
const delPath = (org, co, uid) => `organizations/${org}/companies/${co}/delegates/${uid}`;

async function code(promise) {
  try {
    return {ok: true, data: await promise};
  } catch (e) {
    return {ok: false, code: e.code, reason: e.details?.reason ?? String(e.message || "")};
  }
}

const KEYS = [
  ["personalPhoto", "p0"], ["nationalityId", "f0"], ["paymentReceipt", "r0"],
  ["electronicPaymentReceipt", "r0"], ["electronic_payment_receipt", "r0"],
  ["personalPhoto", "p0"], ["paymentReceipt", "r0"], ["electronicPaymentReceipt", "r0"],
];
const pendingDocs = (n) => KEYS.slice(0, n).map(([k, u]) => ({
  documentKey: k, documentStatus: "pending", documentURL: u,
  ...(k === "nationalityId" ? {secondaryURL: "b0"} : {}), uploadedAt: "2026-11-01",
}));

async function seed(rid, {orgs = ["o1"], docs = 5, req = {}, docOver = {}} = {}) {
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "new_delegate", supervisorUid: "sup", companyUID: "c1",
    organizationUID: orgs[0], organizationUIDs: orgs, profileImageUrl: "p0",
    nationalIdFrontUrl: "f0", nationalIdBackUrl: "b0", receiptImageUrl: "r0",
    orgCompanyCheck: "ok", ...req,
  });
  for (const o of orgs) {
    await db.doc(delPath(o, "c1", rid)).set({
      uid: rid, status: "pending", companyUID: "c1", organizationUID: o,
      fullName: "Fake Delegate", documents: pendingDocs(docs), ...docOver,
    });
  }
}

const call = (data, c) => fn.approveDelegateDocuments.run(data, c);

// TAS-492: the callable makes the request's supervisor an admin in every
// request chain where it is not one yet, and returns adminsCreated. The
// emulator keeps data between tests, so the expected count is read first.
const adminPath = (org, sup) => `organizations/${org}/companies/c1/admins/${sup}`;
async function missingAdmins(orgs, sup = "sup") {
  let n = 0;
  for (const o of orgs) if (!(await db.doc(adminPath(o, sup)).get()).exists) n++;
  return n;
}

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  fn = require("../../functions/lib/index.js");
  db = getFirestore();
  await db.doc("users/sup").set({role: "supervisor", organizationUID: "o1", companyUID: "c1"});
  // The users doc says tech support, but the token has no claim.
  await db.doc("users/noclaim").set({role: "technical_support"});
  await db.doc("users/ts").set({role: "technical_support", fullName: "Fake TS"});
  // TAS-492 / TAS-538: approval needs the company record in every request
  // chain (company_not_in_chain otherwise). o9 stays without it on purpose
  // (org_not_in_request), and the supervisor-copy chains (o5, o7) are not
  // request chains.
  for (const o of ["o1", "o2", "o6"]) await db.doc(`organizations/${o}/companies/c1`).set({name: "Fake Co"});
});

for (const n of [5, 8]) {
  test(`tech support approves ${n} pending documents in one call`, async () => {
    const rid = `r-${n}`;
    await seed(rid, {orgs: ["o1", "o2"], docs: n});
    const adminsCreated = await missingAdmins(["o1", "o2"]);
    const r = await call({requestId: rid, organizationUIDs: ["o1", "o2"]}, ctx("ts", "technical_support"));
    assert.deepEqual(r, {ok: true, alreadyApproved: false, activated: 2, flipped: n * 2, stamped: 0, adminsCreated});
    for (const o of ["o1", "o2"]) assert.equal((await db.doc(adminPath(o, "sup")).get()).data().role, "company-admin");
    const q = (await db.doc(`delegate_requests/${rid}`).get()).data();
    assert.equal(q.status, "approved");
    assert.equal(q.reviewedBy, "Fake TS");
    for (const o of ["o1", "o2"]) {
      const d = (await db.doc(delPath(o, "c1", rid)).get()).data();
      assert.equal(d.status, "active");
      assert.equal(d.approvedRequestId, rid);
      assert.equal(d.documents.length, n);
      assert.ok(d.documents.every((e) => e.documentStatus === "approved" && e.reviewedBy === "Fake TS"));
      assert.equal(d.fullName, "Fake Delegate");
    }
  });
}

test("super-admin (claim) may call it too", async () => {
  await seed("r-sa", {docs: 6});
  const r = await call({requestId: "r-sa", organizationUIDs: ["o1"], reviewerName: "SA"}, ctx("sa", "super-admin"));
  assert.equal(r.ok, true);
  assert.equal((await db.doc("delegate_requests/r-sa").get()).data().reviewedBy, "SA");
});

test("wrong role or no claim: denied, nothing written", async () => {
  await seed("r-role");
  for (const c of [ctx("sup2", "supervisor"), ctx("oa", "organization-admin"), ctx("noclaim", null)]) {
    const r = await code(call({requestId: "r-role", organizationUIDs: ["o1"]}, c));
    assert.equal(r.ok, false);
    assert.equal(r.code, "permission-denied");
    assert.equal(r.reason, "not_approver");
  }
  assert.equal((await db.doc("delegate_requests/r-role").get()).data().status, "pending");
  assert.equal((await db.doc(delPath("o1", "c1", "r-role")).get()).data().status, "pending");
});

test("unauthenticated / anonymous: denied", async () => {
  await seed("r-anon");
  const anon = {auth: {uid: "a", token: {role: "super-admin", firebase: {sign_in_provider: "anonymous"}}}};
  assert.equal((await code(call({requestId: "r-anon", organizationUIDs: ["o1"]}, anon))).code, "unauthenticated");
  assert.equal((await code(call({requestId: "r-anon", organizationUIDs: ["o1"]}, {}))).code, "unauthenticated");
});

test("other company / chain outside the request: denied, nothing written", async () => {
  await seed("r-co", {orgs: ["o1"]});
  // A doc under the same path id but for another company.
  await db.doc(delPath("o1", "c1", "r-co")).update({companyUID: "c2"});
  const r1 = await code(call({requestId: "r-co", organizationUIDs: ["o1"]}, ctx("ts", "technical_support")));
  assert.equal(r1.reason, "delegate_out_of_scope");
  await seed("r-org", {orgs: ["o1"]});
  await db.doc(delPath("o9", "c1", "r-org")).set({status: "pending", companyUID: "c1", organizationUID: "o9", documents: []});
  const r2 = await code(call({requestId: "r-org", organizationUIDs: ["o1", "o9"]}, ctx("ts", "technical_support")));
  assert.equal(r2.code, "permission-denied");
  assert.equal(r2.reason, "org_not_in_request");
  assert.equal((await db.doc("delegate_requests/r-org").get()).data().status, "pending");
  assert.equal((await db.doc(delPath("o1", "c1", "r-org")).get()).data().status, "pending");
});

test("tech support cannot approve its own request", async () => {
  await seed("r-own", {req: {supervisorUid: "ts"}});
  const r = await code(call({requestId: "r-own", organizationUIDs: ["o1"]}, ctx("ts", "technical_support")));
  assert.equal(r.reason, "own_request");
});

test("URL mismatch on one entry: atomic deny", async () => {
  await seed("r-url", {orgs: ["o1", "o2"]});
  const ref = db.doc(delPath("o2", "c1", "r-url"));
  const d = (await ref.get()).data();
  d.documents[2].documentURL = "foreign";
  await ref.set(d);
  const r = await code(call({requestId: "r-url", organizationUIDs: ["o1", "o2"]}, ctx("ts", "technical_support")));
  assert.equal(r.reason, "document_url_mismatch");
  assert.equal((await db.doc(delPath("o1", "c1", "r-url")).get()).data().status, "pending");
  assert.equal((await db.doc("delegate_requests/r-url").get()).data().status, "pending");
});

test("unpaid Paymob request: denied", async () => {
  await seed("r-pay", {req: {paymentMethod: "paymob", paymentStatus: "pending"}});
  const r = await code(call({requestId: "r-pay", organizationUIDs: ["o1"]}, ctx("ts", "technical_support")));
  assert.equal(r.reason, "payment_not_settled");
});

test("replay after success: ok, alreadyApproved, nothing rewritten", async () => {
  await seed("r-replay", {docs: 5});
  const c = ctx("ts", "technical_support");
  await call({requestId: "r-replay", organizationUIDs: ["o1"]}, c);
  const before = (await db.doc(delPath("o1", "c1", "r-replay")).get()).updateTime;
  const r = await call({requestId: "r-replay", organizationUIDs: ["o1"]}, c);
  assert.deepEqual(r, {ok: true, alreadyApproved: true, activated: 0, flipped: 0, stamped: 0, adminsCreated: 0});
  const after = (await db.doc(delPath("o1", "c1", "r-replay")).get()).updateTime;
  assert.ok(before.isEqual(after));
});

test("request approved by someone else, doc not bound: request_not_pending", async () => {
  await seed("r-done");
  await db.doc("delegate_requests/r-done").update({status: "approved"});
  const r = await code(call({requestId: "r-done", organizationUIDs: ["o1"]}, ctx("ts", "technical_support")));
  assert.equal(r.reason, "request_not_pending");
});

test("missing delegate doc: not-found, nothing written", async () => {
  await seed("r-miss", {orgs: ["o1", "o2"]});
  await db.doc(delPath("o2", "c1", "r-miss")).delete();
  const r = await code(call({requestId: "r-miss", organizationUIDs: ["o1", "o2"]}, ctx("ts", "technical_support")));
  assert.equal(r.code, "not-found");
  assert.equal((await db.doc(delPath("o1", "c1", "r-miss")).get()).data().status, "pending");
});

// ---- TAS-446: two steps (pending placeholder, then the callable) ----

const PATHS = {profileImagePath: "delegates/r/p.jpg", nationalIdFrontPath: "delegates/r/f.jpg",
  nationalIdBackPath: "delegates/r/b.jpg"};
const boundEntries = () => [
  {documentKey: "personalPhoto", documentStatus: "pending", documentURL: "p0", documentPath: PATHS.profileImagePath},
  {documentKey: "nationalityId", documentStatus: "pending", documentURL: "f0", secondaryURL: "b0",
    documentPath: PATHS.nationalIdFrontPath, secondaryPath: PATHS.nationalIdBackPath},
];

test("mixed new_delegate: placeholders (incl. supervisor copy) are bound to the request on approval", async () => {
  const rid = "r-mixed";
  await db.doc("users/sup-mixed").set({role: "supervisor", organizationUID: "o7", companyUID: "c1"});
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "new_delegate", supervisorUid: "sup-mixed", companyUID: "c1",
    organizationUID: "o1", organizationUIDs: ["o1", "o2"], fullName: "Fake Mixed", phoneNumber: "01500000099",
    nationalId: "29001010100099", profileImageUrl: "p0", nationalIdFrontUrl: "f0", nationalIdBackUrl: "b0",
    orgCompanyCheck: "ok", ...PATHS,
  });
  // Step 1 (the app): one existing placeholder, two created now, the
  // supervisor copy with foreign top-level fields.
  for (const o of ["o1", "o2", "o7"]) {
    await db.doc(delPath(o, "c1", rid)).set({
      uid: rid, status: "pending", companyUID: "c1", organizationUID: o, fullName: "Fake Mixed",
      nationalId: "29001010100099", profileImageUrl: "p0", documents: boundEntries(), ...PATHS,
    });
  }
  await db.doc(delPath("o7", "c1", rid)).update({
    fullName: "Someone Else", nationalId: "1", profileImageUrl: "foreign",
    profileImagePath: "delegates/victim/p.jpg", receiptImagePath: "delegates/victim/r.jpg",
  });
  const c = ctx("ts", "technical_support");
  // Request chains are o1 / o2; o7 is the supervisor's own chain copy, no admin there.
  const r = await call({requestId: rid, organizationUIDs: ["o1", "o2", "o7"]}, c);
  assert.deepEqual(r, {ok: true, alreadyApproved: false, activated: 3, flipped: 6, stamped: 0, adminsCreated: 2});
  assert.equal((await db.doc(`organizations/o7/companies/c1/admins/sup-mixed`).get()).exists, false);
  for (const o of ["o1", "o2", "o7"]) {
    const d = (await db.doc(delPath(o, "c1", rid)).get()).data();
    assert.equal(d.status, "active");
    assert.equal(d.fullName, "Fake Mixed");
    assert.equal(d.nationalId, "29001010100099");
    assert.equal(d.phoneNumber, "01500000099");
    assert.equal(d.profileImageUrl, "p0");
    assert.equal(d.profileImagePath, PATHS.profileImagePath);
    assert.equal(d.receiptImagePath, undefined);
  }
  // Retry after success: nothing rewritten.
  assert.deepEqual(await call({requestId: rid, organizationUIDs: ["o1", "o2", "o7"]}, c),
    {ok: true, alreadyApproved: true, activated: 0, flipped: 0, stamped: 0, adminsCreated: 0});
});

test("entry without the request's path is denied (strict pathMatches)", async () => {
  const rid = "r-nopath";
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "new_delegate", supervisorUid: "sup", companyUID: "c1",
    organizationUID: "o1", organizationUIDs: ["o1"], profileImageUrl: "p0", nationalIdFrontUrl: "f0",
    nationalIdBackUrl: "b0", orgCompanyCheck: "ok", ...PATHS,
  });
  const docs = boundEntries();
  delete docs[0].documentPath;
  await db.doc(delPath("o1", "c1", rid)).set({uid: rid, status: "pending", companyUID: "c1", organizationUID: "o1", documents: docs});
  const r = await code(call({requestId: rid, organizationUIDs: ["o1"]}, ctx("ts", "technical_support")));
  assert.equal(r.reason, "document_url_mismatch");
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).data().status, "pending");
});

test("add_organization: live national ID on the doc and the request", async () => {
  const rid = "r-addorg";
  const uid = "d-addorg";
  // The delegate's live doc (active, another chain) has the newer national ID.
  await db.doc(delPath("o5", "c1", uid)).set({uid, status: "active", companyUID: "c1", organizationUID: "o5",
    nationalId: "29001010100055"});
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "add_organization", existingDelegateUid: uid, supervisorUid: "sup",
    companyUID: "c1", organizationUID: "o6", organizationUIDs: ["o6"], fullName: "Fake AddOrg",
    nationalId: "29001010100011", profileImageUrl: "p0", nationalIdFrontUrl: "f0", nationalIdBackUrl: "b0",
    orgCompanyCheck: "ok", ...PATHS,
  });
  await db.doc(delPath("o6", "c1", uid)).set({uid, status: "pending", companyUID: "c1", organizationUID: "o6",
    nationalId: "29001010100011", documents: boundEntries()});
  const r = await call({requestId: rid, organizationUIDs: ["o6"]}, ctx("ts", "technical_support"));
  assert.equal(r.ok, true);
  assert.equal((await db.doc(delPath("o6", "c1", uid)).get()).data().nationalId, "29001010100055");
  const q = (await db.doc(`delegate_requests/${rid}`).get()).data();
  assert.equal(q.status, "approved");
  assert.equal(q.nationalId, "29001010100055");
  assert.equal(q.nationalityID, "29001010100055");
});

test("doc active from this request is skipped; rejected / other-request docs are denied", async () => {
  await seed("r-half", {orgs: ["o1", "o2"]});
  await db.doc(delPath("o1", "c1", "r-half")).update({status: "active", approvedRequestId: "r-half"});
  const before = (await db.doc(delPath("o1", "c1", "r-half")).get()).updateTime;
  const r = await call({requestId: "r-half", organizationUIDs: ["o1", "o2"]}, ctx("ts", "technical_support"));
  assert.equal(r.activated, 1);
  assert.ok(before.isEqual((await db.doc(delPath("o1", "c1", "r-half")).get()).updateTime));
  assert.equal((await db.doc(delPath("o2", "c1", "r-half")).get()).data().status, "active");

  await seed("r-rej");
  await db.doc(delPath("o1", "c1", "r-rej")).update({status: "rejected"});
  assert.equal((await code(call({requestId: "r-rej", organizationUIDs: ["o1"]}, ctx("ts", "technical_support")))).reason,
    "delegate_not_pending");
  await seed("r-other");
  await db.doc(delPath("o1", "c1", "r-other")).update({status: "active", approvedRequestId: "r-x"});
  assert.equal((await code(call({requestId: "r-other", organizationUIDs: ["o1"]}, ctx("ts", "technical_support")))).reason,
    "delegate_active_other_request");
});

test("new_delegate re-quoted after registration: approved, mirror amount follows the request fee", async () => {
  const rid = "r-requote";
  await seed(rid, {req: {fee: 175, paymentMethod: "paymob", paymentStatus: "waived"},
    docOver: {subscription: {registrationRequestId: rid, amountDue: 150, paymentStatus: "pending"}}});
  const r = await call({requestId: rid, organizationUIDs: ["o1"]}, ctx("ts", "technical_support"));
  assert.equal(r.ok, true);
  const d = (await db.doc(delPath("o1", "c1", rid)).get()).data();
  assert.equal(d.status, "active");
  assert.equal(d.subscription.amountDue, 175);
  assert.equal(d.subscription.registrationRequestId, rid);
  // A mirror from another request is still refused.
  await seed("r-othersub", {docOver: {subscription: {registrationRequestId: "r-x", amountDue: 0}}});
  assert.equal((await code(call({requestId: "r-othersub", organizationUIDs: ["o1"]}, ctx("ts", "technical_support")))).reason,
    "subscription_mismatch");
});

test("add_organization target already active by autoLink: binding stamped, request approved, retry idempotent", async () => {
  const rid = "r-autolink";
  const uid = "d-autolink";
  await db.doc(`delegate_requests/${rid}`).set({
    status: "pending", requestType: "add_organization", existingDelegateUid: uid, supervisorUid: "sup",
    companyUID: "c1", organizationUID: "o6", organizationUIDs: ["o6"], profileImageUrl: "p0",
    nationalIdFrontUrl: "f0", nationalIdBackUrl: "b0", orgCompanyCheck: "ok",
  });
  await db.doc(delPath("o6", "c1", uid)).set({uid, status: "active", companyUID: "c1", organizationUID: "o6",
    // autoLink copies approvedRequestId from the source chain (an old registration).
    autoLinked: true, approvedRequestId: "old-registration", fullName: "Fake AutoLinked", documents: pendingDocs(2).map((e) => ({...e, documentStatus: "approved"}))});
  const before = (await db.doc(delPath("o6", "c1", uid)).get()).data();
  const c = ctx("ts", "technical_support");
  const adminsCreated = await missingAdmins(["o6"]);
  const r = await call({requestId: rid, organizationUIDs: ["o6"]}, c);
  assert.deepEqual(r, {ok: true, alreadyApproved: false, activated: 0, flipped: 0, stamped: 1, adminsCreated});
  const d = (await db.doc(delPath("o6", "c1", uid)).get()).data();
  assert.equal(d.approvedRequestId, rid);
  assert.equal(d.fullName, "Fake AutoLinked");
  assert.deepEqual(d.documents, before.documents);
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).data().status, "approved");
  assert.deepEqual(await call({requestId: rid, organizationUIDs: ["o6"]}, c),
    {ok: true, alreadyApproved: true, activated: 0, flipped: 0, stamped: 0, adminsCreated: 0});
});

test("new_delegate on an autoLinked active doc is still refused (no stamp outside add_organization)", async () => {
  await seed("r-auto-new");
  await db.doc(delPath("o1", "c1", "r-auto-new")).update({status: "active", autoLinked: true, approvedRequestId: "old"});
  const r = await code(call({requestId: "r-auto-new", organizationUIDs: ["o1"]}, ctx("ts", "technical_support")));
  assert.equal(r.reason, "delegate_active_other_request");
  assert.equal((await db.doc("delegate_requests/r-auto-new").get()).data().status, "pending");
});

test("TAS-538: company record missing in a request chain: company_not_in_chain, nothing written", async () => {
  const rid = "r-nochain";
  await seed(rid, {orgs: ["o1", "o3"]}); // no organizations/o3/companies/c1
  const r = await code(call({requestId: rid, organizationUIDs: ["o1", "o3"]}, ctx("ts", "technical_support")));
  assert.equal(r.reason, "company_not_in_chain");
  assert.equal((await db.doc(`delegate_requests/${rid}`).get()).data().status, "pending");
  for (const o of ["o1", "o3"]) assert.equal((await db.doc(delPath(o, "c1", rid)).get()).data().status, "pending");
  assert.equal((await db.doc(adminPath("o3", "sup")).get()).exists, false);
});
