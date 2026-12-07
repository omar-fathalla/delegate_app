/**
 * TAS-732 (user decision 2026-12-07): an organization (chain) admin pauses
 * and resumes live tracking (isTrackingEnabled + who / when, server time)
 * on delegates of its organization, single and bulk, and logs the toggle
 * in security_audit_logs scoped to its organization. Company staff log
 * theirs scoped to their company. Fake data only.
 *
 * npm run test:rules:tas732
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, addDoc, collection, writeBatch, serverTimestamp, Timestamp} = require("firebase/firestore");

const ORG_A = "seed-fake-tas732-org-a";
const ORG_B = "seed-fake-tas732-org-b";
const CO_A1 = "seed-fake-tas732-co-a1";
const CO_A2 = "seed-fake-tas732-co-a2";
const CO_B1 = "seed-fake-tas732-co-b1";

const staff = {
  "orgadmin-a": {role: "organization-admin", organizationUID: ORG_A},
  "mkt-a": {role: "marketing", organizationUID: ORG_A},
  "hr-a1": {role: "hr", organizationUID: ORG_A, companyUID: CO_A1},
  "cadmin-a1": {role: "company-admin", organizationUID: ORG_A, companyUID: CO_A1},
};

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas732",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    }
    for (const [org, co] of [[ORG_A, CO_A1], [ORG_A, CO_A2], [ORG_B, CO_B1]]) {
      await setDoc(doc(db, `delegate_tracking/del-${co}`), {
        companyUID: co, organizationUID: org, delegateUid: `del-${co}`,
        currentStatus: "inside", isOnline: false, isMockLocationDetected: true,
        lastUpdated: Timestamp.fromDate(new Date("2026-12-07T08:00:00Z")), fake: true,
      });
    }
  });
});

after(async () => env && env.cleanup());

const fs = (uid) => env.authenticatedContext(uid).firestore();
// Same payload as DelegateTrackingService.toggleTracking (merge set).
const payload = (uid, enabled, extra = {}) => ({
  isTrackingEnabled: enabled, trackingUpdatedBy: uid,
  trackingUpdatedByName: "fake", trackingUpdatedAt: serverTimestamp(), ...extra,
});
const toggle = (uid, co, enabled, extra) =>
  setDoc(doc(fs(uid), `delegate_tracking/del-${co}`), payload(uid, enabled, extra), {merge: true});

describe("organization (chain) admin: tracking switch", () => {
  test("pauses and resumes a delegate in any company of its organization", async () => {
    await assertSucceeds(toggle("orgadmin-a", CO_A1, false));
    await assertSucceeds(toggle("orgadmin-a", CO_A2, false));
    await assertSucceeds(toggle("orgadmin-a", CO_A1, true));
  });

  test("bulk toggle in one batch", async () => {
    const db = fs("orgadmin-a");
    const b = writeBatch(db);
    for (const co of [CO_A1, CO_A2]) {
      b.set(doc(db, `delegate_tracking/del-${co}`), payload("orgadmin-a", true), {merge: true});
    }
    await assertSucceeds(b.commit());
  });

  test("a bulk batch with a delegate of another organization fails whole", async () => {
    const db = fs("orgadmin-a");
    const b = writeBatch(db);
    for (const co of [CO_A1, CO_B1]) {
      b.set(doc(db, `delegate_tracking/del-${co}`), payload("orgadmin-a", false), {merge: true});
    }
    await assertFails(b.commit());
  });

  test("cannot toggle a delegate of another organization", async () => {
    await assertFails(toggle("orgadmin-a", CO_B1, false));
  });

  test("cannot touch anything else with the switch", async () => {
    await assertFails(toggle("orgadmin-a", CO_A1, false, {isMockLocationDetected: false}));
    await assertFails(toggle("orgadmin-a", CO_A1, false, {currentStatus: "outside"}));
    await assertFails(toggle("orgadmin-a", CO_A1, false, {lastUpdated: serverTimestamp()}));
  });

  test("who and when must be itself and the server's", async () => {
    await assertFails(toggle("orgadmin-a", CO_A1, false, {trackingUpdatedBy: "hr-a1"}));
    await assertFails(toggle("orgadmin-a", CO_A1, false, {
      trackingUpdatedAt: Timestamp.fromDate(new Date("2030-01-01T00:00:00Z")),
    }));
    await assertFails(toggle("orgadmin-a", CO_A1, "no"));
  });

  test("cannot create a tracking doc", async () => {
    await assertFails(toggle("orgadmin-a", "seed-fake-tas732-none", true));
  });

  test("org-level marketing gets no switch", async () => {
    await assertFails(toggle("mkt-a", CO_A1, false));
  });
});

describe("company staff keep their company (existing rule)", () => {
  for (const uid of ["hr-a1", "cadmin-a1"]) {
    test(`${uid} toggles its company only`, async () => {
      await assertSucceeds(toggle(uid, CO_A1, false));
      await assertFails(toggle(uid, CO_A2, false));
    });
  }
});

const audit = (uid, scope) => addDoc(collection(fs(uid), "security_audit_logs"), {
  action: "disable_delegate_tracking", type: "geofence_tracking_toggle",
  delegateId: `del-${CO_A1}`, supervisorId: uid, supervisorName: "fake",
  enabled: false, timestamp: serverTimestamp(), ...scope,
});

describe("security_audit_logs for the toggle", () => {
  test("organization admin logs in its organization only", async () => {
    await assertSucceeds(audit("orgadmin-a", {organizationUID: ORG_A}));
    await assertFails(audit("orgadmin-a", {organizationUID: ORG_B}));
    await assertFails(audit("orgadmin-a", {}));
  });

  test("HR and company admin log with their company", async () => {
    for (const uid of ["hr-a1", "cadmin-a1"]) {
      await assertSucceeds(audit(uid, {companyUID: CO_A1, organizationUID: ORG_A}));
      await assertFails(audit(uid, {companyUID: CO_A2, organizationUID: ORG_A}));
    }
  });

  // Grok review: the organization admin branch writes only its own toggle
  // entries, never a company-scoped or delegate-owned log HR would read.
  test("organization admin cannot write another kind of audit entry", async () => {
    await assertSucceeds(audit("orgadmin-a", {organizationUID: ORG_A, type: "geofence_tracking_bulk_toggle"}));
    await assertFails(audit("orgadmin-a", {organizationUID: ORG_A, type: "fake_gps_detected"}));
    await assertFails(audit("orgadmin-a", {organizationUID: ORG_A, type: null}));
  });

  test("organization admin cannot add a company or delegate key", async () => {
    await assertFails(audit("orgadmin-a", {organizationUID: ORG_A, companyUID: CO_A1}));
    await assertFails(audit("orgadmin-a", {organizationUID: ORG_A, companyUID: CO_B1}));
    await assertFails(audit("orgadmin-a", {organizationUID: ORG_A, companyId: CO_A1}));
    await assertFails(audit("orgadmin-a", {organizationUID: ORG_A, delegateUid: `del-${CO_A1}`}));
  });

  test("organization admin logs only as itself", async () => {
    await assertFails(audit("orgadmin-a", {organizationUID: ORG_A, supervisorId: "hr-a1"}));
  });

  test("org-level marketing cannot log", async () => {
    await assertFails(audit("mkt-a", {organizationUID: ORG_A}));
  });
});
