/**
 * TAS-784: the keeper moves a delegate_tracking doc left on the last shift
 * to the open one (same session fields as the offline check-in sync, with
 * or without the status). The delegate's write passes, and the company's
 * staff read the doc after it. Fake data only.
 *
 * npm run test:rules:tas784
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, getDoc, updateDoc, deleteField, serverTimestamp} = require("firebase/firestore");

const RULES = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
const ORG = "seed-fake-tas784-org";
const CO = "seed-fake-tas784-co";
const OLD_CO = "seed-fake-tas784-oldco";
const DEL = "seed-fake-tas784-del";
const DELEGATE = {
  role: "delegate", delegateId: DEL, delegateIds: [DEL], orgId: ORG, companyId: CO,
  firebase: {sign_in_provider: "custom"},
};
const STAFF = {
  hr: {role: "hr", organizationUID: ORG, companyUID: CO},
  cadmin: {role: "company-admin", organizationUID: ORG, companyUID: CO},
};
const PATH = `delegate_tracking/${DEL}`;
// The last shift, checked out, on another company (attendance_remote_data_source.dart _writeTrackingSession).
const LAST_SHIFT = {
  delegateId: DEL, delegateName: "fake", companyId: OLD_CO, companyUID: OLD_CO,
  organizationId: ORG, organizationUID: ORG, branchId: "b_old", branchName: "fake",
  branchLat: 30.5, branchLng: 31.5, geofenceRadius: 100, currentStatus: "checked_out",
  checkInTime: new Date("2026-12-08T07:00:00Z"), checkOutTime: new Date("2026-12-08T15:00:00Z"),
  isTrackingEnabled: true, isMockLocationDetected: true, lastUpdated: new Date("2026-12-08T15:00:00Z"),
};
const REPAIR = {
  delegateId: DEL, delegateName: "fake", delegatePhone: "", companyId: CO, companyUID: CO,
  organizationId: ORG, organizationUID: ORG, branchId: "b_new", branchName: "fake",
  branchLat: 30.0444, branchLng: 31.2357, geofenceRadius: 150,
  checkInTime: new Date("2026-12-09T07:00:00Z"), isOnline: true,
};

let env;
const fs = (uid) => uid === DEL ?
  env.authenticatedContext(DEL, DELEGATE).firestore() :
  env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}}).firestore();

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas784",
    firestore: {rules: RULES},
  });
});
after(async () => env && env.cleanup());

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(STAFF)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}/delegates/${DEL}`), {
      uid: DEL, organizationUID: ORG, companyUID: CO, status: "active", fullName: "fake",
    });
    await setDoc(doc(db, PATH), LAST_SHIFT);
  });
});

const repair = (extra) => updateDoc(doc(fs(DEL), PATH), {
  ...REPAIR, ...extra, lastUpdated: serverTimestamp(),
  checkOutTime: deleteField(), firstExitedAt: deleteField(),
});

describe("keeper repair of a doc on the last shift", () => {
  test("before the repair, the new company's staff cannot read the doc", async () => {
    await assertDeniedByRule(getDoc(doc(fs("hr"), PATH)));
  });

  test("repair with the check-in place (status + distance) is allowed, then HR and company admin read it", async () => {
    await assertSucceeds(repair({currentStatus: "inside", currentDistanceMeters: 12}));
    await assertSucceeds(getDoc(doc(fs("hr"), PATH)));
    await assertSucceeds(getDoc(doc(fs("cadmin"), PATH)));
  });

  test("repair without a place (no status) is allowed, then HR reads it", async () => {
    await assertSucceeds(repair({}));
    await assertSucceeds(getDoc(doc(fs("hr"), PATH)));
  });
});
