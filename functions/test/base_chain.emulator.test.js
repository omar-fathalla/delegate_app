/**
 * Emulator test (TAS-1189): a «الشركات العامة» request (baseChainExcluded)
 * from a supervisor whose own chain is the base chain ends with a copy in
 * every company chain except the base one, from the server approval, the
 * staff callable and the auto-link. Fake data only.
 *
 *   npm run test:functions:tas1189-base-chain
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const P = "tas1189";
const [BASE, A, B] = ["base", "a", "b"].map((x) => `${P}-${x}`);
const CO = `${P}-co`;
const SUP = `${P}-sup`;

test("no base chain copy for a general companies delegate", {skip: !live}, async (t) => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1189"});
  const db = getFirestore();
  const {approveNewDelegateOnServer} = require("../lib/paymob_auto_approve");
  const {approveDelegateDocuments} = require("../lib/approve_delegate_documents");
  const {reconcileCompanyChainLinks} = require("../lib/company_chain_autolink");
  // Prod shape: every chain is free, the base chain is the first id.
  await db.doc("config/subscriptions").set({freeChainOrgUids: [BASE, A, B], freePromotionLastDay: "2099-12-31"});
  for (const org of [BASE, A, B]) {
    await db.doc(`organizations/${org}`).set({name: org});
    await db.doc(`organizations/${org}/companies/${CO}`).set({name: "شركة تجريبية", status: "active"});
  }
  await db.doc(`users/${SUP}`).set({role: "supervisor", companyUID: CO, organizationUID: BASE, organizationName: BASE});
  const ref = (org, id) => db.doc(`organizations/${org}/companies/${CO}/delegates/${id}`);
  const seed = (id, n, extra) => db.doc(`delegate_requests/${id}`).set({
    requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok", companyUID: CO, companyName: "شركة تجريبية",
    supervisorUid: SUP, organizationUID: A, organizationName: A, organizationUIDs: [A], organizationNames: [A],
    fullName: `مندوب ${n}`, nationalId: `2900101010118${n}`, phoneNumber: `0100000118${n}`,
    paymentMethod: "paymob", paymentStatus: "paid", ...extra,
  });
  const chainsOf = async (id) => {
    const s = await Promise.all([BASE, A, B].map((o) => ref(o, id).get()));
    return [BASE, A, B].filter((_, i) => s[i].exists);
  };
  const approve = async (id) => {
    const r = (await db.doc(`delegate_requests/${id}`).get()).data();
    await approveNewDelegateOnServer(db, id, r, new Date(), {actor: {kind: "paymob"}, reviewerName: "Paymob"});
  };

  await t.test("server approval, then auto-link", async () => {
    await seed(`${P}-d1`, 1, {baseChainExcluded: true});
    await approve(`${P}-d1`);
    assert.deepEqual(await chainsOf(`${P}-d1`), [A]);
    await reconcileCompanyChainLinks(db, CO, {onlyUid: `${P}-d1`});
    assert.deepEqual(await chainsOf(`${P}-d1`), [A, B]);
    assert.equal((await ref(B, `${P}-d1`).get()).get("baseChainExcluded"), true);
  });

  await t.test("without the mark: base chain copy as before", async () => {
    await seed(`${P}-d2`, 2, {});
    await approve(`${P}-d2`);
    assert.deepEqual(await chainsOf(`${P}-d2`), [BASE, A]);
  });

  await t.test("an older staff app that sends the base chain is refused", async () => {
    const id = `${P}-d3`;
    await seed(id, 3, {baseChainExcluded: true});
    for (const org of [A, BASE]) {
      await ref(org, id).set({uid: id, status: "pending", companyUID: CO, organizationUID: org});
    }
    const call = (organizationUIDs) => approveDelegateDocuments.run({requestId: id, organizationUIDs},
      {auth: {uid: `${P}-ts`, token: {role: "technical_support"}}, app: {}});
    await assert.rejects(call([A, BASE]), (e) => e.details?.reason === "org_not_in_request");
    assert.equal((await db.doc(`delegate_requests/${id}`).get()).get("status"), "pending");
    assert.equal((await call([A])).alreadyApproved, false);
    // The older app's pending copy had no mark: the approval writes it.
    assert.equal((await ref(A, id).get()).get("baseChainExcluded"), true);
  });

  await t.test("base chain staff act on a general delegate of their own company only", async () => {
    const {createSupervisorPenalty} = require("../lib/supervisor_penalty");
    const {supervisorReuploadDelegateDocument} = require("../lib/supervisor_delegate_doc_reupload");
    const auth = {auth: {uid: SUP, token: {role: "supervisor", companyId: CO, orgId: BASE}}};
    const id = `${P}-d4`;
    const copy = (org, status) => ref(org, id).set({uid: id, fullName: "مندوب 4", status, companyUID: CO,
      organizationUID: org, baseChainExcluded: true, documents: []});
    // A removed copy in the first chain does not hide the live one.
    await copy(A, "removed");
    await copy(B, "active");
    const penalty = (targetDelegateId) => createSupervisorPenalty.run({companyUID: CO, targetDelegateId,
      title: "تأخير", category: "PROTOCOL_BREACH", fineAmount: 5}, auth);
    const doc = (await db.doc(`penalties/${(await penalty(id)).penaltyId}`).get()).data();
    assert.equal(doc.organizationUID, B);
    assert.equal(doc.companyUID, CO);

    const reupload = (uid) => supervisorReuploadDelegateDocument.run(
      {uid, docType: "personalPhoto", newUrl: "https://cdn.example/p.jpg"}, auth);
    assert.deepEqual(await reupload(id), {ok: true, status: "active"});
    assert.equal((await ref(B, id).get()).get("documents")[0].documentURL, "https://cdn.example/p.jpg");
    assert.deepEqual((await ref(A, id).get()).get("documents"), []);

    // The same chains, another company: still refused.
    const other = `${P}-other`;
    await db.doc(`organizations/${A}/companies/${P}-co2/delegates/${other}`)
      .set({uid: other, status: "active", companyUID: `${P}-co2`, organizationUID: A});
    await assert.rejects(penalty(other), (e) => e.details?.reason === "target_not_in_company");
    await assert.rejects(reupload(other), (e) => e.code === "not-found");
  });
});
