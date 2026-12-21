/**
 * privilegedReuploadDelegateDocument against Firestore emulator (real admin).
 * npm run test:e2e:privileged-reupload
 */
const test = require("node:test");
const assert = require("node:assert/strict");
const {deleteApp, getApps} = require("../../functions/node_modules/firebase-admin/lib/app");
const {getFirestore} = require("../../functions/node_modules/firebase-admin/lib/firestore");
const {getStorage} = require("../../functions/node_modules/firebase-admin/lib/storage");

let fn;
// TAS-23: the callables read the caller role and scope from the token claims.
const CLAIMS = {
  tech: {role: "technical_support"},
  sa: {role: "super-admin"},
  sup: {role: "supervisor", orgId: "o1", companyId: "c1"},
};
const ctx = (uid) => ({auth: {uid, token: {firebase: {sign_in_provider: "password"}, ...(CLAIMS[uid] || {})}}, rawRequest: {headers: {}}});

let db;
let BUCKET;
let storageUrl;

const delPath = (org, co, uid) => `organizations/${org}/companies/${co}/delegates/${uid}`;

function patchStorageExists() {
  const storage = getStorage();
  const origBucket = storage.bucket.bind(storage);
  storage.bucket = (name) => {
    const bucket = origBucket(name);
    const origFile = bucket.file.bind(bucket);
    bucket.file = (path) => {
      const file = origFile(path);
      // TAS-902: a "missing_" file name stands for an object never uploaded.
      const missing = String(path).includes("missing_");
      // TAS-913: an "outage_" file name stands for Storage failing both checks.
      const outage = String(path).includes("outage_");
      file.getMetadata = async () => {
        if (missing || outage) throw new Error("No such object");
        return [{name: path}];
      };
      file.exists = async () => {
        if (outage) throw new Error("Storage unavailable");
        return [!missing];
      };
      return file;
    };
    return bucket;
  };
}

async function code(promise) {
  try {
    return {ok: true, data: await promise};
  } catch (e) {
    return {
      ok: false,
      code: e.code,
      reason: String(e.message || ""),
      details: e.details,
    };
  }
}

test.before(async () => {
  assert.ok(process.env.FIRESTORE_EMULATOR_HOST, "run under the Firestore emulator");
  fn = require("../../functions/lib/index.js");
  patchStorageExists();
  db = getFirestore();
  BUCKET = getStorage().bucket().name;
  storageUrl = (uid, file) =>
    `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/delegate_documents%2F${uid}%2F${file}?alt=media`;

  const photoApproved = {
    documentKey: "personalPhoto",
    documentStatus: "approved",
    documentURL: storageUrl("d1", "personalPhoto_0.jpg"),
    uploadedAt: "2026-01-01",
    reviewedBy: "x",
    reviewedAt: "2026-01-01",
  };
  const baseActive = (org, co, uid, docs) => ({
    uid,
    status: "active",
    organizationUID: org,
    companyUID: co,
    phoneNumber: "01011111111",
    profileImageUrl: photoApproved.documentURL,
    personalPhotoURL: photoApproved.documentURL,
    photoURL: photoApproved.documentURL,
    documents: docs,
  });

  await db.doc("organizations/o1").set({name: "O1"});
  await db.doc("organizations/o1/companies/c1").set({name: "C1"});
  await db.doc("users/tech").set({role: "technical_support", organizationUID: "o1"});
  await db.doc("users/sa").set({role: "super-admin"});
  await db.doc("users/sup").set({role: "supervisor", organizationUID: "o1", companyUID: "c1"});
  await db.doc(delPath("o1", "c1", "d1")).set(baseActive("o1", "c1", "d1", [photoApproved]));
  await db.doc(delPath("o1", "c1", "d-pend")).set({
    ...baseActive("o1", "c1", "d-pend", [{
      documentKey: "personalPhoto",
      documentStatus: "pending",
      documentURL: storageUrl("d-pend", "personalPhoto_0.jpg"),
      uploadedAt: "2026-01-01",
    }]),
    status: "pending",
  });
});

test.after(async () => { await Promise.all(getApps().map((a) => deleteApp(a))); });

