/**
 * Emulator test (TAS-372): signed branch QR + App Check mark in delegateCheckIn,
 * and branchAttendanceQr (print / regenerate) against a real Firestore.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas372 "node --test functions/test/attendance_qr.emulator.test.js"
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas372-org";
const CO = "seed-fake-tas372-co";

test("signed QR, regenerate makes the old print void, integrity marked", {skip: !live}, async () => {
  process.env.ATTENDANCE_QR_KEY = "emulator-only-key";
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas372"});
  const {delegateCheckIn, delegateCheckOut, branchAttendanceQr} = require("../lib/attendance_callables");
  const db = getFirestore();

  await db.doc(`organizations/${ORG}/branches/b1`)
    .set({branchName: "Fake Alpha", location: {latitude: 30.0444, longitude: 31.2357}, geofenceRadius: 100});
  await db.doc(`organizations/${ORG}/branches/b2`)
    .set({branchName: "Fake Beta", location: {latitude: 30.0444, longitude: 31.2357}, geofenceRadius: 100});
  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d372`).set({status: "active"});

  const orgAdmin = {auth: {uid: "a1", token: {role: "organization-admin", orgId: ORG}}};
  const hr = {auth: {uid: "h1", token: {role: "hr", orgId: ORG, companyId: CO}}};
  const dctx = (app) => ({auth: {uid: "d372", token: {role: "delegate", delegateId: "d372", orgId: ORG}}, app});
  const req = (id, extra = {}) => ({organizationId: ORG, companyId: CO, branchId: "b1", requestId: id,
    lat: 30.0449, lng: 31.2357, branchName: "Fake Alpha", ...extra});
  const errOf = async (p) => {
    try {
      await p;
    } catch (e) {
      return (e.details && e.details.reason) || e.code;
    }
    return "accepted";
  };
  const checkOut = (id) => delegateCheckOut.run({attendanceId: id, lat: 30.0449, lng: 31.2357}, dctx());

  // Only the chain admin / global staff print it.
  assert.equal(await errOf(branchAttendanceQr.run({branchId: "b1", organizationUID: ORG}, hr)),
    "permission-denied");
  // No signed QR yet: null, and a legacy QR is accepted and marked.
  assert.deepEqual(await branchAttendanceQr.run({branchId: "b1", organizationUID: ORG}, orgAdmin),
    {qr: null, qrVersion: 0});
  await delegateCheckIn.run(req("tas372-legacy", {qr: {legacy: true}}), dctx({appId: "x"}));
  let rec = (await db.doc("attendance_logs/tas372-legacy").get()).data();
  assert.equal(rec.qrCheck, "legacy");
  assert.equal(rec.deviceIntegrity, "verified");
  await checkOut("tas372-legacy");

  // First signed QR (v1): the old print stops working for this branch.
  const v1 = await branchAttendanceQr.run({branchId: "b1", organizationUID: ORG, regenerate: true}, orgAdmin);
  assert.equal(v1.qrVersion, 1);
  assert.equal(v1.qr.branch, "Fake Alpha");
  assert.equal(await errOf(delegateCheckIn.run(req("tas372-legacy2", {branchId: "b1", qr: {legacy: true}}),
    dctx())), "qr_old");

  // Signed v1 on b2 (wrong branch) is invalid; on b1 accepted, no App Check = missing.
  assert.equal(await errOf(delegateCheckIn.run(req("tas372-wrong", {branchId: "b2", branchName: "Fake Beta",
    qr: v1.qr}), dctx())), "qr_invalid");
  // b1 already visited today, so use b2 with its own QR.
  const b2 = await branchAttendanceQr.run({branchId: "b2", organizationUID: ORG, regenerate: true}, orgAdmin);
  await delegateCheckIn.run(req("tas372-signed", {branchId: "b2", branchName: "Fake Beta", qr: b2.qr}), dctx());
  rec = (await db.doc("attendance_logs/tas372-signed").get()).data();
  assert.equal(rec.qrCheck, "signed");
  assert.equal(rec.qrVersion, 1);
  assert.equal(rec.deviceIntegrity, "missing");
  await checkOut("tas372-signed");

  // Regenerate b2: v1 print refused as old; replayed App Check token marked.
  const b2v2 = await branchAttendanceQr.run({branchId: "b2", organizationUID: ORG, regenerate: true}, orgAdmin);
  assert.equal(b2v2.qrVersion, 2);
  assert.equal((await db.doc(`organizations/${ORG}/branches/b2`).get()).data().qrVersion, 2);
  assert.equal(await errOf(delegateCheckIn.run(req("tas372-old", {branchId: "b2", branchName: "Fake Beta",
    qr: b2.qr}), dctx())), "qr_old");
  // Reading without regenerate returns the same current QR.
  const again = await branchAttendanceQr.run({branchId: "b2", organizationUID: ORG}, orgAdmin);
  assert.deepEqual(again.qr, b2v2.qr);

  // TAS-422: offline with the QR printed just before a regenerate is kept
  // and marked signed_stale (not refused); the scan time is trusted.
  await db.doc(`organizations/${ORG}/branches/b3`)
    .set({branchName: "Fake Gamma", location: {latitude: 30.0444, longitude: 31.2357}, geofenceRadius: 100});
  const b3v1 = await branchAttendanceQr.run({branchId: "b3", organizationUID: ORG, regenerate: true}, orgAdmin);
  await new Promise((r) => setTimeout(r, 50));
  const scannedAt = Date.now();
  await new Promise((r) => setTimeout(r, 50));
  await branchAttendanceQr.run({branchId: "b3", organizationUID: ORG, regenerate: true}, orgAdmin);
  await delegateCheckIn.run(req("tas422-stale", {branchId: "b3", branchName: "Fake Gamma", qr: b3v1.qr,
    offline: true, capturedAtMs: scannedAt, timeTrusted: true}), dctx());
  rec = (await db.doc("attendance_logs/tas422-stale").get()).data();
  assert.equal(rec.qrCheck, "signed_stale");
  assert.equal(rec.qrVersion, 1);
  assert.equal(rec.offlineCheckIn, true);
});

// TAS-458: a check-in without a QR. The chain doc decides (same rule as the app).
test("no QR: refused in a QR chain online, marked offline, marked on a location chain", {skip: !live},
  async () => {
    process.env.ATTENDANCE_QR_KEY = "emulator-only-key";
    if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas372"});
    const {delegateCheckIn, delegateCheckOut, branchAttendanceQr} = require("../lib/attendance_callables");
    const db = getFirestore();
    const QR_ORG = "seed-fake-tas458-qr-org";
    const LOC_ORG = "seed-fake-tas458-loc-org";
    const at = {location: {latitude: 30.0444, longitude: 31.2357}, geofenceRadius: 100};

    await db.doc(`organizations/${QR_ORG}`).set({name: "Fake QR chain", attendanceMode: "qr"});
    await db.doc(`organizations/${LOC_ORG}`).set({name: "Fake location chain"});
    for (const b of ["q1", "q2"]) await db.doc(`organizations/${QR_ORG}/branches/${b}`).set({branchName: b, ...at});
    await db.doc(`organizations/${LOC_ORG}/branches/l1`).set({branchName: "l1", ...at});
    await db.doc(`organizations/${QR_ORG}/companies/${CO}/delegates/d458`).set({status: "active"});
    await db.doc(`organizations/${LOC_ORG}/companies/${CO}/delegates/d458`).set({status: "active"});

    const orgAdmin = (org) => ({auth: {uid: "a458", token: {role: "organization-admin", orgId: org}}});
    const dctx = {auth: {uid: "d458", token: {role: "delegate", delegateId: "d458", orgIds: [QR_ORG, LOC_ORG]}}};
    const req = (org, branchId, id, extra = {}) => ({organizationId: org, companyId: CO, branchId, requestId: id,
      lat: 30.0449, lng: 31.2357, branchName: branchId, ...extra});
    const errOf = async (p) => {
      try {
        await p;
      } catch (e) {
        return (e.details && e.details.reason) || e.code;
      }
      return "accepted";
    };
    const checkOut = (id) => delegateCheckOut.run({attendanceId: id, lat: 30.0449, lng: 31.2357}, dctx);

    // QR chain, online, no QR: refused with the Arabic message, nothing written.
    let caught = null;
    try {
      await delegateCheckIn.run(req(QR_ORG, "q1", "tas458-missing"), dctx);
    } catch (e) {
      caught = e;
    }
    assert.ok(caught);
    assert.equal(caught.details.reason, "qr_missing");
    assert.match(caught.details.message, /بالـ QR/);
    assert.equal((await db.doc("attendance_logs/tas458-missing").get()).exists, false);

    // Same, with a signed QR: accepted as before.
    const q1 = await branchAttendanceQr.run({branchId: "q1", organizationUID: QR_ORG, regenerate: true},
      orgAdmin(QR_ORG));
    await delegateCheckIn.run(req(QR_ORG, "q1", "tas458-signed", {qr: q1.qr}), dctx);
    assert.equal((await db.doc("attendance_logs/tas458-signed").get()).data().qrCheck, "signed");
    await checkOut("tas458-signed");

    // QR chain, offline, no QR: never refused, own mark for HR.
    const now = Date.now();
    await delegateCheckIn.run(req(QR_ORG, "q2", "tas458-offline", {offline: true, timeTrusted: true,
      capturedAtMs: now - 60 * 1000, syncedAtMs: now - 60 * 60 * 1000}), dctx);
    let rec = (await db.doc("attendance_logs/tas458-offline").get()).data();
    assert.equal(rec.qrCheck, "none_offline_qr_mode");
    assert.equal(rec.offlineCheckIn, true);
    await checkOut("tas458-offline");

    // Location chain, branch with a signed QR, no QR: accepted and marked.
    await branchAttendanceQr.run({branchId: "l1", organizationUID: LOC_ORG, regenerate: true}, orgAdmin(LOC_ORG));
    assert.equal(await errOf(delegateCheckIn.run(req(LOC_ORG, "l1", "tas458-loc"), dctx)), "accepted");
    rec = (await db.doc("attendance_logs/tas458-loc").get()).data();
    assert.equal(rec.qrCheck, "none_on_qr_branch");
    assert.equal(rec.qrVersion, undefined);
    await checkOut("tas458-loc");

    // Name fallback (no attendanceMode): the app reads its own chain's name
    // from the delegate doc. Chain doc «فتح الله» but the delegate's name
    // empty: the app is in location mode, so no refusal.
    const NAME_ORG = "seed-fake-tas458-name-org";
    await db.doc(`organizations/${NAME_ORG}`).set({name: "Fake فتح الله"});
    for (const b of ["n1", "n2"]) {
      await db.doc(`organizations/${NAME_ORG}/branches/${b}`).set({branchName: b, ...at});
    }
    await db.doc(`organizations/${NAME_ORG}/companies/${CO}/delegates/d458n`)
      .set({status: "active", organizationName: ""});
    const nctx = {auth: {uid: "d458n", token: {role: "delegate", delegateId: "d458n", orgId: NAME_ORG}}};
    await branchAttendanceQr.run({branchId: "n1", organizationUID: NAME_ORG, regenerate: true}, orgAdmin(NAME_ORG));
    assert.equal(await errOf(delegateCheckIn.run(req(NAME_ORG, "n1", "tas458-name-empty"), nctx)), "accepted");
    assert.equal((await db.doc("attendance_logs/tas458-name-empty").get()).data().qrCheck, "none_on_qr_branch");
    await delegateCheckOut.run({attendanceId: "tas458-name-empty", lat: 30.0449, lng: 31.2357}, nctx);
    // Both names say فتح الله: the app is surely in QR mode, so refused.
    await db.doc(`organizations/${NAME_ORG}/companies/${CO}/delegates/d458n`)
      .set({status: "active", organizationName: "فتح الله"});
    assert.equal(await errOf(delegateCheckIn.run(req(NAME_ORG, "n2", "tas458-name-both"), nctx)), "qr_missing");
    assert.equal((await db.doc("attendance_logs/tas458-name-both").get()).exists, false);
  });
