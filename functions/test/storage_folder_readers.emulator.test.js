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
  const {MAX_READERS} = require("../lib/storage_folder_readers_logic");
  const H = "tas447-many";
  await Promise.all(Array.from({length: MAX_READERS + 1}, (_, k) =>
    db.doc(`organizations/m${k}/companies/c${k}/delegates/${H}`).set({uid: H, status: "active"})));
  const r = await syncFolderReaders(db, H);
  assert.equal(r.truncated, true);
  assert.equal((await db.doc(`storage_upload_intents/${H}`).get()).get("readersTruncated"), true);

  // TAS-447 (prod, 2026-11-30): one company on all 39 chains, one copy per chain.
  const K = "tas447-39-chains";
  await Promise.all(Array.from({length: 39}, (_, k) =>
    db.doc(`organizations/all${k}/companies/coAll/delegates/${K}`).set({uid: K, status: "active"})));
  const r39 = await syncFolderReaders(db, K);
  assert.equal(r39.truncated, false);
  const i39 = (await db.doc(`storage_upload_intents/${K}`).get()).data();
  assert.equal(i39.readOrganizationUIDs.length, 39);
  assert.deepEqual(i39.readCompanyUIDs, ["coAll"]);
  assert.equal(i39.readersTruncated, false);
});

test("a free-chain change is re-synced page by page (big chain, resumable)", {skip: !live}, async () => {
  const admin = require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas447"});
  const {processReaderJobPage, READER_JOB_PAGE} = require("../lib/storage_folder_readers");
  const db = admin.firestore();
  const ORG = "tas447-big";
  const N = 1000;
  for (let k = 0; k < N; k += 400) {
    const b = db.batch();
    for (let j = k; j < Math.min(N, k + 400); j++) {
      const id = `big-${String(j).padStart(4, "0")}`;
      b.set(db.doc(`delegate_requests/${id}`), {organizationUID: ORG, companyUID: "coBig", status: "pending"});
      b.set(db.doc(`storage_upload_intents/${id}`), {companyUID: "coBig", requestOrganizationUIDs: [ORG]});
    }
    await b.commit();
  }
  await db.doc("config/subscriptions").set({freeChainOrgUids: [ORG]});
  const job = await db.collection("storage_reader_jobs").add({org: ORG, field: "organizationUID", cursor: null, processed: 0, done: false});
  let pages = 0;
  // A page that stops halfway would leave the cursor at the last saved page,
  // so running the same job again continues; here every call is one page.
  while (await processReaderJobPage(db, job.id)) pages++;
  pages++;
  const j = (await job.get()).data();
  assert.equal(j.done, true);
  assert.equal(j.processed, N);
  assert.equal(pages, Math.ceil((N + 1) / READER_JOB_PAGE));
  const left = await db.collection("storage_upload_intents").where("requestOrganizationUIDs", "array-contains", ORG).get();
  assert.equal(left.size, 0, "every request folder lost the free chain");
  // Running a finished job again does nothing.
  assert.equal(await processReaderJobPage(db, job.id), false);
});

test("TAS-494: one retry path; a failing folder is recorded; duplicate runs count once", {skip: !live}, async () => {
  const admin = require("firebase-admin");
  if (!admin.apps.length) admin.initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas447"});
  const {processReaderJobPage, queueFreeChainJobs, PAGE_RETRY_WINDOW_MS} = require("../lib/storage_folder_readers");
  const db = admin.firestore();
  const ORG = "tas494-o";
  for (const id of ["t494-a", "t494-b", "t494-c"]) {
    await db.doc(`delegate_requests/${id}`).set({organizationUID: ORG, companyUID: "co"});
  }
  const newJob = () => db.collection("storage_reader_jobs").add({org: ORG, field: "organizationUID", cursor: null, processed: 0, done: false});

  // One bad folder: recorded, the others count, the job finishes.
  const j1 = await newJob();
  const flaky = async (id) => { if (id === "t494-b") throw new Error("broken data"); };
  assert.equal(await processReaderJobPage(db, j1.id, {sync: flaky, eventAgeMs: 0}), false);
  let d = (await j1.get()).data();
  assert.equal(d.done, true);
  assert.deepEqual(d.failed, ["t494-b"]);
  assert.equal(d.failedCount, 1);
  assert.equal(d.processed, 2);

  // Whole page fails while the event is young: throw only, the job is NOT written
  // (a write would start a second run through the onWrite trigger).
  const j2 = await newJob();
  const before = (await j2.get()).updateTime.toMillis();
  const broken = async () => { throw new Error("always"); };
  await assert.rejects(processReaderJobPage(db, j2.id, {sync: broken, eventAgeMs: 1000}));
  assert.equal((await j2.get()).updateTime.toMillis(), before, "no write on a retried failure");
  // Past the retry window: recorded, cursor moves, done once.
  assert.equal(await processReaderJobPage(db, j2.id, {sync: broken, eventAgeMs: PAGE_RETRY_WINDOW_MS}), false);
  d = (await j2.get()).data();
  assert.equal(d.done, true);
  assert.equal(d.failedCount, 3);
  assert.equal(d.processed, 0);

  // Two runs of the same page at once (at-least-once delivery): counted once.
  const j3 = await newJob();
  const ok = async () => {};
  await Promise.all([processReaderJobPage(db, j3.id, {sync: ok}), processReaderJobPage(db, j3.id, {sync: ok})]);
  d = (await j3.get()).data();
  assert.equal(d.processed, 3);
  assert.equal(d.done, true);

  // The same trigger event twice queues one job per chain and field.
  assert.equal(await queueFreeChainJobs(db, "evt-494", [ORG]), 2);
  assert.equal(await queueFreeChainJobs(db, "evt-494", [ORG]), 0);
  const q = await db.collection("storage_reader_jobs").where("org", "==", ORG).where("kind", "==", "free_chains").get();
  assert.equal(q.size, 2);
});
