/**
 * TAS-852: the HR attendance tab (HRAttendanceTab._loadDay) for a chain
 * admin, whose companyUID is empty.
 *
 * The tab used to send `companyId == ''` / `companyUID == ''`, which the rules
 * refuse (permission-denied). It now takes the filter from the viewer's scope
 * (lib/features/hr/data/hr_day_scope.dart): a chain admin reads
 * attendance_logs by organizationId, and security_audit_logs (+ timestamp
 * range) and approved leave_requests by organizationUID. Fake data only.
 *
 * npm run test:rules:tas852
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, getDocs, collection, query, where, Timestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas852-org";
const OTHER_ORG = "seed-fake-tas852-org-other";
const CO = "seed-fake-tas852-co";
const DEL = "seed-fake-tas852-del";

const staff = {
  "oa": {role: "organization-admin", companyUID: "", organizationUID: ORG},
  "co-admin": {role: "admin", companyUID: CO, organizationUID: ORG},
};

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas852",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    }
    const at = Timestamp.fromDate(new Date(2026, 11, 9, 10));
    await setDoc(doc(db, "attendance_logs/a1"), {
      delegateId: DEL, userId: DEL, companyId: CO, organizationId: ORG,
      type: "check_in", timestamp: at, fake: true,
    });
    await setDoc(doc(db, "security_audit_logs/s1"), {
      delegateUid: DEL, companyUID: CO, organizationUID: ORG,
      type: "fake_gps", status: "pending_review", timestamp: at, fake: true,
    });
    await setDoc(doc(db, "leave_requests/l1"), {
      delegateUid: DEL, companyUID: CO, organizationUID: ORG,
      status: "approved", startDate: at, endDate: at, fake: true,
    });
  });
});
after(async () => env && env.cleanup());

// The real chain admin token has role claims but no companyId.
const asStaff = (uid) => env.authenticatedContext(uid, {
  role: staff[uid].role,
  ...(staff[uid].companyUID ? {companyId: staff[uid].companyUID} : {}),
  orgId: staff[uid].organizationUID,
}).firestore();

const dayStart = Timestamp.fromDate(new Date(2026, 11, 9));
const dayNext = Timestamp.fromDate(new Date(2026, 11, 10));

// Same shapes as _loadDay and loadHrDayAuditLogs.
const attendance = (db, field, value) =>
  getDocs(query(collection(db, "attendance_logs"), where(field, "==", value)));
const auditDay = (db, field, value) => getDocs(query(
  collection(db, "security_audit_logs"),
  where(field, "==", value),
  where("timestamp", ">=", dayStart),
  where("timestamp", "<", dayNext),
));
const leaves = (db, field, value) => getDocs(query(
  collection(db, "leave_requests"),
  where(field, "==", value),
  where("status", "==", "approved"),
));

describe("TAS-852 chain admin (empty companyUID) on the HR attendance tab", () => {
  test("the old companyId == '' query is refused (the bug)", () =>
    assertFails(attendance(asStaff("oa"), "companyId", "")));

  test("attendance_logs by organizationId of its chain is allowed", async () => {
    const snap = await assertSucceeds(attendance(asStaff("oa"), "organizationId", ORG));
    if (snap.size !== 1) throw new Error(`expected 1 log, got ${snap.size}`);
  });

  test("attendance_logs by another chain is refused", () =>
    assertFails(attendance(asStaff("oa"), "organizationId", OTHER_ORG)));

  test("security_audit_logs by organizationUID + timestamp range is allowed", async () => {
    const snap = await assertSucceeds(auditDay(asStaff("oa"), "organizationUID", ORG));
    if (snap.size !== 1) throw new Error(`expected 1 audit log, got ${snap.size}`);
  });

  test("security_audit_logs of another chain is refused", () =>
    assertFails(auditDay(asStaff("oa"), "organizationUID", OTHER_ORG)));

  test("approved leave_requests by organizationUID is allowed", async () => {
    const snap = await assertSucceeds(leaves(asStaff("oa"), "organizationUID", ORG));
    if (snap.size !== 1) throw new Error(`expected 1 leave, got ${snap.size}`);
  });

  test("approved leave_requests of another chain is refused", () =>
    assertFails(leaves(asStaff("oa"), "organizationUID", OTHER_ORG)));
});

describe("TAS-852 regression: company admin keeps the company filters", () => {
  test("attendance, audit day and leaves by its company are allowed", async () => {
    const db = asStaff("co-admin");
    await assertSucceeds(attendance(db, "companyId", CO));
    await assertSucceeds(auditDay(db, "companyUID", CO));
    await assertSucceeds(leaves(db, "companyUID", CO));
  });
});
