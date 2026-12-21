/**
 * Emulator test (TAS-1066): a delegate's geofence alert gets the server's
 * title / body on the doc, whatever the phone sent. Fake ids only.
 *
 *   npm run test:e2e:tas1066-alert-text
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG = "seed-fake-tas1066-org";
const CO = "seed-fake-tas1066-co";

test("forged geofence alert text is replaced on the doc", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1066"});
  const {serverGeofenceText} = require("../lib/delegate_alert_text");
  const {GEOFENCE_TITLES} = require("../lib/delegate_alert_text_logic");
  const db = getFirestore();

  await db.doc(`organizations/${ORG}/companies/${CO}/delegates/d1`).set({fullName: "مندوب وهمي ١"});

  const forged = {
    title: "🚨 تحذير أمني: موقع وهمي",
    body: "تم رصد برنامج تزييف موقع",
    type: "geofence_breach",
    delegateUid: `supervisor_${CO}`,
    createdBy: "d1",
    companyUID: CO, companyId: CO, organizationUID: ORG, organizationId: ORG,
    targetDelegateName: "🚨 تحذير أمني",
    branchName: "فرع وهمي",
    breachDistanceMeters: 25,
  };
  const ref = await db.collection("notifications").add(forged);
  const text = await serverGeofenceText(db, ref, forged);
  const saved = (await ref.get()).data();
  assert.equal(saved.title, GEOFENCE_TITLES.geofence_breach);
  assert.equal(saved.title, text.title);
  assert.equal(saved.body, text.body);
  assert.equal(saved.body, "المندوب مندوب وهمي ١ خرج عن نطاق فرع (فرع وهمي) بـ 25 متر ومستمر خارج النطاق بعد فترة السماح.");
  assert.equal(saved.textSource, "server");
  assert.equal(saved.type, "geofence_breach");
  assert.equal(saved.createdBy, "d1");

  // No membership doc: the client name is cleaned, never shown raw.
  const other = {...forged, createdBy: "d-missing", type: "geofence_return"};
  const ref2 = await db.collection("notifications").add(other);
  await serverGeofenceText(db, ref2, other);
  const saved2 = (await ref2.get()).data();
  assert.equal(saved2.title, GEOFENCE_TITLES.geofence_return);
  assert.equal(saved2.body, "عاد المندوب تحذير أمني إلى داخل نطاق فرع (فرع وهمي).");
  assert.ok(!saved2.body.includes("🚨"));

  // A deleted doc does not throw: the push still gets the server words.
  const ref3 = db.collection("notifications").doc("tas1066-gone");
  const t3 = await serverGeofenceText(db, ref3, forged);
  assert.equal(t3.title, GEOFENCE_TITLES.geofence_breach);
});
