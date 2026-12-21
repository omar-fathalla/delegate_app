/**
 * TAS-543: onDelegateDirectDocWrite. A delegate document written `pending`
 * straight from a client opens the delegate's one doc_reupload request and
 * alerts the super admin / technical support; the delegate stays active; the
 * delegate's own ID card waits on the request until approved.
 *
 * The Firestore emulator sends no real auth context to triggers (authType is
 * always `unknown`), so the client write is made here with the admin SDK and
 * the handler is called with the auth context injected (api_key + uid).
 *   npm run test:e2e:doc-reupload-request
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {deleteApp, getApp, getApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getFirestore} = require("../../functions/node_modules/firebase-admin/lib/firestore");
const {getStorage} = require("../../functions/node_modules/firebase-admin/lib/storage");

let fn;
let handleDirect;
let db;

const CLAIMS = {
  sup: {role: "supervisor", orgId: "o1", companyId: "c1"},
  sa: {role: "super-admin"},
  ts: {role: "technical_support"},
};
const ctx = (uid) => ({
  auth: {uid, token: {firebase: {sign_in_provider: "password"}, ...(CLAIMS[uid] || {})}},
  app: {appId: "fake"},
  rawRequest: {headers: {}},
});
const p1 = (uid) => `organizations/o1/companies/c1/delegates/${uid}`;
const p2 = (uid) => `organizations/o2/companies/c1/delegates/${uid}`;

const NID = {
  documentKey: "nationalityId",
  documentStatus: "approved",
  documentURL: "https://cdn.example/id-f.jpg",
  secondaryURL: "https://cdn.example/id-b.jpg",
  uploadedAt: "2026-01-01",
};
const PHOTO = {documentKey: "personalPhoto", documentStatus: "approved", documentURL: "https://cdn.example/p.jpg"};
const RCPT = {documentKey: "paymentReceipt", documentStatus: "approved", documentURL: "https://cdn.example/r.jpg"};

const active = (uid, org = "o1") => ({
  uid,
  status: "active",
  organizationUID: org,
  companyUID: "c1",
  fullName: `Delegate ${uid}`,
  companyName: "C1",
  documents: [{...PHOTO}, {...NID}, {...RCPT}],
});

async function twoCopies(uid) {
  await db.doc(p1(uid)).set(active(uid));
  await db.doc(p2(uid)).set(active(uid, "o2"));
}
async function oneCopy(uid) {
  await db.doc(p1(uid)).set(active(uid));
}

/** The app's direct write (ProfileScreen / UserProfileScreen) on one copy. */
function directPatch(data, docType, file) {
  const at = new Date().toISOString();
  const url = `https://cdn.example/${file}.jpg`;
  const path = `delegate_documents/${data.uid}/${file}.jpg`;
  const key = docType.startsWith("nationalId") ? "nationalityId" : docType;
  const docs = (data.documents || []).map((e) => ({...e}));
  let e = docs.find((x) => x.documentKey === key);
  if (!e) {
    e = {documentKey: key};
    docs.push(e);
  }
  if (docType === "nationalIdBack") {
    e.secondaryURL = url;
    e.secondaryPath = path;
  } else {
    e.documentURL = url;
    e.documentPath = path;
  }
  e.documentStatus = "pending";
  e.uploadedAt = at;
  delete e.reviewedBy;
  delete e.reviewedAt;
  const top = {
    personalPhoto: {profileImageUrl: url, personalPhotoURL: url, profileImagePath: path},
    paymentReceipt: {receiptImageUrl: url, receiptImagePath: path},
    nationalIdFront: {nationalIdFrontUrl: url, nationalIdFrontPath: path},
    nationalIdBack: {nationalIdBackUrl: url, nationalIdBackPath: path},
  }[docType];
  return {...data, ...top, documents: docs};
}

/** Writes like the client and returns one trigger event per copy. */
async function clientWrite(paths, docType, file) {
  const events = [];
  for (const p of paths) {
    const before = (await db.doc(p).get()).data();
    const after = directPatch(before, docType, file);
    await db.doc(p).set(after);
    const seg = p.split("/");
    events.push({orgId: seg[1], companyId: seg[3], delegateUid: seg[5], before, after});
  }
  return events;
}

