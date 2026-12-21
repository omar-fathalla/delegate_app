/**
 * TAS-534: a supervisor's document re-upload opens a `doc_reupload` request
 * that the super admin / technical support see, get alerted about, review,
 * and get reminded of after 24 hours. Firestore emulator, real admin SDK.
 *   npm run test:e2e:doc-reupload-request
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {deleteApp, getApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getFirestore} = require("../../functions/node_modules/firebase-admin/lib/firestore");
const {getStorage} = require("../../functions/node_modules/firebase-admin/lib/storage");

let fn;
let remindRun;
let db;
let BUCKET;

const CLAIMS = {
  sup: {role: "supervisor", orgId: "o1", companyId: "c1"},
  sa: {role: "super-admin"},
  ts: {role: "technical_support"},
  ca: {role: "admin", orgId: "o1", companyId: "c1"},
};
const ctx = (uid) => ({
  auth: {uid, token: {firebase: {sign_in_provider: "password"}, ...(CLAIMS[uid] || {})}},
  app: {appId: "fake"},
  rawRequest: {headers: {}},
});
const delPath = (uid) => `organizations/o1/companies/c1/delegates/${uid}`;

const NID = {
  documentKey: "nationalityId",
  documentStatus: "approved",
  documentURL: "https://cdn.example/id-f.jpg",
  secondaryURL: "https://cdn.example/id-b.jpg",
  uploadedAt: "2026-01-01",
};
const PHOTO = {documentKey: "personalPhoto", documentStatus: "approved", documentURL: "https://cdn.example/p.jpg"};
const RCPT = {documentKey: "paymentReceipt", documentStatus: "approved", documentURL: "https://cdn.example/r.jpg"};

const active = (uid) => ({
  uid,
  status: "active",
  organizationUID: "o1",
  companyUID: "c1",
  fullName: `Delegate ${uid}`,
  companyName: "C1",
  documents: [{...PHOTO}, {...NID}, {...RCPT}],
});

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

async function code(promise) {
  try {
    return {ok: true, data: await promise};
  } catch (e) {
    return {ok: false, code: e.code, reason: e.details?.reason ?? String(e.message || "")};
  }
}

const sup = (uid, docType, file) => fn.supervisorReuploadDelegateDocument.run(
  {uid, docType, newUrl: `https://cdn.example/${file || docType}-${Date.now()}.jpg`}, ctx("sup"));
const review = (requestId, approve, who = "sa", reason) => fn.reviewDocReuploadRequest.run(
  {requestId, approve, ...(reason ? {rejectionReason: reason} : {})}, ctx(who));

async function delegate(uid) {
  return (await db.doc(delPath(uid)).get()).data();
}
async function openRequests(uid) {
  const s = await db.collection("delegate_requests")
    .where("existingDelegateUid", "==", uid)
    .where("requestType", "==", "doc_reupload").get();
  return s.docs.map((d) => ({id: d.id, ...d.data()}));
}
async function alertsFor(requestId) {
  const s = await db.collection("notifications").where("requestId", "==", requestId).get();
  return s.docs.map((d) => ({id: d.id, ...d.data()}));
}
async function lockOf(uid) {
  const s = await db.doc(`doc_reupload_open/${uid}`).get();
  return s.exists ? s.data().requestId : undefined;
}

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  fn = require("../../functions/lib/index.js");
  remindRun = require("../../functions/lib/doc_reupload_request.js").remindPendingDocReuploadsRun;
  patchStorageExists();
  db = getFirestore();
  BUCKET = getStorage().bucket().name;
  await db.doc("organizations/o1").set({name: "O1"});
  await db.doc("organizations/o1/companies/c1").set({name: "C1"});
  await db.doc("users/sup").set({role: "supervisor", organizationUID: "o1", companyUID: "c1", name: "Sami"});
  await db.doc("users/sa").set({role: "super-admin"});
  await db.doc("users/ts").set({role: "technical_support"});
  await db.doc("users/ca").set({role: "admin", organizationUID: "o1", companyUID: "c1"});
});

test.after(async () => { await Promise.all(getApps().map((a) => deleteApp(a))); });

test("ID front opens one request and alerts each super admin and technical support once", async () => {
  await db.doc(delPath("d1")).set(active("d1"));
  const r = await sup("d1", "nationalIdFront");
  assert.equal(r.status, "pending");
  const reqs = await openRequests("d1");
  assert.equal(reqs.length, 1);
  const req = reqs[0];
  assert.equal(req.status, "pending");
  assert.deepEqual(req.docKeys, ["nationalityId"]);
  assert.equal(req.supervisorUid, "sup");
  assert.equal(req.companyUID, "c1");
  // TAS-534 review (1): the request carries the new file, so the card shows it.
  assert.match(String(req.nationalIdFrontUrl), /^https:\/\/cdn\.example\/nationalIdFront-/);
  assert.equal(req.nationalIdFrontPath, undefined, "no path sent, no delete sentinel on create");
  // TAS-543: the lock doc names the open request; no pointer on the delegate copy.
  assert.equal(await lockOf("d1"), req.id);
  assert.equal((await delegate("d1")).openDocReuploadRequestId, undefined);
  const alerts = await alertsFor(req.id);
  assert.deepEqual(alerts.map((a) => a.delegateUid).sort(), ["sa", "ts"]);
  assert.ok(alerts.every((a) => a.type === "delegate_doc_reupload_request"));
  assert.ok(alerts.every((a) => a.id === `doc_reupload_${req.id}_${a.delegateUid}`));

  // Decision 2: the back side while the delegate is pending joins the same request, no new alert.
  const back = await code(sup("d1", "nationalIdBack"));
  assert.equal(back.ok, true, back.reason);
  const again = await openRequests("d1");
  assert.equal(again.length, 1);
  assert.deepEqual(again[0].docTypes, ["nationalIdFront", "nationalIdBack"]);
  assert.match(String(again[0].nationalIdBackUrl), /nationalIdBack-/, "the back side joins the request card");
  assert.ok(again[0].nationalIdFrontUrl, "the front stays");
  assert.equal((await alertsFor(req.id)).length, 2);

  // A photo still needs an active delegate.
  const photo = await code(sup("d1", "personalPhoto"));
  assert.equal(photo.ok, false);
});

test("approving the request restores the delegate and closes it; a later upload opens a new one", async () => {
  await db.doc(delPath("d2")).set(active("d2"));
  await sup("d2", "nationalIdFront");
  const [req] = await openRequests("d2");
  const denied = await code(review(req.id, true, "ca"));
  assert.equal(denied.ok, false, "company admin cannot review");
  const ok = await review(req.id, true, "ts");
  assert.equal(ok.status, "approved");
  assert.equal(ok.delegateStatus, "active");
  const d = await delegate("d2");
  assert.equal(d.status, "active");
  assert.equal(d.statusReason, undefined);
  assert.equal(await lockOf("d2"), undefined, "closing the request frees the lock");
  assert.equal(d.documents.find((e) => e.documentKey === "nationalityId").documentStatus, "approved");
  const closed = (await db.doc(`delegate_requests/${req.id}`).get()).data();
  assert.equal(closed.status, "approved");
  assert.equal(closed.reviewedBy, "ts");
  const twice = await code(review(req.id, true, "sa"));
  assert.equal(twice.ok, false, "already reviewed");

  await sup("d2", "nationalIdFront");
  const all = await openRequests("d2");
  assert.equal(all.length, 2);
  const fresh = all.find((x) => x.status === "pending");
  assert.notEqual(fresh.id, req.id);
  assert.equal((await alertsFor(fresh.id)).length, 2, "a new request alerts again");
});

test("rejecting leaves the delegate pending, and the supervisor can send another card", async () => {
  await db.doc(delPath("d3")).set(active("d3"));
  await sup("d3", "nationalIdFront");
  const [req] = await openRequests("d3");
  const noReason = await code(review(req.id, false));
  assert.equal(noReason.ok, false);
  const r = await review(req.id, false, "sa", "صورة مش واضحة");
  assert.equal(r.status, "rejected");
  const d = await delegate("d3");
  assert.equal(d.status, "pending");
  assert.equal(d.statusReason, "supervisor_id_reupload");
  assert.equal(await lockOf("d3"), undefined);
  // TAS-534 review (4): the supervisor gets one alert.
  const rejAlerts = (await alertsFor(req.id)).filter((a) => a.type === "delegate_doc_reupload_rejected");
  assert.equal(rejAlerts.length, 1);
  assert.equal(rejAlerts[0].id, `doc_reupload_rejected_${req.id}`);
  assert.equal(rejAlerts[0].delegateUid, "sup");
  assert.equal(rejAlerts[0].companyUID, "c1");
  assert.match(rejAlerts[0].body, /صورة مش واضحة/);
  const again = await code(sup("d3", "nationalIdFront"));
  assert.equal(again.ok, true, again.reason);
  const pending = (await openRequests("d3")).filter((x) => x.status === "pending");
  assert.equal(pending.length, 1);
});

test("the review mode on the profile closes the request too", async () => {
  await db.doc(delPath("d4")).set(active("d4"));
  await sup("d4", "nationalIdFront");
  const [req] = await openRequests("d4");
  const r = await fn.privilegedReuploadDelegateDocument.run(
    {uid: "d4", organizationUID: "o1", companyUID: "c1", docType: "nationalIdFront", approve: true}, ctx("sa"));
  assert.equal(r.delegateStatus, "active");
  assert.equal((await db.doc(`delegate_requests/${req.id}`).get()).data().status, "approved");
  assert.equal(await lockOf("d4"), undefined);
});

test("a privileged upload of the ID card restores the delegate and closes the request (Grok 3a)", async () => {
  await db.doc(delPath("d5")).set(active("d5"));
  await sup("d5", "nationalIdFront");
  const [req] = await openRequests("d5");
  const url = `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/delegate_documents%2Fd5%2Fnid_new.jpg?alt=media`;
  const r = await fn.privilegedReuploadDelegateDocument.run(
    {uid: "d5", organizationUID: "o1", companyUID: "c1", docType: "nationalIdFront", newUrl: url}, ctx("ts"));
  assert.equal(r.documentStatus, "approved");
  assert.equal(r.delegateStatus, "active");
  const d = await delegate("d5");
  assert.equal(d.status, "active");
  assert.equal(d.statusReason, undefined);
  assert.equal((await db.doc(`delegate_requests/${req.id}`).get()).data().status, "approved");
});

test("a photo re-upload keeps the delegate active and still opens a request", async () => {
  await db.doc(delPath("d6")).set(active("d6"));
  const r = await sup("d6", "personalPhoto");
  assert.equal(r.status, "active");
  const [req] = await openRequests("d6");
  assert.deepEqual(req.docKeys, ["personalPhoto"]);
  const ok = await review(req.id, true);
  assert.equal(ok.status, "approved");
  assert.equal(ok.delegateStatus, undefined);
  assert.equal((await delegate("d6")).status, "active");
});

test("approveDelegateDocuments refuses a doc_reupload request", async () => {
  await db.doc(delPath("d7")).set(active("d7"));
  await sup("d7", "nationalIdFront");
  const [req] = await openRequests("d7");
  const r = await code(fn.approveDelegateDocuments.run(
    {requestId: req.id, organizationUIDs: ["o1"]}, ctx("sa")));
  assert.equal(r.ok, false);
  assert.match(String(r.reason), /unsupported_request_type/);
  assert.equal((await db.doc(`delegate_requests/${req.id}`).get()).data().status, "pending");
});

test("reminder after 24 hours, once per recipient (decision 1)", async () => {
  await db.doc(delPath("d8")).set(active("d8"));
  await sup("d8", "nationalIdFront");
  const [req] = await openRequests("d8");
  const created = Date.parse(req.createdAt);
  const early = await remindRun(db, created + 23 * 3600 * 1000);
  assert.equal(early.reminded, 0);
  const due = await remindRun(db, created + 25 * 3600 * 1000);
  assert.ok(due.reminded >= 1);
  const reminders = (await alertsFor(req.id)).filter((a) => a.id.startsWith("doc_reupload_reminder_"));
  assert.deepEqual(reminders.map((a) => a.delegateUid).sort(), ["sa", "ts"]);
  const later = await remindRun(db, created + 49 * 3600 * 1000);
  const remindedAgain = (await alertsFor(req.id)).filter((a) => a.id.startsWith("doc_reupload_reminder_"));
  assert.equal(remindedAgain.length, 2);
  assert.equal(later.reminded, 0, "each request is reminded once");
});

test("rejecting from the profile review mode closes the request and alerts the supervisor once", async () => {
  await db.doc(delPath("d9")).set(active("d9"));
  await sup("d9", "nationalIdFront");
  const [req] = await openRequests("d9");
  const r = await fn.privilegedReuploadDelegateDocument.run(
    {uid: "d9", organizationUID: "o1", companyUID: "c1", docType: "nationalIdFront", approve: false,
      rejectionReason: "مقصوصة"}, ctx("sa"));
  assert.equal(r.documentStatus, "rejected");
  assert.equal((await db.doc(`delegate_requests/${req.id}`).get()).data().status, "rejected");
  const d = await delegate("d9");
  assert.equal(d.status, "pending");
  assert.equal(await lockOf("d9"), undefined);
  const rej = (await alertsFor(req.id)).filter((a) => a.type === "delegate_doc_reupload_rejected");
  assert.deepEqual(rej.map((a) => a.delegateUid), ["sup"]);
});

test("a suspended delegate is refused and stays suspended", async () => {
  await db.doc(delPath("d10")).set({...active("d10"), status: "suspended"});
  const r = await code(sup("d10", "nationalIdFront"));
  assert.equal(r.ok, false);
  assert.equal((await delegate("d10")).status, "suspended");
  assert.equal((await openRequests("d10")).length, 0);
});

test("a failed recipients query does not mark the reminder sent (review 5)", async () => {
  await db.doc(delPath("d11")).set(active("d11"));
  await sup("d11", "nationalIdFront");
  const [req] = await openRequests("d11");
  const created = Date.parse(req.createdAt);
  const broken = {
    collection: (name) => name === "users" ?
      {where: () => ({get: async () => { throw new Error("users query down"); }})} :
      db.collection(name),
  };
  await remindRun(broken, created + 25 * 3600 * 1000);
  assert.equal((await db.doc(`delegate_requests/${req.id}`).get()).data().reminderSentAt, undefined);
  const retry = await remindRun(db, created + 26 * 3600 * 1000);
  assert.ok(retry.reminded >= 1, "the next run sends it");
  assert.ok((await db.doc(`delegate_requests/${req.id}`).get()).data().reminderSentAt);
});

test("approving with a stale lastUploadAt is refused after the request was extended (review 2)", async () => {
  await db.doc(delPath("d12")).set(active("d12"));
  await sup("d12", "nationalIdFront");
  const [seen] = await openRequests("d12");
  await new Promise((r) => setTimeout(r, 5));
  await sup("d12", "nationalIdBack");
  const [now] = await openRequests("d12");
  assert.notEqual(now.lastUploadAt, seen.lastUploadAt);
  const stale = await code(fn.reviewDocReuploadRequest.run(
    {requestId: seen.id, approve: true, lastUploadAt: seen.lastUploadAt}, ctx("sa")));
  assert.equal(stale.ok, false);
  assert.equal(stale.code, "failed-precondition");
  assert.equal((await db.doc(`delegate_requests/${seen.id}`).get()).data().status, "pending");
  assert.equal((await delegate("d12")).status, "pending");
  const ok = await fn.reviewDocReuploadRequest.run(
    {requestId: now.id, approve: true, lastUploadAt: now.lastUploadAt}, ctx("sa"));
  assert.equal(ok.status, "approved");
  assert.equal(ok.delegateStatus, "active");
});

// TAS-608: closing the doc_reupload request and the privileged ID upload go
// through the same restore as the profile review: after the period's reset a
// web delegate comes back held until it pays.
test("TAS-608: after the period's reset, request approval and ID upload hold an unpaid web delegate", async () => {
  const periodCode = require("../../functions/lib/billing_cycle.js").periodCodeAt(new Date());
  const markerRef = require("../../functions/lib/id_review_restore.js").billingCycleMarkerRef(db, "o1", periodCode);
  const prevMode = process.env.HOLDS_AUTHORITY_MODE;
  process.env.HOLDS_AUTHORITY_MODE = "authoritative";
  try {
    await markerRef.set({orgId: "o1", periodCode, web: {at: new Date().toISOString(), by: "orgadmin"}});
    // 1) reviewDocReuploadRequest
    await db.doc(delPath("d608a")).set(active("d608a"));
    await sup("d608a", "nationalIdFront");
    const [req] = await openRequests("d608a");
    const ok = await review(req.id, true, "ts");
    assert.equal(ok.status, "approved");
    assert.equal(ok.delegateStatus, "suspended");
    let d = await delegate("d608a");
    assert.equal(d.status, "suspended");
    assert.equal(d.statusReason, "billing_cycle_reset");
    assert.equal(d.holds.billing_cycle_reset.periodCode, periodCode);
    assert.equal(d.isPrinted, false);
    // 2) privileged upload of the ID card (the replace path)
    await db.doc(delPath("d608b")).set(active("d608b"));
    await sup("d608b", "nationalIdFront");
    const url = `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/delegate_documents%2Fd608b%2Fnid_new.jpg?alt=media`;
    const r = await fn.privilegedReuploadDelegateDocument.run(
      {uid: "d608b", organizationUID: "o1", companyUID: "c1", docType: "nationalIdFront", newUrl: url}, ctx("ts"));
    assert.equal(r.delegateStatus, "suspended");
    d = await delegate("d608b");
    assert.equal(d.status, "suspended");
    assert.equal(d.statusReason, "billing_cycle_reset");
    // 3) an app delegate is not held on either path
    await db.doc(delPath("d608c")).set({...active("d608c"), source: "app"});
    await sup("d608c", "nationalIdFront");
    const [reqC] = await openRequests("d608c");
    assert.equal((await review(reqC.id, true, "ts")).delegateStatus, "active");
    assert.equal((await delegate("d608c")).status, "active");
  } finally {
    await markerRef.delete();
    if (prevMode === undefined) delete process.env.HOLDS_AUTHORITY_MODE;
    else process.env.HOLDS_AUTHORITY_MODE = prevMode;
  }
});
