/**
 * Emulator test (TAS-504): updateOwnStaffContact counts phone attempts per
 * staff member (5 per hour) so phone_taken is not an unmetered oracle. The
 * email path does not count, and the limit has its own key: it never locks
 * createStaffUser / resendStaffSetupLink for the same uid.
 *
 *   npm run test:rules:tas504-staff-contact-rate
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_AUTH_EMULATOR_HOST;

test("updateOwnStaffContact: 5 phone attempts per hour, email free, own rate key", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas504"});
  const {updateOwnStaffContact} = require("../lib/staff_contact");
  const {STAFF_RATE_COLLECTION} = require("../lib/staff_rate");
  const db = getFirestore();

  const uid = "seed-fake-tas504-staff";
  await getAuth().createUser({uid, email: "staff504@tashil-dev.test"}).catch(() => {});
  await db.doc(`users/${uid}`).set({role: "company-admin", phoneNumber: "01500000504"});
  // Someone else's number, so every phone attempt is phone_taken.
  await db.doc("users/seed-fake-tas504-other").set({role: "hr", phoneNumber: "01500000505"});
  const ctx = {auth: {uid, token: {role: "company-admin", firebase: {sign_in_provider: "password"}}}};
  const phone = () => updateOwnStaffContact.run({field: "phone", value: "01500000505"}, ctx);
  const email = () => updateOwnStaffContact.run({field: "email"}, ctx);

  // The email path reads Auth and does not count.
  for (let i = 0; i < 7; i++) await email();
  assert.equal((await db.doc(`${STAFF_RATE_COLLECTION}/contact_${uid}`).get()).exists, false);

  for (let i = 0; i < 5; i++) await assert.rejects(phone(), /This number belongs to another account/);
  await assert.rejects(phone(), (e) => e.code === "resource-exhausted" && e.details?.reason === "rate_limited");
  assert.equal((await db.doc(`${STAFF_RATE_COLLECTION}/contact_${uid}`).get()).get("count"), 5);

  // createStaffUser / resendStaffSetupLink use the bare uid: untouched.
  assert.equal((await db.doc(`${STAFF_RATE_COLLECTION}/${uid}`).get()).exists, false);

  // Delegates and non-staff are refused before the limit.
  const dlgCtx = {auth: {uid: "seed-fake-tas504-dlg", token: {role: "delegate"}}};
  await assert.rejects(updateOwnStaffContact.run({field: "phone", value: "01500000506"}, dlgCtx), /Delegates cannot use this/);
  assert.equal((await db.doc(`${STAFF_RATE_COLLECTION}/contact_seed-fake-tas504-dlg`).get()).exists, false);
});