const callTech = (payload) =>
  fn.privilegedReuploadDelegateDocument.run(payload, ctx("tech"));

test("tech replaces photo as approved without flipping delegate status", async () => {
  const url = storageUrl("d1", "personalPhoto_new.jpg");
  const r = await callTech({
    uid: "d1",
    organizationUID: "o1",
    companyUID: "c1",
    docType: "personalPhoto",
    newUrl: url,
  });
  assert.equal(r.documentStatus, "approved");
  const data = (await db.doc(delPath("o1", "c1", "d1")).get()).data();
  assert.equal(data.status, "active");
});

test("tech approves pending photo via review mode", async () => {
  const r = await callTech({
    uid: "d-pend",
    organizationUID: "o1",
    companyUID: "c1",
    docType: "personalPhoto",
    approve: true,
  });
  assert.equal(r.documentStatus, "approved");
});

test("review mode rejects approving already-approved doc", async () => {
  const r = await code(callTech({
    uid: "d1",
    organizationUID: "o1",
    companyUID: "c1",
    docType: "personalPhoto",
    approve: true,
  }));
  assert.equal(r.ok, false);
  assert.match(String(r.code), /failed-precondition|not-found/);
});

test("rejects path traversal in storage URL", async () => {
  const url =
    `https://firebasestorage.googleapis.com/v0/b/${BUCKET}/o/` +
    "delegate_documents%2Fd1%2F..%2Fd2%2Fevil.jpg";
  const r = await code(callTech({
    uid: "d1",
    organizationUID: "o1",
    companyUID: "c1",
    docType: "personalPhoto",
    newUrl: url,
  }));
  assert.equal(r.ok, false);
  assert.match(String(r.code), /invalid-argument/);
});

test("rejects external storage URL", async () => {
  const r = await code(callTech({
    uid: "d1",
    organizationUID: "o1",
    companyUID: "c1",
    docType: "personalPhoto",
    newUrl: "https://cdn.example/evil.jpg",
  }));
  assert.equal(r.ok, false);
});

test("supervisor cannot call privileged reupload", async () => {
  const r = await code(fn.privilegedReuploadDelegateDocument.run({
    uid: "d1",
    organizationUID: "o1",
    companyUID: "c1",
    docType: "personalPhoto",
    newUrl: storageUrl("d1", "x.jpg"),
  }, ctx("sup")));
  assert.equal(r.ok, false);
  assert.match(String(r.code), /permission-denied/);
});
// TAS-373: a delegate a supervisor sent back to review (new ID card) is
// restored by approving the ID document, and only that.
test("approving the replaced ID card restores the delegate; reject keeps it pending", async () => {
  const idPending = (uid) => ({
    uid,
    status: "pending",
    statusReason: "supervisor_id_reupload",
    organizationUID: "o1",
    companyUID: "c1",
    documents: [{documentKey: "nationalityId", documentStatus: "pending", documentURL: "x", uploadedAt: "2026-11-28"}],
  });
  await db.doc(delPath("o1", "c1", "d-id-ok")).set(idPending("d-id-ok"));
  await db.doc(delPath("o1", "c1", "d-id-no")).set(idPending("d-id-no"));

  const ok = await callTech({uid: "d-id-ok", organizationUID: "o1", companyUID: "c1", docType: "nationalIdFront", approve: true});
  assert.equal(ok.delegateStatus, "active");
  const a = (await db.doc(delPath("o1", "c1", "d-id-ok")).get()).data();
  assert.equal(a.status, "active");
  assert.equal(a.statusReason, undefined);

  await callTech({uid: "d-id-no", organizationUID: "o1", companyUID: "c1", docType: "nationalIdFront",
    approve: false, rejectionReason: "صورة مش واضحة"});
  const b = (await db.doc(delPath("o1", "c1", "d-id-no")).get()).data();
  assert.equal(b.status, "pending");
  assert.equal(b.statusReason, "supervisor_id_reupload");
});

