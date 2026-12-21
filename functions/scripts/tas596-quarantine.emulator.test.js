/**
 * TAS-596 emulator test (Firestore + Storage, admin SDK, fake data only).
 *   npm run test:scripts:tas596   (repo root)
 * The age rule is checked with the scan clock: Storage sets `updated` itself.
 */
"use strict";
const test = require("node:test");
const assert = require("node:assert/strict");
const {initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const {getStorage} = require("firebase-admin/storage");
const s = require("./tas596-quarantine-orphan-permission-photos");

const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_STORAGE_EMULATOR_HOST;
const DAY = 24 * 3600 * 1000;

test("refs: paths, download URLs, gs://, bad values", () => {
  const p = "organizations/o1/companies/c1/permissions/p1/photo_1.jpg";
  const url = `https://firebasestorage.googleapis.com/v0/b/b.appspot.com/o/${encodeURIComponent(p)}?alt=media&token=t`;
  assert.equal(s.pathFromDownloadUrl(url), p);
  assert.deepEqual(s.normalizeRef(url), {kind: "url", path: p});
  assert.deepEqual(s.normalizeRef(` ${p} `), {kind: "path", path: p});
  assert.deepEqual(s.normalizeRef(`gs://b.appspot.com/${p}`), {kind: "path", path: p});
  assert.deepEqual(s.normalizeRef(""), {kind: "empty"});
  assert.deepEqual(s.normalizeRef(null), {kind: "empty"});
  for (const bad of ["https://example.com/x.jpg", "/data/user/0/x.jpg", "file:///x.jpg", "x.jpg", 5]) {
    assert.equal(s.normalizeRef(bad).kind, "bad", String(bad));
  }
  assert.deepEqual(s.parseInclude(undefined), ["a"]);
  assert.deepEqual(s.parseInclude("a,b"), ["a", "b"]);
  assert.throws(() => s.parseInclude("a,z"), /unknown/);
  assert.equal(s.bucketName("tashil-dev", []), "tashil-dev.firebasestorage.app");
  assert.throws(() => s.bucketName("practice-firebase-72df1", []), /--bucket/);
  // Metadata compare ignores key order (GCS may return keys sorted).
  const md = {contentType: "image/jpeg", metadata: {userId: "u", firebaseStorageDownloadTokens: "t"}};
  assert.equal(s.sameMetadata(md, {contentType: "image/jpeg", metadata: {firebaseStorageDownloadTokens: "t", userId: "u"}}), true);
  assert.equal(s.sameMetadata(md, {contentType: "image/jpeg", metadata: {userId: "u", firebaseStorageDownloadTokens: "x"}}), false);
  assert.equal(s.sameMetadata(md, {contentType: "image/jpeg", metadata: {userId: "u"}}), false);
  assert.equal(s.sameMetadata(md, {contentType: "image/png", metadata: md.metadata}), false);
  // "--purge <id>" (no "=") must not fall through to a move.
  assert.doesNotThrow(() => s.assertKnownFlags(["--purge=tas596-x", "--expect=2", "--quarantine-rules-live"]));
  assert.throws(() => s.assertKnownFlags(["--purge", "tas596-x"]), /unknown argument/);
  assert.throws(() => s.assertKnownFlags(["--rollbak=tas596-x"]), /unknown argument/);
  // --expect counts files, and production needs it.
  assert.throws(() => s.checkExpectObjects({apply: true, project: "practice-firebase-72df1", count: 3, what: "move"}), /--expect/);
  assert.throws(() => s.checkExpectObjects({apply: true, project: "tashil-dev", expect: "2", count: 3, what: "restore"}), /3 file\(s\) to restore/);
  assert.doesNotThrow(() => s.checkExpectObjects({apply: true, project: "tashil-dev", expect: "3", count: 3, what: "move"}));
  assert.doesNotThrow(() => s.checkExpectObjects({apply: false, project: "practice-firebase-72df1", count: 3, what: "move"}));
});

test("scan, move to quarantine, rollback, purge", {skip: !live}, async () => {
  const project = process.env.GCLOUD_PROJECT || "demo-tas596";
  initializeApp({projectId: project});
  const db = getFirestore();
  const bucket = getStorage().bucket(`${project}.appspot.com`);
  const O = "seed-fake-tas596-org"; const C = "seed-fake-tas596-co";
  const base = `organizations/${O}/companies/${C}`;
  const P = "seed-fake-tas596-perm"; const GONE = "seed-fake-tas596-perm-gone";
  const uuid = (n) => `00000000-0000-4000-8000-${String(n).padStart(12, "0")}`;
  const f = (perm, name) => `${base}/permissions/${perm}/${name}`;
  await db.doc(`organizations/${O}`).set({fake: true});
  await db.doc(`${base}`).set({fake: true});
  await db.doc(`${base}/photo_permissions/${P}`).set({fake: true});
  // Chain gone (c): files under a chain with no docs.
  const goneChain = `organizations/seed-fake-tas596-gone/companies/c/permissions/p/photo_x.jpg`;

  const tokens = {};
  const put = async (name, token) => {
    const md = {contentType: "image/jpeg", metadata: {companyUID: C}};
    if (token) md.metadata.firebaseStorageDownloadTokens = token;
    await bucket.file(name).save(Buffer.from(`tas596 ${name}\n`), {metadata: md, resumable: false});
    tokens[name] = token;
  };
  const files = {
    withPath: f(P, `photo_dlg_u1_${uuid(1)}.jpg`),
    withUrl: f(P, "photo_1700000000001.jpg"),
    withImageUrl: f(P, "photo_1700000000002.jpg"),
    orphanOld: f(P, "photo_1700000000003.jpg"),
    orphanNew: f(P, `photo_dlg_u1_${uuid(4)}.jpg`),
    reuploaded: f(P, `photo_dlg_u1_${uuid(5)}.jpg`),
    docAppears: f(P, `photo_dlg_u1_${uuid(6)}.jpg`),
    reoccupied: f(P, `photo_dlg_u1_${uuid(7)}.jpg`),
    permGone: f(GONE, "photo_1700000000008.jpg"),
    chainGone: goneChain,
    outside: `${base}/delegates/seed-fake-tas596-del/nid.jpg`,
    deeper: f(P, "nested/photo_9.jpg"),
  };
  let i = 0;
  for (const name of Object.values(files)) await put(name, `tok-tas596-${++i}`);
  const urlFor = (name) =>
    `https://firebasestorage.googleapis.com/v0/b/${bucket.name}/o/${encodeURIComponent(name)}?alt=media&token=${tokens[name]}`;
  const caps = `${base}/photo_permissions/${P}/captured_photos`;
  await db.doc(`${caps}/${uuid(1)}`).set({photoPath: files.withPath});
  await db.doc(`${caps}/legacy-url`).set({photoUrl: urlFor(files.withUrl)});
  await db.doc(`${caps}/legacy-image`).set({imageUrl: urlFor(files.withImageUrl)});

  // Too new: the scan clock is "now".
  const fresh = await s.scan(db, bucket, {minAgeDays: 7});
  assert.equal(fresh.report.docs.total, 3);
  assert.equal(fresh.report.docs.urlOnly, 2);
  assert.equal(fresh.report.docs.withPath, 1);
  assert.equal(fresh.report.permissionFiles, 10);
  assert.equal(fresh.report.referenced, 3);
  assert.deepEqual([fresh.report.a.orphans, fresh.report.b.orphans, fresh.report.c.orphans], [5, 1, 1]);
  assert.equal(fresh.report.a.tooNew, 5);
  assert.equal(fresh.candidates.length, 0);

  // Older than 7 days (clock moved on 8 days).
  const later = Date.now() + 8 * DAY;
  const dry = await s.scan(db, bucket, {minAgeDays: 7, now: later});
  const aOnly = dry.candidates.filter((c) => c.category === "a");
  assert.equal(aOnly.length, 5);
  assert.equal(dry.candidates.filter((c) => c.category === "b").length, 1);
  assert.equal(dry.candidates.filter((c) => c.category === "c").length, 1);

  // Apply (a only). Between the scan and the move: one file is uploaded
  // again (new generation), one gets its doc.
  const runId = "tas596-test-run1";
  const res = await s.applyMoves(db, bucket, aOnly, {
    runId,
    beforeMove: async (c) => {
      if (c.name === files.reuploaded) await put(files.reuploaded, "tok-tas596-reup");
      if (c.name === files.docAppears) await db.doc(`${caps}/${uuid(6)}`).set({photoPath: files.docAppears});
    },
  });
  assert.equal(res.moved, 3, JSON.stringify(res));
  assert.equal(res.movedBytes, ["orphanOld", "orphanNew", "reoccupied"]
    .reduce((n, k) => n + Buffer.byteLength(`tas596 ${files[k]}\n`), 0));
  assert.equal(res.skippedChanged, 1);
  assert.equal(res.skippedReferenced, 1);
  const exists = async (name) => (await bucket.file(name).exists())[0];
  const q = (name) => `${s.QUARANTINE}/${runId}/${name}`;
  for (const k of ["orphanOld", "orphanNew", "reoccupied"]) {
    assert.equal(await exists(files[k]), false, k);
    assert.equal(await exists(q(files[k])), true, k);
    const [md] = await bucket.file(q(files[k])).getMetadata();
    assert.equal(md.metadata.firebaseStorageDownloadTokens, tokens[files[k]], k);
    assert.equal(md.metadata.companyUID, C);
    assert.equal(md.contentType, "image/jpeg");
  }
  for (const k of ["withPath", "withUrl", "withImageUrl", "reuploaded", "docAppears", "permGone", "chainGone", "outside", "deeper"]) {
    assert.equal(await exists(files[k]), true, k);
  }

  // A new upload lands on a quarantined path before the rollback.
  await put(files.reoccupied, "tok-tas596-new");
  assert.equal((await s.listRollback(bucket, runId)).length, 3);
  const rb = await s.rollback(bucket, runId);
  assert.equal(rb.restored, 2, JSON.stringify(rb));
  assert.equal(rb.skippedExists, 1);
  assert.equal(await exists(q(files.reoccupied)), true);
  const [kept] = await bucket.file(files.reoccupied).getMetadata();
  assert.equal(kept.metadata.firebaseStorageDownloadTokens, "tok-tas596-new");
  for (const k of ["orphanOld", "orphanNew"]) {
    const [md] = await bucket.file(files[k]).getMetadata();
    assert.equal(md.metadata.firebaseStorageDownloadTokens, tokens[files[k]], k);
    assert.equal(md.contentType, "image/jpeg");
    // The old download URL (same token) still opens.
    const host = process.env.FIREBASE_STORAGE_EMULATOR_HOST;
    const r = await fetch(`http://${host}/v0/b/${bucket.name}/o/${encodeURIComponent(files[k])}?alt=media&token=${tokens[files[k]]}`);
    assert.equal(r.status, 200, k);
    assert.equal(await r.text(), `tas596 ${files[k]}\n`);
  }

  // Purge: nothing is 30 days old yet; with the clock 31 days on, the one
  // object left is deleted.
  const notYet = await s.listPurge(bucket, runId);
  assert.deepEqual([notYet.due.length, notYet.tooNew], [0, 1]);
  const due = await s.listPurge(bucket, runId, {now: Date.now() + 31 * DAY});
  assert.equal(due.due.length, 1);
  assert.deepEqual(await s.purge(bucket, due.due), {deleted: 1, skippedChanged: 0});
  assert.equal(await exists(q(files.reoccupied)), false);
  await assert.rejects(() => s.rollback(bucket, "../x"), /runId/);
});

test("a doc with a value that is neither a path nor a URL blocks its company", {skip: !live}, async () => {
  const db = getFirestore();
  const project = process.env.GCLOUD_PROJECT || "demo-tas596";
  const bucket = getStorage().bucket(`${project}.appspot.com`);
  const base = "organizations/seed-fake-tas596-org2/companies/seed-fake-tas596-co2";
  await db.doc("organizations/seed-fake-tas596-org2").set({fake: true});
  await db.doc(base).set({fake: true});
  await db.doc(`${base}/photo_permissions/p2`).set({fake: true});
  await db.doc(`${base}/photo_permissions/p2/captured_photos/x`).set({photoPath: "/data/user/0/local.jpg"});
  await bucket.file(`${base}/permissions/p2/photo_1.jpg`).save(Buffer.from("x"), {resumable: false});
  const r = await s.scan(db, bucket, {minAgeDays: 7, now: Date.now() + 8 * DAY});
  assert.equal(r.report.blockedCompanies, 1);
  assert.equal(r.report.docs.bad, 1);
  assert.equal(r.candidates.some((c) => c.name.startsWith(base)), false);
});

test("a bad doc outside a company blocks every company; a bad doc in the permission stops the move", {skip: !live}, async () => {
  const db = getFirestore();
  const project = process.env.GCLOUD_PROJECT || "demo-tas596";
  const bucket = getStorage().bucket(`${project}.appspot.com`);
  const base = "organizations/seed-fake-tas596-org3/companies/seed-fake-tas596-co3";
  const perm = `${base}/photo_permissions/p3`;
  await db.doc("organizations/seed-fake-tas596-org3").set({fake: true});
  await db.doc(base).set({fake: true});
  await db.doc(perm).set({fake: true});
  const file = `${base}/permissions/p3/photo_1700000000033.jpg`;
  await bucket.file(file).save(Buffer.from("x"), {resumable: false});
  assert.equal(await s.stillOrphan(db, file), true);

  await db.doc(`${perm}/captured_photos/bad`).set({photoUrl: "https://storage.googleapis.com/b/x.jpg"});
  assert.equal(await s.stillOrphan(db, file), false);
  await db.doc(`${perm}/captured_photos/bad`).delete();

  await db.doc("legacy_layout/seed-fake-tas596/captured_photos/x").set({photoUrl: "https://example.com/x.jpg"});
  const r = await s.scan(db, bucket, {minAgeDays: 7, now: Date.now() + 8 * DAY});
  assert.equal(r.report.blockedAll, true);
  assert.equal(r.candidates.length, 0);
  await db.doc("legacy_layout/seed-fake-tas596/captured_photos/x").delete();
});
