/**
 * Emulator test (TAS-447, Codex review): syncFolderReaders and
 * claimIntentCompany against the real Firestore emulator (transactions,
 * collection-group query), not prewritten intents.
 *
 *   npm run test:rules:tas447-readers
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

test("read lists follow the copies, placeholders and the request", {skip: !live}, async () => {
  const admin = require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas447"});
  const {syncFolderReaders} = require("../lib/storage_folder_readers");
  const {claimIntentCompany} = require("../lib/storage_upload_intent");
  const db = admin.firestore();
  const F = "tas447-d1";
  const copy = (o, c) => db.doc(`organizations/${o}/companies/${c}/delegates/${F}`);
  const intent = () => db.doc(`storage_upload_intents/${F}`).get().then((s) => s.data() || {});

  // Registration: request in o1/coA, pending copy in the same company.
  await db.doc(`delegate_requests/${F}`).set({organizationUID: "o1", companyUID: "coA", status: "pending"});
  await copy("o1", "coA").set({uid: F, status: "pending"});
  // A placeholder another company planted for the same uid grants nothing.
  await copy("o9", "coX").set({uid: F, status: "pending"});
  await syncFolderReaders(db, F);
  let i = await intent();
  assert.deepEqual(i.readOrganizationUIDs, ["o1"]);
  assert.deepEqual(i.readCompanyUIDs, ["coA"]);
  assert.deepEqual(i.requestOrganizationUIDs, ["o1"]);
  assert.equal(i.companyUID, undefined, "the sync never writes the write company");

  // Approved in a second chain: that chain and company read too.
  await copy("o2", "coB").set({uid: F, status: "active"});
  await syncFolderReaders(db, F);
  i = await intent();
  assert.deepEqual(i.readOrganizationUIDs, ["o1", "o2"]);
  assert.deepEqual(i.readCompanyUIDs, ["coA", "coB"]);

  // Removing the copy takes the access away again.
  await copy("o2", "coB").delete();
  await syncFolderReaders(db, F);
  i = await intent();
  assert.deepEqual(i.readCompanyUIDs, ["coA"]);

  // Free chain: the request chain's admin loses the receipt read.
  await db.doc("config/subscriptions").set({freeChainOrgUids: ["o1"]});
  await syncFolderReaders(db, F);
  assert.deepEqual((await intent()).requestOrganizationUIDs, []);
  await db.doc("config/subscriptions").set({freeChainOrgUids: []});

  // Older request: organizationUID present but empty -> no chain (no fallback).
  await db.doc(`delegate_requests/${F}`).set({organizationUID: "", organizationId: "o4", companyUID: "coA"});
  await syncFolderReaders(db, F);
  assert.deepEqual((await intent()).requestOrganizationUIDs, []);

  // Claiming a reader-only intent keeps the lists; a second claim for
  // another company is refused; two claims at once agree on one company.
  const c1 = await claimIntentCompany(db, F, "coA", {createdBy: "hr"});
  assert.deepEqual(c1, {created: true, companyUID: "coA"});
  i = await intent();
  assert.equal(i.companyUID, "coA");
  assert.deepEqual(i.readCompanyUIDs, ["coA"]);
  assert.deepEqual(await claimIntentCompany(db, F, "coB", {}), {created: false, companyUID: "coA"});
  const G = "tas447-d2";
  const both = await Promise.all([claimIntentCompany(db, G, "coA", {}), claimIntentCompany(db, G, "coB", {})]);
  assert.equal(both[0].companyUID, both[1].companyUID, "one write company wins");
  assert.equal(both.filter((b) => b.created).length, 1);

  // More copies than the cap are reported, not silently cut.
  const H = "tas447-many";
  await Promise.all(Array.from({length: 21}, (_, k) =>
    db.doc(`organizations/m${k}/companies/c${k}/delegates/${H}`).set({uid: H, status: "active"})));
  const r = await syncFolderReaders(db, H);
  assert.equal(r.truncated, true);
  assert.equal((await db.doc(`storage_upload_intents/${H}`).get()).get("readersTruncated"), true);
});