test("approving a document of a new pending delegate does not activate it", async () => {
  await db.doc(delPath("o1", "c1", "d-new")).set({
    uid: "d-new", status: "pending", organizationUID: "o1", companyUID: "c1",
    documents: [{documentKey: "nationalityId", documentStatus: "pending", documentURL: "x", uploadedAt: "2026-11-28"}],
  });
  const r = await callTech({uid: "d-new", organizationUID: "o1", companyUID: "c1", docType: "nationalIdFront", approve: true});
  assert.equal(r.delegateStatus, undefined);
  assert.equal((await db.doc(delPath("o1", "c1", "d-new")).get()).get("status"), "pending");
});

// TAS-608 (user decision 30 Nov, option 1): a web delegate whose ID card was
// under review when the period reset ran comes back held until it pays.
const billing = () => require("../../functions/lib/start_billing_cycle.js");
const markers = () => require("../../functions/lib/id_review_restore.js");
const periodNow = () => require("../../functions/lib/billing_cycle.js").periodCodeAt(new Date());

async function withMode(mode, fnc) {
  const prev = process.env.HOLDS_AUTHORITY_MODE;
  process.env.HOLDS_AUTHORITY_MODE = mode;
  try {
    return await fnc();
  } finally {
    if (prev === undefined) delete process.env.HOLDS_AUTHORITY_MODE;
    else process.env.HOLDS_AUTHORITY_MODE = prev;
  }
}

async function seedOrg(org, delegates) {
  await db.doc(`organizations/${org}`).set({name: org});
  await db.doc(`organizations/${org}/companies/c1`).set({name: "C1", totalApprovedDelegates: 3});
  for (const [uid, extra] of Object.entries(delegates)) {
    await db.doc(delPath(org, "c1", uid)).set({
      uid, status: "pending", statusReason: "supervisor_id_reupload", organizationUID: org, companyUID: "c1",
      documents: [{documentKey: "nationalityId", documentStatus: "pending", documentURL: "x", uploadedAt: "2026-11-28"}],
      ...extra,
    });
  }
}

const approveId = (org, uid) => callTech({uid, organizationUID: org, companyUID: "c1", docType: "nationalIdFront", approve: true});

test("TAS-608 authoritative: the reset skipped the pending web delegate, the approval holds it", async () => {
  await withMode("authoritative", async () => {
    await seedOrg("o608a", {"w1": {}, "app1": {source: "app"}, "paid1": {}});
    await db.doc(`subscription_coverage/${periodNow()}_paid1`).set({requestId: "r1", uid: "paid1", status: "paid"});
    const run = await billing().runStartBillingCycle(db, {orgId: "o608a", cycleId: "cy608a", actor: "sa"});
    assert.equal(run.state, "done");
    assert.equal(run.counts.byReason.status_not_actionable, 3, "the pending delegates were skipped");
    const marker = (await db.doc(`billing_cycle_markers/o608a_${periodNow()}`).get()).data();
    assert.equal(marker.app.cycleId, "cy608a");

    const r = await approveId("o608a", "w1");
    assert.equal(r.delegateStatus, "suspended");
    const w = (await db.doc(delPath("o608a", "c1", "w1")).get()).data();
    assert.equal(w.status, "suspended");
    assert.equal(w.statusReason, "billing_cycle_reset");
    assert.equal(w.holds.billing_cycle_reset.source, "idReviewRestore");
    assert.equal(w.holds.billing_cycle_reset.cycleId, "cy608a");
    assert.equal(w.statusVersion, 1);
    assert.equal(w.isPrinted, false, "out of the card print queue (Grok #756 point 1)");
    const hist = await db.collection(`${delPath("o608a", "c1", "w1")}/statusHistory`).get();
    assert.equal(hist.size, 1);
    assert.equal(hist.docs[0].get("to"), "suspended");
    const shards = await db.collection("billing_cycles/o608a_cy608a/prior_shards").get();
    assert.ok(shards.docs.some((s) => s.get("key") === delPath("o608a", "c1", "w1")), "prior on the run for the rollback");

    // App delegates come back active, without a hold.
    for (const uid of ["app1", "paid1"]) {
      assert.equal((await approveId("o608a", uid)).delegateStatus, "active", uid);
      const d = (await db.doc(delPath("o608a", "c1", uid)).get()).data();
      assert.equal(d.status, "active");
      assert.equal(d.holds, undefined);
    }
  });
});

