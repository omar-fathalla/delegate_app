/**
 * TAS-689: staff open a delegate's attendance (AttendanceScreen viewOnly).
 *
 * The rules only let company roles read their company's logs and chain roles
 * their chain's logs, so the history query must carry the filter the app
 * picks in resolveAttendanceViewerScope (lib/features/attendance/data/
 * attendance_viewer_scope.dart). Without it the whole query is refused, which
 * left the supervisor's screen on skeletons. Fake data only.
 *
 * npm run test:rules:tas689
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {
  doc, setDoc, getDocs, collection, query, where, orderBy, limit, Timestamp,
} = require("firebase/firestore");

const ORG = "seed-fake-tas689-org";
const ALPHA = "seed-fake-tas689-co-alpha";
const BETA = "seed-fake-tas689-co-beta";
const DEL = "seed-fake-tas689-del";

const staff = {
  "sup-alpha": {role: "supervisor", companyUID: ALPHA, organizationUID: ORG},
  "csup-alpha": {role: "company_supervisor", companyUID: ALPHA, organizationUID: ORG},
  "hr-alpha": {role: "hr", companyUID: ALPHA, organizationUID: ORG},
  "org-admin": {role: "organization-admin", organizationUID: ORG},
  "mkt-chain": {role: "marketing", organizationUID: ORG},
  "mkt-alpha": {role: "marketing", companyUID: ALPHA, organizationUID: ORG},
  "bm-alpha": {role: "branches_marketing", companyUID: ALPHA, organizationUID: ORG},
  "bm-chain": {role: "branches_marketing", organizationUID: ORG},
  "sa": {role: "super_admin"},
  "tech": {role: "technical_support"},
};

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas689",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    }
    const log = (id, companyId, day) => setDoc(doc(db, `attendance_logs/${id}`), {
      delegateId: DEL, userId: DEL, companyId, organizationId: ORG, type: "check_in",
      timestamp: Timestamp.fromDate(new Date(2026, 11, day, 9)), fake: true,
    });
    await log("alpha-1", ALPHA, 1);
    await log("alpha-2", ALPHA, 2);
    await log("beta-1", BETA, 3);
  });
});
after(async () => env && env.cleanup());

const asStaff = (uid) => env.authenticatedContext(uid).firestore();

// Same shape as getHistoryPaginated / getHistoryForMonth (TAS-689).
const history = (db, scope = []) => getDocs(query(
  collection(db, "attendance_logs"),
  ...scope,
  where("delegateId", "in", [DEL]),
  orderBy("timestamp", "desc"),
  limit(40),
));
const month = (db, scope = []) => getDocs(query(
  collection(db, "attendance_logs"),
  ...scope,
  where("delegateId", "in", [DEL]),
  where("timestamp", ">=", Timestamp.fromDate(new Date(2026, 11, 1))),
  where("timestamp", "<", Timestamp.fromDate(new Date(2027, 0, 2))),
  orderBy("timestamp", "desc"),
  limit(300),
));
const byCompany = (co) => [where("companyId", "==", co)];
const byOrg = (org) => [where("organizationId", "==", org)];

describe("TAS-689 staff viewing a delegate's attendance", () => {
  for (const uid of ["sup-alpha", "csup-alpha", "hr-alpha", "bm-alpha"]) {
    test(`${uid}: own company filter is allowed (history + month)`, async () => {
      await assertSucceeds(history(asStaff(uid), byCompany(ALPHA)));
      await assertSucceeds(month(asStaff(uid), byCompany(ALPHA)));
    });
    test(`${uid}: no filter is refused (the bug)`, () =>
      assertFails(history(asStaff(uid))));
    test(`${uid}: another company's filter is refused`, () =>
      assertFails(history(asStaff(uid), byCompany(BETA))));
  }

  for (const uid of ["org-admin", "mkt-chain", "mkt-alpha", "bm-chain"]) {
    test(`${uid}: chain filter is allowed (history + month)`, async () => {
      await assertSucceeds(history(asStaff(uid), byOrg(ORG)));
      await assertSucceeds(month(asStaff(uid), byOrg(ORG)));
    });
    test(`${uid}: another chain's filter is refused`, () =>
      assertFails(history(asStaff(uid), byOrg("seed-fake-tas689-other-org"))));
  }

  test("marketing bound to a company: a company filter is refused (role, not companyUID, picks the filter)", () =>
    assertFails(history(asStaff("mkt-alpha"), byCompany(ALPHA))));

  for (const uid of ["sa", "tech"]) {
    test(`${uid}: global staff read with no filter`, async () => {
      await assertSucceeds(history(asStaff(uid)));
      await assertSucceeds(month(asStaff(uid)));
    });
  }

  test("the delegate's own history (no scope filter) still works", async () => {
    const db = env.authenticatedContext(DEL, {
      role: "delegate", delegateId: DEL, orgId: ORG, companyId: ALPHA,
    }).firestore();
    await assertSucceeds(history(db));
    await assertSucceeds(month(db));
  });
});
