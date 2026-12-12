/**
 * TAS-570: the branches screen of a company-bound branches-marketing (or
 * marketing) account. A favorite branch holds delegates of several companies,
 * so the old branch query (organizationId + branch filter + today) is refused
 * as a whole for an account whose rules scope is its company
 * (staffAttendanceTenantOk). The app now asks for its company's day
 * (organizationId + companyId + today, ordered by timestamp, the
 * (organizationId, companyId, timestamp) index) and matches the favorites
 * in the app. Chain accounts keep the branch query. Fake data only.
 *
 * npm run test:rules:tas570
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {
  doc, setDoc, getDocs, collection, query, where, orderBy, limit, or, and, Timestamp,
} = require("firebase/firestore");

const ORG = "seed-fake-tas570-org";
const ALPHA = "seed-fake-tas570-co-alpha";
const BETA = "seed-fake-tas570-co-beta";
const BRANCH = "Fake Branch Alpha";
const BRANCH_ID = "seed-fake-tas570-br-alpha";

const staff = {
  "bm-alpha": {role: "branches_marketing", companyUID: ALPHA, organizationUID: ORG},
  "bmm-alpha": {role: "branches_marketing_manager", companyUID: ALPHA, organizationUID: ORG},
  "mkt-alpha": {role: "marketing", companyUID: ALPHA, organizationUID: ORG},
  "bm-chain": {role: "branches_marketing", organizationUID: ORG},
  "sa": {role: "super_admin", companyUID: ALPHA},
};

const day = new Date(2026, 11, 10);
const start = Timestamp.fromDate(day);
const end = Timestamp.fromDate(new Date(2026, 11, 11));

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas570",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    }
    const log = (id, companyId) => setDoc(doc(db, `attendance_logs/${id}`), {
      delegateId: `seed-fake-tas570-del-${id}`, companyId, organizationId: ORG,
      branchName: BRANCH, branchId: BRANCH_ID, type: "check_in",
      timestamp: Timestamp.fromDate(new Date(2026, 11, 10, 9)), fake: true,
    });
    await log("alpha-1", ALPHA);
    await log("beta-1", BETA); // another company's delegate in the same branch
  });
});
after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();

// New shape (MarketingRemoteDataSourceImpl._companyDayAttendance).
const companyDay = (db, co) => getDocs(query(
  collection(db, "attendance_logs"),
  where("organizationId", "==", ORG),
  where("companyId", "==", co),
  where("timestamp", ">=", start),
  where("timestamp", "<", end),
  orderBy("timestamp"),
  limit(2000),
));
// Listener shape (watchTodayAttendanceChanges with a company scope).
const companyDayListen = (db, co) => getDocs(query(
  collection(db, "attendance_logs"),
  where("organizationId", "==", ORG),
  where("companyId", "==", co),
  where("timestamp", ">=", start),
  where("timestamp", "<", end),
  limit(2000),
));
// Old shape (branch chunk), still used without a company scope.
const branchChunk = (db) => getDocs(query(
  collection(db, "attendance_logs"),
  and(
    where("organizationId", "==", ORG),
    or(where("branchId", "in", [BRANCH_ID]), where("branchName", "in", [BRANCH])),
    where("timestamp", ">=", start),
    where("timestamp", "<", end),
  ),
  limit(2000),
));
// check_out fallback (org + type + delegateId in + today, no companyId).
// Skipped with a company scope since review note 1; sent only on the chain path.
const checkoutFallback = (db) => getDocs(query(
  collection(db, "attendance_logs"),
  where("organizationId", "==", ORG),
  where("type", "==", "check_out"),
  where("delegateId", "in", ["seed-fake-tas570-del-alpha-1"]),
  where("timestamp", ">=", start),
  where("timestamp", "<", end),
  limit(2000),
));

describe("TAS-570 company-bound branches screen", () => {
  for (const uid of ["bm-alpha", "bmm-alpha", "mkt-alpha"]) {
    test(`${uid}: own company's day is allowed (get + listener shape)`, async () => {
      const snap = await assertSucceeds(companyDay(as(uid), ALPHA));
      assertOnly(snap, ["alpha-1"]);
      await assertSucceeds(companyDayListen(as(uid), ALPHA));
    });
  }

  for (const uid of ["bm-alpha", "bmm-alpha"]) {
    test(`${uid}: the branch query without a company filter is refused (the bug)`, () =>
      assertFails(branchChunk(as(uid))));
    test(`${uid}: another company's day is refused`, () =>
      assertFails(companyDay(as(uid), BETA)));
    test(`${uid}: the check_out fallback query is refused (why it is skipped)`, () =>
      assertFails(checkoutFallback(as(uid))));
  }

  test("bm-chain (no company): the check_out fallback still works", () =>
    assertSucceeds(checkoutFallback(as("bm-chain"))));

  test("bm-chain (no company): the branch query of the whole chain still works", async () => {
    const snap = await assertSucceeds(branchChunk(as("bm-chain")));
    assertOnly(snap, ["alpha-1", "beta-1"]);
  });

  test("super admin with a companyUID keeps the chain branch query", () =>
    assertSucceeds(branchChunk(as("sa"))));
});

function assertOnly(snap, ids) {
  const got = snap.docs.map((d) => d.id).sort();
  if (JSON.stringify(got) !== JSON.stringify([...ids].sort())) {
    throw new Error(`expected ${ids}, got ${got}`);
  }
}