test("TAS-608 shadow: an app reset adds the shadow hold only, the delegate is active", async () => {
  await withMode("shadow", async () => {
    await seedOrg("o608s", {"w1": {}});
    await billing().runStartBillingCycle(db, {orgId: "o608s", cycleId: "cy608s", actor: "sa"});
    assert.equal((await approveId("o608s", "w1")).delegateStatus, "active");
    const w = (await db.doc(delPath("o608s", "c1", "w1")).get()).data();
    assert.equal(w.status, "active");
    assert.equal(w.statusReason, undefined);
    assert.equal(w.holds.billing_cycle_reset.source, "idReviewRestore");
  });
});

test("TAS-608 shadow: a web reset marker suspends like the web button", async () => {
  await withMode("shadow", async () => {
    await seedOrg("o608w", {"w1": {}});
    await markers().billingCycleMarkerRef(db, "o608w", periodNow()).set({
      orgId: "o608w", periodCode: periodNow(), web: {at: new Date().toISOString(), by: "orgadmin"},
    });
    assert.equal((await approveId("o608w", "w1")).delegateStatus, "suspended");
    const w = (await db.doc(delPath("o608w", "c1", "w1")).get()).data();
    assert.equal(w.status, "suspended");
    assert.equal(w.statusReason, "billing_cycle_reset");
    assert.equal(w.isPrinted, false);
    assert.equal(w.holds, undefined, "no hold nobody would remove (Grok #756 point 2)");
  });
});

test("TAS-608 shadow: a past-period hold does not let the web-reset delegate through", async () => {
  await withMode("shadow", async () => {
    await seedOrg("o608p", {"w1": {holds: {billing_cycle_reset: {at: "x", source: "startBillingCycle", periodCode: "2020_H1"}}}});
    await markers().billingCycleMarkerRef(db, "o608p", periodNow()).set({
      orgId: "o608p", periodCode: periodNow(), web: {at: new Date().toISOString(), by: "orgadmin"},
    });
    assert.equal((await approveId("o608p", "w1")).delegateStatus, "suspended");
  });
});

test("TAS-608 authoritative: web and app reset, the hold keeps the app run's cycleId and prior", async () => {
  await withMode("authoritative", async () => {
    await seedOrg("o608b", {"w1": {}});
    await billing().runStartBillingCycle(db, {orgId: "o608b", cycleId: "cy608b", actor: "sa"});
    await markers().billingCycleMarkerRef(db, "o608b", periodNow()).set({web: {at: "x", by: "orgadmin"}}, {merge: true});
    assert.equal((await approveId("o608b", "w1")).delegateStatus, "suspended");
    const w = (await db.doc(delPath("o608b", "c1", "w1")).get()).data();
    assert.equal(w.holds.billing_cycle_reset.cycleId, "cy608b");
    const shards = await db.collection("billing_cycles/o608b_cy608b/prior_shards").get();
    assert.ok(shards.docs.some((x) => x.get("key") === delPath("o608b", "c1", "w1")));
  });
});

test("TAS-608 authoritative: a paid delegate with this period's reset hold comes back active (Grok 10:11)", async () => {
  await withMode("authoritative", async () => {
    const hold = {billing_cycle_reset: {at: "x", source: "startBillingCycle", periodCode: periodNow()}};
    await seedOrg("o608h", {"paid": {holds: hold}, "app": {holds: hold, source: "app"}});
    await db.doc(`subscription_coverage/${periodNow()}_paid`).set({requestId: "r1", uid: "paid", status: "paid"});
    await billing().runStartBillingCycle(db, {orgId: "o608h", cycleId: "cy608h", actor: "sa"});
    for (const uid of ["paid", "app"]) {
      assert.equal((await approveId("o608h", uid)).delegateStatus, "active", uid);
      const d = (await db.doc(delPath("o608h", "c1", uid)).get()).data();
      assert.equal(d.status, "active");
      assert.equal((d.holds || {}).billing_cycle_reset, undefined);
    }
  });
});

