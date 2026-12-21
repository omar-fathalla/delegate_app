/**
 * Emulator test (TAS-471): createStaffUser adds one to the admins counter of
 * the organization / company it creates an admin for, and nothing for other
 * staff roles.
 *
 *   npm run test:e2e:tas471-staff-admin-count
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getAuth} = require("firebase-admin/auth");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST && !!process.env.FIREBASE_AUTH_EMULATOR_HOST;

const ORG = "seed-fake-tas471-org";
const CO = "seed-fake-tas471-co";

test("createStaffUser: org / company admins add one to their scope's admins, other roles do not", {skip: !live}, async () => {
  process.env.STAFF_CREATE_ENABLED = "true";
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas471"});
  const {createStaffUser} = require("../lib/staff_accounts");
  const db = getFirestore();

  await db.doc(`organizations/${ORG}`).set({name: "tas471", admins: 1});
  await db.doc(`organizations/${ORG}/companies/${CO}`).set({name: "tas471 co", admins: 0});
  await db.doc("users/sa471").set({role: "super-admin"});
  const ctx = {auth: {uid: "sa471", token: {role: "super-admin", firebase: {sign_in_provider: "password"}}}};
  let n = 0;
  const create = (role, extra = {}) => createStaffUser.run({
    email: `staff471-${++n}@tashil-dev.test`, phoneNumber: `0150000471${n}`, displayName: `Staff ${n}`,
    role, organizationUID: ORG, ...extra,
  }, ctx);
  const admins = async (p) => (await db.doc(p).get()).get("admins");

  await create("organization-admin");
  assert.equal(await admins(`organizations/${ORG}`), 2);

  await create("company-admin", {companyUID: CO});
  assert.equal(await admins(`organizations/${ORG}/companies/${CO}`), 1);

  await create("hr", {companyUID: CO});
  assert.equal(await admins(`organizations/${ORG}/companies/${CO}`), 1);
  assert.equal(await admins(`organizations/${ORG}`), 2);

  // An organization being deleted gets no new account, and no Auth account is left behind.
  await db.doc(`organizations/${ORG}`).update({status: "deleting"});
  await assert.rejects(create("company-admin", {companyUID: CO}), /scope_deleting/);
  assert.equal(await admins(`organizations/${ORG}/companies/${CO}`), 1);
  await assert.rejects(getAuth().getUserByEmail(`staff471-${n}@tashil-dev.test`));
  await db.doc(`organizations/${ORG}`).update({status: FieldValue.delete()});

  // A missing company is refused before any write (company_not_found).
  await assert.rejects(create("company-admin", {companyUID: "seed-fake-tas471-gone"}), /company_not_found/);
  assert.equal((await db.doc(`organizations/${ORG}/companies/seed-fake-tas471-gone`).get()).exists, false);
});