const fire = (ev, authId, mode = "full", authType = "api_key") =>
  handleDirect(db, {...ev, authType, authId, mode});
const review = (requestId, approve, who = "sa", reason) => fn.reviewDocReuploadRequest.run(
  {requestId, approve, ...(reason ? {rejectionReason: reason} : {})}, ctx(who));
const sup = (uid, docType, file) => fn.supervisorReuploadDelegateDocument.run(
  {uid, docType, newUrl: `https://cdn.example/${file || docType}-${Date.now()}.jpg`}, ctx("sup"));

async function data(path) {
  return (await db.doc(path).get()).data();
}
const nidOf = (d) => d.documents.find((x) => x.documentKey === "nationalityId");
async function openRequests(uid) {
  const s = await db.collection("delegate_requests")
    .where("existingDelegateUid", "==", uid)
    .where("requestType", "==", "doc_reupload").get();
  return s.docs.map((d) => ({id: d.id, ...d.data()})).filter((r) => r.status === "pending");
}
async function alertsFor(requestId) {
  const s = await db.collection("notifications").where("requestId", "==", requestId).get();
  return s.docs.map((d) => ({id: d.id, ...d.data()}));
}
async function lockOf(uid) {
  const s = await db.doc(`doc_reupload_open/${uid}`).get();
  return s.exists ? s.data().requestId : undefined;
}

/** The privileged upload checks the Storage object: every object exists here. */
function patchStorageExists() {
  const storage = getStorage();
  const origBucket = storage.bucket.bind(storage);
  storage.bucket = (name) => {
    const bucket = origBucket(name);
    const origFile = bucket.file.bind(bucket);
    bucket.file = (path) => {
      const file = origFile(path);
      file.getMetadata = async () => [{name: path}];
      file.exists = async () => [true];
      return file;
    };
    return bucket;
  };
}

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  fn = require("../../functions/lib/index.js");
  patchStorageExists();
  handleDirect = require("../../functions/lib/direct_doc_write.js").handleDirectDocWrite;
  db = getFirestore();
  for (const o of ["o1", "o2"]) {
    await db.doc(`organizations/${o}`).set({name: o});
    await db.doc(`organizations/${o}/companies/c1`).set({name: "C1"});
  }
  await db.doc("users/sup").set({role: "supervisor", organizationUID: "o1", companyUID: "c1", name: "Sami"});
  await db.doc("users/sa").set({role: "super-admin"});
  await db.doc("users/ts").set({role: "technical_support"});
  await db.doc("users/ca").set({role: "admin", organizationUID: "o1", companyUID: "c1", name: "Mona"});
});

test.after(async () => {
  // The next file of the same npm script shares this emulator: leave it empty
  // (its reminder test counts every pending request).
  const project = getApp().options.projectId || process.env.GCLOUD_PROJECT;
  await fetch(`http://${process.env.FIRESTORE_EMULATOR_HOST}/emulator/v1/projects/${project}/databases/(default)/documents`,
    {method: "DELETE"});
  await Promise.all(getApps().map((a) => deleteApp(a)));
});

