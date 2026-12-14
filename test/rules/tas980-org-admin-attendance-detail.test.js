/**
 * TAS-980: «حضور المندوب» (HRDelegateAttendanceDetailScreen) for a chain
 * admin, whose companyUID is empty.
 *
 * The screen used to fall back to `companyId == the delegate's company`,
 * which the rules cannot prove for a chain admin (inCo needs the caller's own
 * company), so every delegate showed «no permission». It now takes the
 * filters from the viewer's scope (hrDetailAttendanceFilters): a chain admin
 * reads `delegateId|userId in [..]` with `organizationId == chain` and, for
 * older logs, `organizationUID == chain`. A session can be edited in its
 * chain (canUpdateAttendance -> staffTargetOk(org, co, true)). The URL route
 * reads users/{delegate}. Fake data only.
 *
 * npm run test:rules:tas980
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, getDoc, getDocs, updateDoc, collection, collectionGroup, query, where, limit, Timestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas980-org";
const OTHER_ORG = "seed-fake-tas980-org-other";
const CO = "seed-fake-tas980-co";
const DEL = "seed-fake-tas980-del";
const DEL_PHONE = "01500098001";
const OTHER_DEL = "seed-fake-tas980-del-other";

const staff = {
  "oa": {role: "organization-admin", companyUID: "", organizationUID: ORG},
  "co-admin": {role: "admin", companyUID: CO, organizationUID: ORG},
  "sa": {role: "super_admin", companyUID: "", organizationUID: ""},
};

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas980",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    }
    await setDoc(doc(db, `users/${DEL}`), {
      role: "delegate", companyUID: CO, organizationUID: ORG, phoneNumber: DEL_PHONE, fake: true,
    });
    await setDoc(doc(db, `users/${OTHER_DEL}`), {
      role: "delegate", companyUID: "seed-fake-tas980-co-other", organizationUID: OTHER_ORG, fake: true,
    });
    // TAS-991: a delegate whose main chain is OTHER_ORG, linked to ORG by
    // organizationUIDs, with a copy under ORG.
    await setDoc(doc(db, "users/seed-fake-tas991-del"), {
      role: "delegate", companyUID: "seed-fake-tas980-co-other", organizationUID: OTHER_ORG,
      organizationUIDs: [OTHER_ORG, ORG], fake: true,
    });
    await setDoc(doc(db, `organizations/${ORG}/companies/seed-fake-tas980-co-other/delegates/seed-fake-tas991-del`), {
      uid: "seed-fake-tas991-del", organizationUID: ORG, companyUID: "seed-fake-tas980-co-other", fake: true,
    });
    await setDoc(doc(db, `organizations/${OTHER_ORG}/companies/seed-fake-tas980-co-other/delegates/seed-fake-tas991-del`), {
      uid: "seed-fake-tas991-del", organizationUID: OTHER_ORG, companyUID: "seed-fake-tas980-co-other", fake: true,
    });
    const at = Timestamp.fromDate(new Date(2026, 11, 9, 10));
    await setDoc(doc(db, "attendance_logs/new"), {
      delegateId: DEL, userId: DEL, companyId: CO, organizationId: ORG,
      type: "check_in", timestamp: at, fake: true,
    });
    await setDoc(doc(db, "attendance_logs/legacy"), {
      userId: DEL_PHONE, companyUID: CO, organizationUID: ORG,
      type: "check_in", timestamp: at, fake: true,
    });
    await setDoc(doc(db, "attendance_logs/other"), {
      delegateId: OTHER_DEL, userId: OTHER_DEL, organizationId: OTHER_ORG,
      type: "check_in", timestamp: at, fake: true,
    });
  });
});
after(async () => env && env.cleanup());

// The real chain admin token has role claims but no companyId.
const asStaff = (uid) => env.authenticatedContext(uid, {
  role: staff[uid].role,
  ...(staff[uid].companyUID ? {companyId: staff[uid].companyUID} : {}),
  ...(staff[uid].organizationUID ? {orgId: staff[uid].organizationUID} : {}),
}).firestore();

const ids = [DEL, DEL_PHONE];
// Same shapes as fetchDelegateAttendanceDocs.
const detail = (db, field, value, key = "delegateId") => getDocs(query(
  collection(db, "attendance_logs"), where(field, "==", value), where(key, "in", ids)));

describe("TAS-980 chain admin (empty companyUID) on the delegate detail", () => {
  test("the old companyId == delegate company query is refused (the bug)", () =>
    assertFails(detail(asStaff("oa"), "companyId", CO)));

  test("delegateId in [..] + organizationId of its chain is allowed", async () => {
    const snap = await assertSucceeds(detail(asStaff("oa"), "organizationId", ORG));
    if (snap.size !== 1) throw new Error(`expected 1 log, got ${snap.size}`);
  });

  test("userId in [..] + organizationUID of its chain (older logs) is allowed", async () => {
    const snap = await assertSucceeds(detail(asStaff("oa"), "organizationUID", ORG, "userId"));
    if (snap.size !== 1) throw new Error(`expected 1 legacy log, got ${snap.size}`);
  });

  test("the same queries for another chain are refused", async () => {
    await assertFails(detail(asStaff("oa"), "organizationId", OTHER_ORG));
    await assertFails(detail(asStaff("oa"), "organizationUID", OTHER_ORG, "userId"));
  });

  test("editing a session of its chain is allowed, another chain's is not", async () => {
    await assertSucceeds(updateDoc(doc(asStaff("oa"), "attendance_logs/new"), {hrNote: "fake edit"}));
    await assertFails(updateDoc(doc(asStaff("oa"), "attendance_logs/other"), {hrNote: "fake edit"}));
  });

  test("the URL route reads its chain's delegate profile, not another chain's", async () => {
    await assertSucceeds(getDoc(doc(asStaff("oa"), `users/${DEL}`)));
    await assertFails(getDoc(doc(asStaff("oa"), `users/${OTHER_DEL}`)));
  });
});

describe("TAS-991 chain admin opens a delegate linked by organizationUIDs", () => {
  const copies = (db, org) => getDocs(query(collectionGroup(db, "delegates"),
    where("organizationUID", "==", org), where("uid", "==", "seed-fake-tas991-del"), limit(5)));

  test("users/{id} stays refused (rules unchanged)", () =>
    assertFails(getDoc(doc(asStaff("oa"), "users/seed-fake-tas991-del"))));

  test("the copy in its chain is readable by the collection-group query", async () => {
    const snap = await assertSucceeds(copies(asStaff("oa"), ORG));
    if (snap.size !== 1) throw new Error(`expected 1 copy, got ${snap.size}`);
  });

  test("the same query for another chain is refused", () =>
    assertFails(copies(asStaff("oa"), OTHER_ORG)));
});

describe("TAS-980 regression: company admin and super admin", () => {
  test("company admin keeps companyId of its company", async () => {
    await assertSucceeds(detail(asStaff("co-admin"), "companyId", CO));
    await assertSucceeds(detail(asStaff("co-admin"), "companyId", CO, "userId"));
  });

  test("super admin keeps the delegate company filter", () =>
    assertSucceeds(detail(asStaff("sa"), "companyId", CO)));
});
