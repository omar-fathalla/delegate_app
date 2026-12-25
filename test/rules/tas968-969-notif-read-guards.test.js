/**
 * TAS-968: an empty ('') or null phoneNumber / email on the caller's users
 * doc matched every notification / users doc with the same '' or null, in
 * any company (canReadNotificationGeneral phone branch, and the users list
 * rule for non-staff tokens). Only a real value matches now.
 *
 * TAS-969 (decision "no", recommended by the review): an org admin or
 * marketing staff token does not read a notification of its own chain that
 * is not its own (another admin's, a delegate's). It was refused by the
 * 1000-expression budget, not by a rule; now canReadNotificationOrgStaff
 * decides it for every chain (only a doc sent to its own phone number).
 *
 * Run with RULES_BUDGET_MODE=strict while changing these rules.
 * Fake data only.
 *
 * npm run test:rules:tas968-969-notif-read-guards
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {collection, doc, getDoc, getDocs, query, setDoc, updateDoc, where} = require("firebase/firestore");

const O1 = "seed-fake-tas968-o1";
const O2 = "seed-fake-tas968-o2";
const CO = "seed-fake-tas968-co";
const CO2 = "seed-fake-tas968-co2";

const users = {
  // TAS-968: callers with an empty / null phone and email.
  "dlgE": {role: "delegate", organizationUID: O1, companyUID: CO, phoneNumber: "", email: ""},
  "dlgN": {role: "delegate", organizationUID: O1, companyUID: CO, phoneNumber: null, email: null},
  "hrE": {role: "hr", organizationUID: O1, companyUID: CO, phoneNumber: ""},
  "caE": {role: "company-admin", organizationUID: O1, companyUID: CO, phoneNumber: ""},
  "caN": {role: "company-admin", organizationUID: O1, companyUID: CO, phoneNumber: null},
  "hrP": {role: "hr", organizationUID: O1, companyUID: CO, phoneNumber: "01000009680"},
  "dlgP": {role: "delegate", organizationUID: O1, companyUID: CO, phoneNumber: "01000009681"},
  // Users docs of another company with an empty / null phone and email.
  "victimE": {role: "delegate", organizationUID: O2, companyUID: CO2, phoneNumber: "", email: "", nationalId: "29001010109680"},
  "victimN": {role: "delegate", organizationUID: O2, companyUID: CO2, phoneNumber: null, email: null},
  // TAS-969: chain O1 admins and marketing.
  "oa1": {role: "organizationAdmin", organizationUID: O1},
  "oa2": {role: "organizationAdmin", organizationUID: O1},
  "oa2p": {role: "organizationAdmin", organizationUID: O1, phoneNumber: "01000009690"},
  "oa2e": {role: "organizationAdmin", organizationUID: O1, phoneNumber: ""},
  "mk1": {role: "marketing", organizationUID: O1},
  "mk1p": {role: "marketing", organizationUID: O1, phoneNumber: "01000009691"},
  "sa": {role: "super-admin"},
};

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas968-rules",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(users)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    for (const o of [O1, O2]) await setDoc(doc(db, `organizations/${o}`), {name: o, fake: true});
    // Another company's notifications with an explicit '' / null phone
    // (hr_delegate_attendance_detail_screen / wallet_remote_data_source
    // can write '' when the delegate has no phone).
    const other = {delegateUid: "someone-else", organizationUID: O2, organizationId: O2, companyUID: CO2, title: "Fake", fake: true};
    await setDoc(doc(db, "notifications/tas968-empty"), {...other, phoneNumber: "", type: "attendance_edit"});
    await setDoc(doc(db, "notifications/tas968-null"), {...other, phoneNumber: null, type: "wallet_deposit", amount: 100});
    // Regression: docs sent to a real phone.
    await setDoc(doc(db, "notifications/tas968-hr-phone"), {...other, phoneNumber: "01000009680"});
    await setDoc(doc(db, "notifications/tas968-dlg-phone"), {...other, phoneNumber: "01000009681"});
    // Own company's supervisor broadcast without companyUID on the doc.
    await setDoc(doc(db, "notifications/tas968-own-sup"), {delegateUid: `supervisor_${CO}`, title: "Fake", fake: true});
    // TAS-969: chain O1 docs not sent to oa2 / mk1.
    await setDoc(doc(db, "notifications/delete_request_r1_oa1"), {
      delegateUid: "oa1", title: "طلب حذف مندوب", type: "delegate_delete_request", requestId: "r1",
      organizationUID: O1, organizationId: O1, companyUID: CO, isRead: false, fake: true,
    });
    await setDoc(doc(db, "notifications/tas969-task-dlg"), {
      delegateUid: "dlgP", title: "Fake task", type: "task_assigned", organizationId: O1, companyUID: CO, fake: true,
    });
    await setDoc(doc(db, "notifications/tas969-o1-phone"), {
      delegateUid: "someone", phoneNumber: "01000009690", organizationUID: O1, organizationId: O1, title: "Fake", fake: true,
    });
    await setDoc(doc(db, "notifications/tas969-o1-mk-phone"), {
      delegateUid: "someone", phoneNumber: "01000009691", organizationUID: O1, organizationId: O1, title: "Fake", fake: true,
    });
    await setDoc(doc(db, "notifications/tas969-o1-empty"), {
      delegateUid: "someone", phoneNumber: "", organizationUID: O1, organizationId: O1, title: "Fake", fake: true,
    });
    await setDoc(doc(db, "notifications/tas969-all"), {delegateUid: "all", title: "Fake", fake: true});
    await setDoc(doc(db, "notifications/tas969-role"), {delegateUid: "organizationAdmin", title: "Fake", fake: true});
    await setDoc(doc(db, "notifications/tas969-mk-role"), {delegateUid: "marketing", title: "Fake", fake: true});
  });
});

after(async () => env && env.cleanup());

const as = (uid, claims = {}) =>
  env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}, ...claims}).firestore();
// The staff token the app's staff sign-in mints (role claim + staff).
const staff = (uid) => as(uid, {role: users[uid].role, staff: true});
// The delegate token (delegateLoginV2): role claim 'delegate'.
const dlgTok = (uid) => as(uid, {role: "delegate"});

describe("TAS-968: an empty / null phone on the caller's users doc matches nothing", () => {
  // Company staff (staff token): decided by canReadNotificationOtherCompany.
  for (const uid of ["hrE", "caE", "caN"]) {
    for (const id of ["tas968-empty", "tas968-null"]) {
      test(`DENY ${uid} gets another company's ${id} (rule, not budget)`, () =>
        assertDeniedByRule(getDoc(doc(as(uid), `notifications/${id}`))));
    }
    test(`DENY ${uid} lists phoneNumber == '' notifications`, () =>
      assertDeniedByRule(getDocs(query(collection(as(uid), "notifications"), where("phoneNumber", "==", "")))));
  }
  // Delegates (delegate token): not a broadcast target, refused up front.
  for (const uid of ["dlgE", "dlgN"]) {
    for (const id of ["tas968-empty", "tas968-null"]) {
      test(`DENY ${uid} (delegate token) gets another company's ${id}`, () =>
        assertDeniedByRule(getDoc(doc(dlgTok(uid), `notifications/${id}`))));
    }
  }
  test("DENY the same with a staff token (hrE, caE)", async () => {
    for (const uid of ["hrE", "caE"]) {
      await assertDeniedByRule(getDoc(doc(staff(uid), "notifications/tas968-empty")));
    }
  });
});

describe("TAS-968: users list by an empty / null phone or email", () => {
  for (const uid of ["dlgE", "dlgN"]) {
    test(`DENY ${uid} (delegate token) lists users with phoneNumber '' / null`, async () => {
      await assertDeniedByRule(getDocs(query(collection(dlgTok(uid), "users"), where("phoneNumber", "==", ""))));
      await assertDeniedByRule(getDocs(query(collection(dlgTok(uid), "users"), where("phoneNumber", "==", null))));
    });
    test(`DENY ${uid} (delegate token) lists users with email '' / null`, async () => {
      await assertDeniedByRule(getDocs(query(collection(dlgTok(uid), "users"), where("email", "==", ""))));
      await assertDeniedByRule(getDocs(query(collection(dlgTok(uid), "users"), where("email", "==", null))));
    });
  }
  test("DENY staff token with an empty / null phone lists users with phoneNumber '' / null", async () => {
    await assertDeniedByRule(getDocs(query(collection(staff("caE"), "users"), where("phoneNumber", "==", ""))));
    await assertDeniedByRule(getDocs(query(collection(staff("caN"), "users"), where("phoneNumber", "==", null))));
  });
  test("ALLOW a delegate with a real phone still lists its own users doc", async () => {
    const snap = await assertSucceeds(getDocs(query(collection(dlgTok("dlgP"), "users"),
      where("phoneNumber", "==", "01000009681"))));
    if (!snap.docs.map((d) => d.id).includes("dlgP")) throw new Error("own users doc missing");
  });
});

describe("TAS-968 regression: a real phone still reads its notifications", () => {
  test("ALLOW company staff still gets its company's supervisor broadcast", () =>
    assertSucceeds(getDoc(doc(as("hrE"), "notifications/tas968-own-sup"))));
  test("ALLOW HR with a real phone gets a doc sent to its phone (another company)", () =>
    assertSucceeds(getDoc(doc(as("hrP"), "notifications/tas968-hr-phone"))));
  test("ALLOW HR's phone query (list)", async () => {
    const snap = await assertSucceeds(getDocs(query(collection(as("hrP"), "notifications"),
      where("phoneNumber", "==", "01000009680"))));
    if (!snap.docs.map((d) => d.id).includes("tas968-hr-phone")) throw new Error("phone doc missing");
  });
  test("ALLOW delegate reads by the phones claim", () =>
    assertSucceeds(getDoc(doc(as("dlgP", {role: "delegate", phones: ["01000009681"]}), "notifications/tas968-dlg-phone"))));
  test("ALLOW super admin reads the '' doc", () =>
    assertSucceeds(getDoc(doc(as("sa"), "notifications/tas968-empty"))));
});

describe("TAS-969: same-chain admin / marketing is refused by a rule", () => {
  const alert = (db) => doc(db, "notifications/delete_request_r1_oa1");
  const theirQuery = (db) => query(collection(db, "notifications"),
    where("delegateUid", "==", "oa1"), where("organizationId", "==", O1));
  for (const uid of ["oa2", "mk1", "oa2e"]) {
    test(`DENY ${uid} gets oa1's alert (rule, not budget)`, () => assertDeniedByRule(getDoc(alert(staff(uid)))));
    test(`DENY ${uid} runs oa1's query (rule, not budget)`, () => assertDeniedByRule(getDocs(theirQuery(staff(uid)))));
    test(`DENY ${uid} gets a delegate's task notification of its chain`, () =>
      assertDeniedByRule(getDoc(doc(staff(uid), "notifications/tas969-task-dlg"))));
  }
  test("DENY org admin with an empty phone gets a same-chain '' doc", () =>
    assertDeniedByRule(getDoc(doc(staff("oa2e"), "notifications/tas969-o1-empty"))));
  test("ALLOW oa2 with a real phone reads a same-chain doc sent to its phone", () =>
    assertSucceeds(getDoc(doc(staff("oa2p"), "notifications/tas969-o1-phone"))));
  test("ALLOW marketing with a real phone reads a same-chain doc sent to its phone", () =>
    assertSucceeds(getDoc(doc(staff("mk1p"), "notifications/tas969-o1-mk-phone"))));
  test("ALLOW oa1 runs the app's org-admin query and gets its own alert", async () => {
    const snap = await assertSucceeds(getDocs(theirQuery(staff("oa1"))));
    if (snap.docs.map((d) => d.id).join() !== "delete_request_r1_oa1") throw new Error("own alert missing");
  });
  test("ALLOW org admin and marketing keep the 'all' and role broadcasts", async () => {
    await assertSucceeds(getDoc(doc(staff("oa2"), "notifications/tas969-all")));
    await assertSucceeds(getDoc(doc(staff("oa2"), "notifications/tas969-role")));
    await assertSucceeds(getDoc(doc(staff("mk1"), "notifications/tas969-all")));
    await assertSucceeds(getDoc(doc(staff("mk1"), "notifications/tas969-mk-role")));
  });
  test("ALLOW marketing's app queries (own uid + role broadcast)", async () => {
    await assertSucceeds(getDocs(query(collection(staff("mk1"), "notifications"), where("delegateUid", "==", "mk1"))));
    await assertSucceeds(getDocs(query(collection(staff("mk1"), "notifications"), where("delegateUid", "==", "marketing"))));
  });
});

// TAS-1138: onPenaltyCreated writes penalty_<id>_co_<uid> per company staff
// user, with no phoneNumber on it.
describe("TAS-1138: company staff and their own penalty notification", () => {
  const roles = {hr: "hr", ca: "company-admin", sup: "supervisor", acc: "accountant"};
  const claims = (role) => ({role, orgId: O1, organizationId: O1, companyId: CO});
  const path = (k) => `notifications/penalty_p1138_co_t1138-${k}`;
  before(async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await setDoc(doc(ctx.firestore(), "users/t1138-x"),
        {role: "hr", organizationUID: O2, companyUID: CO2, fake: true});
      for (const [k, role] of Object.entries(roles)) {
        await setDoc(doc(ctx.firestore(), `users/t1138-${k}`),
          {role, organizationUID: O1, companyUID: CO, fake: true});
        await setDoc(doc(ctx.firestore(), path(k)), {delegateUid: `t1138-${k}`, type: "penalty", title: "Fake",
          companyId: CO, organizationId: O1, isRead: false, read: false, deletedBy: [], fake: true});
      }
    });
  });
  for (const [k, role] of Object.entries(roles)) {
    test(`ALLOW ${role} lists, reads and marks its own`, async () => {
      const db = as(`t1138-${k}`, claims(role));
      await assertSucceeds(getDocs(query(collection(db, "notifications"), where("delegateUid", "==", `t1138-${k}`))));
      await assertSucceeds(updateDoc(doc(db, path(k)), {isRead: true, read: true}));
      await assertSucceeds(updateDoc(doc(db, path(k)), {deletedBy: [`t1138-${k}`]}));
    });
  }
  test("DENY a delegate of the company", () =>
    assertDeniedByRule(getDoc(doc(as("dlgP", {role: "delegate"}), path("hr")))));
  test("DENY HR of another company", () =>
    assertDeniedByRule(getDoc(doc(as("t1138-x", {role: "hr", orgId: O2, organizationId: O2, companyId: CO2}), path("hr")))));
});
