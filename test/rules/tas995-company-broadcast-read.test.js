/**
 * TAS-995: HR web never showed the company broadcast (delegateUid ==
 * 'company_<co>'): the HR list query ran canReadNotification into the
 * 1000-expression budget (refused, swallowed by queryAllSettled). TAS-968
 * fixed the list; a get of the doc still hit the budget. A cheap separate
 * allow (canReadCompanyBroadcast) decides it for the company's staff.
 *
 * Run with RULES_BUDGET_MODE=strict while changing these rules. Fake data only.
 *
 * npm run test:rules:tas995-company-broadcast-read
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {arrayUnion, collection, doc, getDoc, getDocs, limit, query, setDoc, updateDoc, where} = require("firebase/firestore");

const O1 = "seed-fake-tas995-o1";
const CO = "seed-fake-tas995-co";
const CO2 = "seed-fake-tas995-co2";

const users = {
  hr: {role: "hr", organizationUID: O1, companyUID: CO, phoneNumber: "01000009950"},
  ca: {role: "company-admin", organizationUID: O1, companyUID: CO},
  sup: {role: "supervisor", organizationUID: O1, companyUID: CO},
  acc: {role: "accountant", organizationUID: O1, companyUID: CO},
  hr2: {role: "hr", organizationUID: O1, companyUID: CO2},
  ca2: {role: "company-admin", organizationUID: O1, companyUID: CO2},
  dlg: {role: "delegate", organizationUID: O1, companyUID: CO},
  dlg2: {role: "delegate", organizationUID: O1, companyUID: CO2},
  oa: {role: "organizationAdmin", organizationUID: O1},
};

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas995-rules",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(users)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, `organizations/${O1}`), {name: O1, fake: true});
    await setDoc(doc(db, "notifications/tas995-co"), {
      delegateUid: `company_${CO}`, companyUID: CO, companyId: CO, title: "Fake company broadcast",
      type: "general", isRead: false, readBy: [], fake: true,
    });
    await setDoc(doc(db, "notifications/tas1092-dlg-co"), {
      delegateUid: `delegates_${CO}`, companyId: CO, title: "Fake delegates broadcast", type: "general", fake: true,
    });
    await setDoc(doc(db, "notifications/tas995-co2"), {
      delegateUid: `company_${CO2}`, companyUID: CO2, companyId: CO2, title: "Fake other company", type: "general", fake: true,
    });
  });
});
after(async () => env && env.cleanup());

const as = (uid, claims = {}) =>
  env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}, ...claims}).firestore();
const staff = (uid) => as(uid, {role: users[uid].role, staff: true});
const listCo = (db, co) =>
  getDocs(query(collection(db, "notifications"), where("delegateUid", "==", `company_${co}`), limit(30)));

describe("TAS-995: company broadcast company_<co> list query", () => {
  for (const uid of ["hr", "ca", "sup", "acc"]) {
    test(`ALLOW ${uid} (staff token) lists its own company_<co>`, () => assertSucceeds(listCo(staff(uid), CO)));
    test(`ALLOW ${uid} (staff token) gets its own company_<co> doc`, () =>
      assertSucceeds(getDoc(doc(staff(uid), "notifications/tas995-co"))));
  }
  test("ALLOW hr without the staff claim lists its own company_<co>", () => assertSucceeds(listCo(as("hr"), CO)));
  for (const uid of ["hr2", "ca2"]) {
    test(`DENY ${uid} (other company) lists company_<co>`, () => assertDeniedByRule(listCo(staff(uid), CO)));
    test(`DENY ${uid} (other company) gets the company_<co> doc`, () =>
      assertDeniedByRule(getDoc(doc(staff(uid), "notifications/tas995-co"))));
  }
  test("DENY an org admin (not company staff) lists company_<co>", () => assertDeniedByRule(listCo(staff("oa"), CO)));
  test("ALLOW hr marks the company broadcast read with readBy (own uid only)", () =>
    assertSucceeds(updateDoc(doc(staff("hr"), "notifications/tas995-co"), {readBy: arrayUnion("hr")})));
  test("DENY hr sets the doc-wide isRead on the shared broadcast", () =>
    assertDeniedByRule(updateDoc(doc(staff("hr"), "notifications/tas995-co"), {isRead: true})));
});

// TAS-1092: company_<co> holds penalty summaries for company staff
// (penalty_remote_data_source.dart, confidential penalties included), so a
// delegate token never reads it, its own company or another. Before the fix
// the delegate list and get ran canReadNotificationGeneral into the
// 1000-expression budget (refused by the budget, not by a rule).
const dlgToken = (id, co) => as(`dlg-${id}`, {
  role: "delegate", delegateId: id, delegateIds: [id], orgId: O1, companyId: co,
  phones: [], firebase: {sign_in_provider: "custom"},
});
describe("TAS-1092: delegate token on company_<co>", () => {
  for (const [label, co] of [["same company", CO], ["other company", CO2]]) {
    test(`DENY delegate (${label}) lists company_<co> by rule`, () =>
      assertDeniedByRule(listCo(dlgToken("d1", co), CO)));
    test(`DENY delegate (${label}) gets the company_<co> doc by rule`, () =>
      assertDeniedByRule(getDoc(doc(dlgToken("d1", co), "notifications/tas995-co"))));
  }
  test("ALLOW delegate still lists its company's delegates_<co> broadcast", () =>
    assertSucceeds(getDocs(query(collection(dlgToken("d1", CO), "notifications"),
      where("delegateUid", "==", `delegates_${CO}`), limit(30)))));
});