test("a delegate with two copies changes its photo: one request, one alert each, stays active", async () => {
  await twoCopies("e1");
  const evs = await clientWrite([p1("e1"), p2("e1")], "personalPhoto", "p-new");
  const res = [];
  for (const ev of evs) res.push(await fire(ev, "e1"));
  assert.deepEqual(res.map((r) => [r.action, r.writer, r.created]),
    [["request", "self", true], ["request", "self", false]]);
  const reqs = await openRequests("e1");
  assert.equal(reqs.length, 1);
  const req = reqs[0];
  assert.deepEqual(req.docKeys, ["personalPhoto"]);
  assert.equal(req.requestedByRole, "delegate");
  assert.equal(req.requestSource, "direct_write");
  assert.equal(req.profileImageUrl, "https://cdn.example/p-new.jpg", "the card shows the new photo");
  assert.equal(await lockOf("e1"), req.id);
  const alerts = await alertsFor(req.id);
  assert.deepEqual(alerts.map((a) => a.delegateUid).sort(), ["sa", "ts"]);
  assert.ok(alerts.every((a) => a.senderRole === "delegate"));
  for (const p of [p1("e1"), p2("e1")]) {
    const d = await data(p);
    assert.equal(d.status, "active");
    assert.equal(d.documents.find((x) => x.documentKey === "personalPhoto").documentStatus, "pending");
    assert.equal(d.openDocReuploadRequestId, undefined, "no pointer written on the copies");
  }
  // Approval: both copies approved, the active delegate untouched (Grok 10 Dec, minor 2).
  const ok = await review(req.id, true, "sa");
  assert.equal(ok.status, "approved");
  assert.equal(ok.delegateStatus, undefined);
  for (const p of [p1("e1"), p2("e1")]) {
    const d = await data(p);
    assert.equal(d.status, "active");
    assert.equal(d.documents.find((x) => x.documentKey === "personalPhoto").documentStatus, "approved");
    assert.equal((await db.collection(`${p}/statusHistory`).get()).size, 0, "no restore on an active delegate");
  }
  assert.equal(await lockOf("e1"), undefined, "closing frees the lock");
});

test("a company admin changes the ID card directly: request + alert, no revert, delegate stays active", async () => {
  await twoCopies("e2");
  const evs = await clientWrite([p1("e2"), p2("e2")], "nationalIdFront", "f-admin");
  for (const ev of evs) {
    const r = await fire(ev, "ca");
    assert.equal(r.writer, "client_other");
    assert.equal(r.reverted, false);
  }
  const [req] = await openRequests("e2");
  assert.deepEqual(req.docKeys, ["nationalityId"]);
  assert.equal(req.requestedByUid, "ca");
  assert.equal(req.requestedByRole, "admin");
  assert.equal(req.proposedNationalityIdEntry, undefined, "the card is on the copies, nothing waits on the request");
  const alerts = await alertsFor(req.id);
  assert.equal(alerts.length, 2);
  assert.match(alerts[0].body, /أدمن الشركة Mona/);
  for (const p of [p1("e2"), p2("e2")]) {
    const d = await data(p);
    assert.equal(d.status, "active", "user decision 10 Dec: stays active");
    assert.equal(d.statusReason, undefined);
    assert.equal(d.nationalIdFrontUrl, "https://cdn.example/f-admin.jpg");
    assert.equal(nidOf(d).documentStatus, "pending");
  }
  // Rejection alerts the admin who uploaded; the delegate stays active.
  const r = await review(req.id, false, "sa", "مش واضحة");
  assert.equal(r.status, "rejected");
  const rej = (await alertsFor(req.id)).filter((a) => a.type === "delegate_doc_reupload_rejected");
  assert.deepEqual(rej.map((a) => a.delegateUid), ["ca"]);
  for (const p of [p1("e2"), p2("e2")]) {
    const d = await data(p);
    assert.equal(d.status, "active");
    assert.equal(nidOf(d).documentStatus, "rejected");
  }
});

