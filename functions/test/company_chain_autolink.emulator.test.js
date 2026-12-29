/**
 * Emulator test (TAS-489): reconcileCompanyChainLinks writes "Promoter" on a
 * new copy (even when the source copy says "Supervisor") and on the existing
 * copies of that delegate. A delegate already linked to every chain is not
 * rewritten by the daily run (the existing-copy sync only runs when a copy is
 * created), so a leftover "Supervisor" there is found by the read-only check,
 * not by this function. Fake data only.
 *
 *   npm run test:functions:tas489-autolink
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

test("new copies and their siblings get Promoter; a fully linked delegate is left", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas489"});
  const {reconcileCompanyChainLinks} = require("../lib/company_chain_autolink");
  const db = getFirestore();
  const co = "tas489-co";
  await db.doc("config/subscriptions").set({freePromotionLastDay: "2099-12-31"});
  for (const org of ["tas489-a", "tas489-b"]) {
    await db.doc(`organizations/${org}`).set({name: `سلسلة ${org}`, fake: true});
    await db.doc(`organizations/${org}/companies/${co}`).set({name: "شركة تجريبية", fake: true});
  }
  const copy = (org, uid, position) => db.doc(`organizations/${org}/companies/${co}/delegates/${uid}`).set({
    uid, status: "active", position, fullName: `مندوب ${uid}`, companyUID: co, organizationUID: org,
    originOrganizationName: "سلسلة tas489-a", fake: true,
  });
  // d1: only in chain A, written as Supervisor → gets a copy in B.
  await copy("tas489-a", "tas489-d1", "Supervisor (سلسلة tas489-a)");
  // d2: already in both chains, one copy still Supervisor.
  await copy("tas489-a", "tas489-d2", "Supervisor");
  await copy("tas489-b", "tas489-d2", "Promoter");
  for (const uid of ["tas489-d1", "tas489-d2"]) {
    await db.doc(`users/${uid}`).set({role: "delegate", status: "active", companyUID: co, fake: true});
  }

  const res = await reconcileCompanyChainLinks(db, co);
  // TAS-1154: the exact filter of the card print list finds the new copy.
  const printList = await db.collection(`organizations/tas489-b/companies/${co}/delegates`)
    .where("status", "==", "active").where("isPrinted", "==", false).get();
  assert.deepEqual(printList.docs.map((d) => d.id), ["tas489-d1"]);
  assert.equal(res.created, 1, JSON.stringify(res));

  const get = async (org, uid) => (await db.doc(`organizations/${org}/companies/${co}/delegates/${uid}`).get()).data();
  assert.equal((await get("tas489-b", "tas489-d1")).position, "Promoter");
  assert.equal((await get("tas489-a", "tas489-d1")).position, "Promoter");
  // Documents the limit of TAS-489 (option b), not a requirement: the daily run does not touch a
  // fully linked delegate. Remove this assert if the copy sync ever moves before the `continue`.
  assert.equal((await get("tas489-a", "tas489-d2")).position, "Supervisor");
});