test("TAS-608: a run claimed before the marker existed (still running) is found by query", async () => {
  await withMode("authoritative", async () => {
    await seedOrg("o608l", {"w1": {}});
    await db.doc("billing_cycles/o608l_old").set({orgId: "o608l", cycleId: "old", periodCode: periodNow(), state: "running"});
    assert.equal((await approveId("o608l", "w1")).delegateStatus, "suspended");
    const w = (await db.doc(delPath("o608l", "c1", "w1")).get()).data();
    assert.equal(w.holds.billing_cycle_reset.cycleId, "old");
  });
});

test("TAS-608: no reset in the period, the approval restores active (authoritative)", async () => {
  await withMode("authoritative", async () => {
    await seedOrg("o608n", {"w1": {}});
    assert.equal((await approveId("o608n", "w1")).delegateStatus, "active");
    const w = (await db.doc(delPath("o608n", "c1", "w1")).get()).data();
    assert.equal(w.status, "active");
    assert.equal(w.statusVersion, 1);
  });
});

// TAS-902: every refusal keeps its Arabic sentence (old app builds show it)
// and adds details.reason, which the app maps to the person's language.
test.describe("TAS-902: refusals carry details.reason", () => {
  const base = {uid: "d1", organizationUID: "o1", companyUID: "c1", docType: "personalPhoto"};
  const run = (payload, uid = "tech") => code(fn.privilegedReuploadDelegateDocument.run(payload, ctx(uid)));
  const expectRefusal = (r, fnCode, message, reason) => {
    assert.equal(r.ok, false, `expected a refusal (${reason})`);
    assert.equal(r.code, fnCode, reason);
    assert.equal(r.reason, message, reason);
    assert.deepEqual(r.details, {reason}, reason);
  };

  test.before(async () => {
    await db.doc("users/ghost-sa").delete().catch(() => {});
    // The caller as a delegate of its own scope: decision.reason `self`.
    await db.doc(delPath("o1", "c1", "tech")).set({
      uid: "tech", status: "active", organizationUID: "o1", companyUID: "c1", documents: [],
    });
    await db.doc(delPath("o1", "c1", "d-off")).set({
      uid: "d-off", status: "disabled", organizationUID: "o1", companyUID: "c1", documents: [],
    });
    // Its own approved photo, so the already_approved row does not lean on
    // the earlier tests' state of d1.
    await db.doc(delPath("o1", "c1", "d-appr")).set({
      uid: "d-appr", status: "active", organizationUID: "o1", companyUID: "c1",
      documents: [{
        documentKey: "personalPhoto", documentStatus: "approved",
        documentURL: storageUrl("d-appr", "personalPhoto_0.jpg"), uploadedAt: "2026-01-01",
      }],
    });
    await db.doc(delPath("o1", "c1", "d-rev")).set({
      uid: "d-rev", status: "active", organizationUID: "o1", companyUID: "c1",
      documents: [{
        documentKey: "personalPhoto", documentStatus: "rejected",
        documentURL: storageUrl("d-rev", "personalPhoto_0.jpg"), uploadedAt: "2026-01-01",
      }],
    });
  });

  test("unauthenticated -> sign_in_required", async () => {
    const r = await code(fn.privilegedReuploadDelegateDocument.run(base, {auth: null, rawRequest: {headers: {}}}));
    expectRefusal(r, "unauthenticated", "يجب تسجيل الدخول أولاً.", "sign_in_required");
  });

  test("missing ids -> missing_fields", async () => {
    expectRefusal(await run({...base, uid: ""}), "invalid-argument", "بيانات الطلب غير مكتملة.", "missing_fields");
  });

  test("replace with no file -> missing_fields", async () => {
    expectRefusal(await run(base), "invalid-argument", "بيانات الطلب غير مكتملة.", "missing_fields");
  });

  test("unknown doc type -> unknown_doc_type", async () => {
    expectRefusal(await run({...base, docType: "passport", approve: true}),
      "invalid-argument", "نوع المستند غير مدعوم.", "unknown_doc_type");
  });

  test("caller with no users doc -> caller_not_found", async () => {
    expectRefusal(await run({...base, approve: true}, "ghost-sa"),
      "permission-denied", "تعذر التحقق من صلاحيات المستخدم.", "caller_not_found");
  });

  test("missing delegate -> delegate_not_found", async () => {
    expectRefusal(await run({...base, uid: "nobody", approve: true}),
      "not-found", "لم يتم العثور على المندوب.", "delegate_not_found");
  });

  test("supervisor caller -> caller_not_privileged_staff", async () => {
    expectRefusal(await run({...base, approve: true}, "sup"),
      "permission-denied", "ليس لديك صلاحية استبدال مستندات المناديب.", "caller_not_privileged_staff");
  });

  test("own delegate copy -> self", async () => {
    expectRefusal(await run({...base, uid: "tech", approve: true}),
      "permission-denied", "لا يمكن تعديل مستندات هذا المندوب.", "self");
  });

  test("other company in the payload -> out_of_scope", async () => {
    await db.doc(delPath("o1", "c1", "d-moved")).set({
      uid: "d-moved", status: "active", organizationUID: "o1", companyUID: "c2", documents: [],
    });
    expectRefusal(await run({...base, uid: "d-moved", approve: true}),
      "permission-denied", "المندوب خارج نطاق الشركة أو المؤسسة المحددة.", "out_of_scope");
  });

  test("disabled delegate -> delegate_not_editable", async () => {
    expectRefusal(await run({...base, uid: "d-off", approve: true}),
      "permission-denied", "لا يمكن تعديل مستندات هذا المندوب.", "delegate_not_editable");
  });

  test("reject with no reason -> rejection_reason_required", async () => {
    expectRefusal(await run({...base, approve: false}),
      "invalid-argument", "سبب الرفض مطلوب.", "rejection_reason_required");
  });

  test("review of a document the delegate does not have -> doc_not_found", async () => {
    expectRefusal(await run({...base, docType: "paymentReceipt", approve: true}),
      "not-found", "لم يتم العثور على المستند.", "doc_not_found");
  });

  test("review of an approved document -> already_approved", async () => {
    expectRefusal(await run({...base, uid: "d-appr", approve: true}),
      "failed-precondition", "هذا المستند معتمد مسبقاً.", "already_approved");
  });

  test("review of a rejected document -> not_pending", async () => {
    expectRefusal(await run({...base, uid: "d-rev", approve: true}),
      "failed-precondition", "لا يمكن مراجعة هذا المستند في حالته الحالية.", "not_pending");
  });

  test("file never uploaded -> object_not_found (not 'already reviewed')", async () => {
    expectRefusal(await run({...base, newPath: "delegate_documents/d1/missing_photo.jpg"}),
      "failed-precondition", "الملف غير موجود في التخزين. أعد الرفع ثم حاول مرة أخرى.", "object_not_found");
  });

  test("TAS-913: Storage fails both checks -> unavailable storage_check_failed", async () => {
    expectRefusal(await run({...base, newPath: "delegate_documents/d1/outage_photo.jpg"}),
      "unavailable", "تعذر التحقق من ملف المستند. حاول مرة أخرى.", "storage_check_failed");
  });

  const LINK = "رابط المستند غير صالح أو غير مسموح.";
  const FOLDER = "مسار الملف لا يخص هذا المندوب.";
  const storageRows = [
    ["invalid_image_url", {newUrl: "https://cdn.example/evil.jpg"}, LINK],
    ["invalid_storage_url", {newUrl: "gs://nobucketpath"}, LINK],
    ["wrong_bucket", {newUrl: "gs://other-bucket/delegate_documents/d1/a.jpg"},
      "رابط المستند من خارج تخزين التطبيق."],
    ["path_traversal", {newPath: "delegate_documents/d1/../d2/evil.jpg"}, FOLDER],
    ["wrong_delegate_folder", {newPath: "delegate_documents/d2/a.jpg"}, FOLDER],
    ["invalid_storage_path", {newPath: "gs://x/delegate_documents/d1/a.jpg"}, FOLDER],
    ["url_path_mismatch", {newPath: "delegate_documents/d1/a.jpg", newUrl: "__URL_B__"}, FOLDER],
  ];
  for (const [reason, extra, message] of storageRows) {
    test(`storage refusal -> ${reason}`, async () => {
      const payload = {...base, ...extra};
      if (payload.newUrl === "__URL_B__") payload.newUrl = storageUrl("d1", "b.jpg");
      expectRefusal(await run(payload), "invalid-argument", message, reason);
    });
  }
});