test("the delegate writes its own ID card: both copies go back, the card waits on one request", async () => {
  await twoCopies("e3");
  const evs = await clientWrite([p1("e3"), p2("e3")], "nationalIdFront", "f-self");
  const res = [];
  for (const ev of evs) res.push(await fire(ev, "e3"));
  assert.ok(res.every((r) => r.reverted), "each copy is reverted by its own event");
  // Retry of the same event: nothing reverted again, no second request or alert.
  const again = await fire(evs[0], "e3");
  assert.equal(again.action, "skip");
  const reqs = await openRequests("e3");
  assert.equal(reqs.length, 1);
  const req = reqs[0];
  assert.deepEqual(req.docTypes, ["nationalIdFront"]);
  assert.equal(req.proposedNationalIdFrontUrl, "https://cdn.example/f-self.jpg");
  assert.equal(req.proposedNationalityIdEntry.documentURL, "https://cdn.example/f-self.jpg");
  assert.equal((await alertsFor(req.id)).length, 2);
  for (const p of [p1("e3"), p2("e3")]) {
    const d = await data(p);
    assert.equal(d.status, "active");
    assert.equal(d.nationalIdFrontUrl, undefined, "the old top-level fields are back (none before)");
    assert.equal(nidOf(d).documentURL, NID.documentURL);
    assert.equal(nidOf(d).documentStatus, "approved");
    assert.equal(d.documents.find((x) => x.documentKey === "personalPhoto").documentURL, PHOTO.documentURL);
  }
  // The revert is a server write: its own event is skipped (no second request).
  const revertEv = {orgId: "o1", companyId: "c1", delegateUid: "e3", before: evs[0].after, after: await data(p1("e3"))};
  assert.equal((await fire(revertEv, undefined, "full", "unknown")).action, "skip");

  // Approval applies the card on both copies and closes the request.
  const ok = await review(req.id, true, "ts");
  assert.equal(ok.status, "approved");
  for (const p of [p1("e3"), p2("e3")]) {
    const d = await data(p);
    assert.equal(d.status, "active");
    assert.equal(d.nationalIdFrontUrl, "https://cdn.example/f-self.jpg");
    assert.equal(d.nationalIdFrontPath, "delegate_documents/e3/f-self.jpg");
    assert.equal(nidOf(d).documentURL, "https://cdn.example/f-self.jpg");
    assert.equal(nidOf(d).documentStatus, "approved");
    assert.equal(nidOf(d).reviewedBy, "ts");
  }
  const closed = await data(`delegate_requests/${req.id}`);
  assert.equal(closed.status, "approved");
  assert.equal(closed.proposedNationalityIdEntry, undefined);
});

test("rejecting the delegate's own card keeps the old one and alerts the delegate", async () => {
  await twoCopies("e4");
  for (const ev of await clientWrite([p1("e4"), p2("e4")], "nationalIdBack", "b-self")) await fire(ev, "e4");
  const [req] = await openRequests("e4");
  assert.deepEqual(req.docTypes, ["nationalIdBack"]);
  const r = await review(req.id, false, "sa", "مقصوصة");
  assert.equal(r.status, "rejected");
  for (const p of [p1("e4"), p2("e4")]) {
    const d = await data(p);
    assert.equal(d.status, "active");
    assert.equal(nidOf(d).secondaryURL, NID.secondaryURL);
    assert.equal(nidOf(d).documentStatus, "approved");
  }
  const rej = (await alertsFor(req.id)).filter((a) => a.type === "delegate_doc_reupload_rejected");
  assert.deepEqual(rej.map((a) => a.delegateUid), ["e4"]);
  assert.doesNotMatch(rej[0].body, /يرجع يشتغل/);
});

test("the request is deleted from the client, the lock stays: the next upload opens a new request", async () => {
  await oneCopy("e5");
  const [ev1] = await clientWrite([p1("e5")], "paymentReceipt", "r1");
  await fire(ev1, "e5");
  const [first] = await openRequests("e5");
  await db.doc(`delegate_requests/${first.id}`).delete();
  assert.equal(await lockOf("e5"), first.id, "stale lock");
  const [ev2] = await clientWrite([p1("e5")], "personalPhoto", "p2");
  const r = await fire(ev2, "e5");
  assert.equal(r.created, true);
  const reqs = await openRequests("e5");
  assert.equal(reqs.length, 1);
  assert.notEqual(reqs[0].id, first.id);
  assert.equal(await lockOf("e5"), reqs[0].id);
  // The supervisor callable joins it through the same lock.
  await sup("e5", "nationalIdFront");
  assert.equal((await openRequests("e5")).length, 1);
});

