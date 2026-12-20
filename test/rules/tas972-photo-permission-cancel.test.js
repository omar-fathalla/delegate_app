/**
 * TAS-972 (decision: yes, the requester cancels its own pending request):
 * HR web/app «إلغاء الطلب» deletes the nested photo_permissions doc. Before,
 * only global staff and marketing-promotion could delete, so the HR got
 * «خطأ في الصلاحيات». Now the requester may delete its own request while it
 * is pending: staff by requestedBy == auth uid (+ staffTargetOk), a
 * delegate token by one of its own ids. Anything else stays refused.
 * Fake data only.
 *
 * npm run test:rules:tas972-photo-permission-cancel
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails, assertDeniedByRule} = require("./_rules_testing");
const {collection, deleteDoc, doc, getDocs, setDoc, Timestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas972-org";
const CO = "seed-fake-tas972-co";
const CO2 = "seed-fake-tas972-co2";
const staff = {
  "sa": {role: "super-admin"},
  "ts": {role: "technical_support"},
  "hr-a": {role: "hr", organizationUID: ORG, companyUID: CO},
  "hr-b": {role: "hr", organizationUID: ORG, companyUID: CO},
  "hr-2": {role: "hr", organizationUID: ORG, companyUID: CO2},
  "admin-a": {role: "company-admin", organizationUID: ORG, companyUID: CO},
  "oa": {role: "organizationAdmin", organizationUID: ORG},
  "mk": {role: "marketing", organizationUID: ORG},
  "promo": {role: "marketing_promotion", organizationUID: ORG},
  // TAS-484-style branches marketing bound to a company (budget case).
  "bmm": {role: "branchesMarketingManager", organizationUID: ORG, companyUID: CO},
};
let env;
let n = 0;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas972",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, `organizations/${ORG}`), {name: "Fake", fake: true});
    for (const co of [CO, CO2]) await setDoc(doc(db, `organizations/${ORG}/companies/${co}`), {name: co, fake: true});
  });
});

after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const supervisor = (uid = "d1") => env.authenticatedContext(uid, {
  role: "delegate", orgId: ORG, companyId: CO, delegateId: uid,
}).firestore();

const path = (co, id) => `organizations/${ORG}/companies/${co}/photo_permissions/${id}`;
// Seeds a request (rules off) and returns its path.
async function seed(requestedBy, status = "pending", co = CO) {
  const id = `p-${n++}`;
  await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), path(co, id)), {
    organizationUID: ORG, companyUID: co, companyName: "Fake", branchIds: ["b1"], branchNames: ["Fake Branch"],
    startDate: Timestamp.now(), endDate: Timestamp.now(), status, approvedBy: status === "approved" ? "promo" : null,
    requestedBy, createdAt: Timestamp.now(), isSupervisorEnabled: true, fake: true,
  }));
  return path(co, id);
}

describe("TAS-972: the requester cancels its own pending request", () => {
  test("ALLOW HR (staff) deletes its own pending request", async () =>
    assertSucceeds(deleteDoc(doc(as("hr-a"), await seed("hr-a")))));
  test("ALLOW HR runs the app's cancel: list captured_photos, then delete", async () => {
    const p = await seed("hr-a");
    await assertSucceeds(getDocs(collection(as("hr-a"), `${p}/captured_photos`)));
    await assertSucceeds(deleteDoc(doc(as("hr-a"), p)));
  });
  test("ALLOW company admin deletes its own pending request", async () =>
    assertSucceeds(deleteDoc(doc(as("admin-a"), await seed("admin-a")))));
  test("ALLOW supervisor (delegate token) deletes its own pending request", async () =>
    assertSucceeds(deleteDoc(doc(supervisor(), await seed("d1")))));

  test("DENY HR deletes another user's pending request", async () =>
    assertDeniedByRule(deleteDoc(doc(as("hr-b"), await seed("hr-a")))));
  for (const status of ["approved", "rejected"]) {
    test(`DENY HR deletes its own ${status} request`, async () =>
      assertDeniedByRule(deleteDoc(doc(as("hr-a"), await seed("hr-a", status)))));
  }
  test("DENY HR of another company deletes a request named after it there", async () =>
    assertDeniedByRule(deleteDoc(doc(as("hr-2"), await seed("hr-2", "pending", CO)))));
  test("DENY supervisor deletes another delegate's pending request", async () =>
    assertDeniedByRule(deleteDoc(doc(supervisor("d2"), await seed("d1")))));
  test("DENY supervisor deletes its own approved request", async () =>
    assertDeniedByRule(deleteDoc(doc(supervisor(), await seed("d1", "approved")))));
  for (const uid of ["oa", "mk", "bmm"]) {
    test(`DENY ${uid} deletes HR's pending request (rule, not budget)`, async () =>
      assertDeniedByRule(deleteDoc(doc(as(uid), await seed("hr-a")))));
  }
});

describe("TAS-972: reviewers keep their delete", () => {
  for (const uid of ["sa", "ts", "promo"]) {
    test(`ALLOW ${uid} deletes an approved request`, async () =>
      assertSucceeds(deleteDoc(doc(as(uid), await seed("hr-a", "approved")))));
  }
  test("DENY marketing (not promotion) deletes an approved request", async () =>
    assertFails(deleteDoc(doc(as("mk"), await seed("hr-a", "approved")))));
});