test("an old request with the pointer on one copy + an upload on the other copy: one request", async () => {
  await twoCopies("e6");
  const legacy = db.collection("delegate_requests").doc();
  await legacy.set({
    requestType: "doc_reupload", status: "pending", existingDelegateUid: "e6", organizationUID: "o1",
    companyUID: "c1", docKeys: ["nationalityId"], docTypes: ["nationalIdFront"], supervisorUid: "sup",
    createdAt: new Date().toISOString(),
  });
  await db.doc(p1("e6")).set({openDocReuploadRequestId: legacy.id}, {merge: true});
  const [ev] = await clientWrite([p2("e6")], "personalPhoto", "p-o2");
  const r = await fire(ev, "e6");
  assert.equal(r.requestId, legacy.id);
  assert.equal(r.created, false);
  assert.equal((await openRequests("e6")).length, 1);
  assert.deepEqual((await data(`delegate_requests/${legacy.id}`)).docKeys, ["nationalityId", "personalPhoto"]);
  assert.equal(await lockOf("e6"), legacy.id);
});

test("the supervisor callable and the trigger at the same time open one request", async () => {
  await oneCopy("e7");
  const [ev] = await clientWrite([p1("e7")], "paymentReceipt", "r-e7");
  await Promise.all([sup("e7", "personalPhoto"), fire(ev, "e7")]);
  const reqs = await openRequests("e7");
  assert.equal(reqs.length, 1);
  assert.deepEqual([...reqs[0].docKeys].sort(), ["paymentReceipt", "personalPhoto"]);
});

test("a supervisor write between the delegate's write and the revert is not undone", async () => {
  await oneCopy("e8");
  const [ev] = await clientWrite([p1("e8")], "nationalIdFront", "f-self-e8");
  await sup("e8", "nationalIdFront", "f-sup-e8");
  const r = await fire(ev, "e8");
  assert.equal(r.action, "skip");
  assert.equal(r.why, "superseded");
  const d = await data(p1("e8"));
  assert.match(d.nationalIdFrontUrl, /f-sup-e8/);
  const [req] = await openRequests("e8");
  assert.equal(req.proposedNationalityIdEntry, undefined, "the superseded card is not proposed");
});

test("server writes, log mode and registration are skipped", async () => {
  await oneCopy("e9");
  const [ev] = await clientWrite([p1("e9")], "personalPhoto", "p-e9");
  assert.equal((await fire(ev, "e9", "full", "service_account")).action, "skip");
  assert.equal((await fire(ev, "e9", "log")).action, "logged");
  assert.equal((await fire({...ev, after: {...ev.after, status: "pending"}}, "e9")).why, "not_eligible");
  assert.equal((await fire({...ev, after: ev.before}, "e9")).why, "no_pending_doc");
  assert.equal((await openRequests("e9")).length, 0);
  assert.equal(await lockOf("e9"), undefined);
});

test("request mode: the delegate's own ID card is not reverted, the request carries it", async () => {
  await oneCopy("e11");
  const [ev] = await clientWrite([p1("e11")], "nationalIdFront", "f-e11");
  const r = await fire(ev, "e11", "request");
  assert.equal(r.reverted, false);
  const [req] = await openRequests("e11");
  assert.deepEqual(req.docKeys, ["nationalityId"]);
  assert.equal(req.proposedNationalityIdEntry, undefined);
  assert.equal(nidOf(await data(p1("e11"))).documentStatus, "pending");
});

test("the profile review mode applies a proposed card on every copy and closes the request", async () => {
  await twoCopies("e10");
  for (const ev of await clientWrite([p1("e10"), p2("e10")], "nationalIdFront", "f-e10")) await fire(ev, "e10");
  const [req] = await openRequests("e10");
  const r = await fn.privilegedReuploadDelegateDocument.run(
    {uid: "e10", organizationUID: "o1", companyUID: "c1", docType: "nationalIdFront", approve: true}, ctx("sa"));
  assert.equal(r.documentStatus, "approved");
  for (const p of [p1("e10"), p2("e10")]) {
    const d = await data(p);
    assert.equal(d.nationalIdFrontUrl, "https://cdn.example/f-e10.jpg");
    assert.equal(nidOf(d).documentStatus, "approved");
    assert.equal(d.status, "active");
  }
  assert.equal((await data(`delegate_requests/${req.id}`)).status, "approved");
  assert.equal(await lockOf("e10"), undefined);
});

test("a supervisor's newer ID card replaces the delegate's proposed one: approval keeps the supervisor's", async () => {
  await oneCopy("e13");
  for (const ev of await clientWrite([p1("e13")], "nationalIdFront", "f-self-e13")) await fire(ev, "e13");
  const [req] = await openRequests("e13");
  assert.ok(req.proposedNationalityIdEntry, "the delegate's card waits on the request");
  await sup("e13", "nationalIdFront", "f-sup-e13");
  const mid = await data(`delegate_requests/${req.id}`);
  assert.equal(mid.proposedNationalityIdEntry, undefined, "the supervisor's card drops the proposal");
  assert.equal(mid.proposedNationalIdFrontUrl, undefined);
  const ok = await review(req.id, true, "sa");
  assert.equal(ok.status, "approved");
  const d = await data(p1("e13"));
  assert.match(d.nationalIdFrontUrl, /f-sup-e13/);
  assert.match(nidOf(d).documentURL, /f-sup-e13/);
  assert.equal(nidOf(d).documentStatus, "approved");
  assert.equal(d.status, "active", "the supervisor's card is approved: the delegate comes back");
});

test("a second own ID card replaces the first proposal in full (no field of the first survives)", async () => {
  await oneCopy("e16");
  for (const ev of await clientWrite([p1("e16")], "nationalIdFront", "f1-e16")) await fire(ev, "e16");
  const [ev2] = await clientWrite([p1("e16")], "nationalIdBack", "b2-e16");
  await fire(ev2, "e16");
  const [req] = await openRequests("e16");
  assert.equal(req.proposedNationalIdFrontUrl, undefined, "the first card's front is not kept");
  assert.equal(req.proposedNationalIdBackUrl, "https://cdn.example/b2-e16.jpg");
});

test("a copy with no documents list does not break the review", async () => {
  await oneCopy("e14");
  const bare = active("e14", "o2");
  delete bare.documents;
  await db.doc(p2("e14")).set(bare);
  for (const ev of await clientWrite([p1("e14")], "personalPhoto", "p-e14")) await fire(ev, "e14");
  const [req] = await openRequests("e14");
  const ok = await review(req.id, true, "sa");
  assert.equal(ok.status, "approved");
  assert.equal((await data(p2("e14"))).documents, undefined, "the bare copy keeps no list");
});

test("a super admin upload replaces the pending photo on every copy and closes the request", async () => {
  await twoCopies("e15");
  for (const ev of await clientWrite([p1("e15"), p2("e15")], "personalPhoto", "p-e15")) await fire(ev, "e15");
  const [req] = await openRequests("e15");
  const bucket = getStorage().bucket().name;
  const url = `https://firebasestorage.googleapis.com/v0/b/${bucket}/o/delegate_documents%2Fe15%2Fpersonal_sa.jpg?alt=media`;
  await fn.privilegedReuploadDelegateDocument.run(
    {uid: "e15", organizationUID: "o1", companyUID: "c1", docType: "personalPhoto", newUrl: url}, ctx("sa"));
  for (const p of [p1("e15"), p2("e15")]) {
    const e = (await data(p)).documents.find((x) => x.documentKey === "personalPhoto");
    assert.equal(e.documentStatus, "approved", p);
    assert.equal(e.documentURL, url, p);
  }
  assert.equal((await data(`delegate_requests/${req.id}`)).status, "approved");
  assert.equal(await lockOf("e15"), undefined);
});

test("backfill-doc-reupload-locks: writes a lock for each delegate with a pending request, once", async () => {
  const {backfill} = require("../../functions/scripts/backfill-doc-reupload-locks.js");
  const old = db.collection("delegate_requests").doc();
  await old.set({
    requestType: "doc_reupload", status: "pending", existingDelegateUid: "e12", createdAt: "2026-12-01T00:00:00Z",
  });
  const dry = await backfill(db, false);
  assert.ok(dry.written >= 1);
  assert.equal(await lockOf("e12"), undefined, "dry run writes nothing");
  await backfill(db, true);
  assert.equal(await lockOf("e12"), old.id);
  const again = await backfill(db, true);
  assert.equal(again.written, 0, "second run: every lock already points to a pending request");
});
