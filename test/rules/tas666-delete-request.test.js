/**
 * TAS-666 (user decision 2026-12-10): a company supervisor asks to delete a
 * delegate; it never deletes directly. The chains that review the request
 * (deleteApproverOrgUids) and the review record (deleteCheck, deleteReview)
 * are written by the server only (onDeleteDelegateRequestCreated,
 * approveDelegateDeleteRequest). A chain admin reads a delete request only
 * through deleteApproverOrgUids, never through the client-written
 * organizationUIDs, and cannot change its status from the client.
 * Fake data only.
 *
 * npm run test:rules:tas666-delete-request
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {collection, deleteDoc, doc, getDoc, getDocs, query, setDoc, updateDoc, where} = require("firebase/firestore");

const BASE = "seed-fake-tas666-base";
const O1 = "seed-fake-tas666-o1";
const O3 = "seed-fake-tas666-o3";
const CO = "seed-fake-tas666-co";
const CO2 = "seed-fake-tas666-co2";

const users = {
  "sa": {role: "super-admin"},
  "ts": {role: "technical_support"},
  "sup": {role: "supervisor", organizationUID: O1, companyUID: CO},
  "ca": {role: "company-admin", organizationUID: O1, companyUID: CO},
  "hr": {role: "hr", organizationUID: O1, companyUID: CO},
  "oa1": {role: "organizationAdmin", organizationUID: O1},
  "oa3": {role: "organizationAdmin", organizationUID: O3},
  "oabase": {role: "organizationAdmin", organizationUID: BASE},
};

// The app's delete request (submitDeleteDelegateRequest), trimmed.
const deleteRequest = (extra = {}) => ({
  supervisorUid: "sup", supervisorName: "Fake Sup", companyUID: CO, companyName: "Fake 666",
  organizationUID: BASE, organizationName: "Base", fullName: "Fake Delegate", phoneNumber: "01000000000",
  nationalId: "29001010106661", paymentMethod: "free_promotion", status: "pending",
  requestType: "delete_delegate", existingDelegateUid: "d1", rejectionReason: "طلب حذف",
  createdAt: "2026-12-10T00:00:00.000Z", fake: true, ...extra,
});

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas666-rules",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(users)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, "config/subscriptions"), {freeChainOrgUids: [BASE]});
    for (const o of [BASE, O1, O3]) await setDoc(doc(db, `organizations/${o}`), {name: o, fake: true});
    await setDoc(doc(db, `organizations/${O1}/companies/${CO}`), {name: "Fake 666", fake: true});
    await setDoc(doc(db, `organizations/${O1}/companies/${CO}/delegates/d1`),
      {uid: "d1", organizationUID: O1, companyUID: CO, status: "active", fake: true});
    // An older copy outside the nested path.
    await setDoc(doc(db, "delegates/dz"), {uid: "dz", organizationUID: O1, companyUID: CO, status: "active", fake: true});
    await setDoc(doc(db, "users/d1"), {role: "delegate", organizationUID: O1, companyUID: CO, fake: true});
    // After the trigger: O1 reviews. The supervisor also wrote O3 in
    // organizationUIDs (client field): O3's admin must still not read it.
    await setDoc(doc(db, "delegate_requests/del1"), deleteRequest({
      organizationUIDs: [BASE, O3], deleteApproverOrgUids: [O1], deleteCheck: "ok",
    }));
    await setDoc(doc(db, "delegate_requests/del2"), deleteRequest({deleteApproverOrgUids: [], deleteCheck: "not_in_company"}));
  });
});

after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}}).firestore();
const byApprover = (uid, org) =>
  query(collection(as(uid), "delegate_requests"), where("deleteApproverOrgUids", "array-contains", org));

describe("the supervisor asks, it does not delete", () => {
  test("ALLOW supervisor creates a delete request for its own company", () =>
    assertSucceeds(setDoc(doc(as("sup"), "delegate_requests/new-own"), deleteRequest())));
  test("DENY supervisor creates one for another company", () =>
    assertFails(setDoc(doc(as("sup"), "delegate_requests/new-other"), deleteRequest({companyUID: CO2}))));
  for (const key of ["deleteApproverOrgUids", "deleteCheck", "deleteReview"]) {
    test(`DENY a client writes ${key} on create`, () =>
      assertFails(setDoc(doc(as("sup"), `delegate_requests/new-${key}`),
        deleteRequest({[key]: key === "deleteApproverOrgUids" ? [O3] : "ok"}))));
  }
  for (const w of ["sup", "ca", "hr"]) {
    test(`DENY ${w} deletes the nested delegate directly`, () =>
      assertFails(deleteDoc(doc(as(w), `organizations/${O1}/companies/${CO}/delegates/d1`))));
  }
  // Cancelling its own registration (web admin, delegate-request.service.ts):
  // a copy still 'pending' was never a working delegate.
  test("ALLOW supervisor deletes a copy still pending (cancelled registration)", async () => {
    await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(),
      `organizations/${O1}/companies/${CO}/delegates/p1`),
    {uid: "p1", organizationUID: O1, companyUID: CO, status: "pending", fake: true}));
    await assertSucceeds(deleteDoc(doc(as("sup"), `organizations/${O1}/companies/${CO}/delegates/p1`)));
  });
  test("DENY supervisor deletes a pending copy in another company", async () => {
    await env.withSecurityRulesDisabled((c) => setDoc(doc(c.firestore(),
      `organizations/${O3}/companies/${CO2}/delegates/p2`),
    {uid: "p2", organizationUID: O3, companyUID: CO2, status: "pending", fake: true}));
    await assertFails(deleteDoc(doc(as("sup"), `organizations/${O3}/companies/${CO2}/delegates/p2`)));
  });
  for (const w of ["sup", "ca"]) {
    test(`DENY ${w} deletes the delegate's users doc`, () => assertFails(deleteDoc(doc(as(w), "users/d1"))));
    test(`DENY ${w} deletes a copy outside the nested path`, () => assertFails(deleteDoc(doc(as(w), "delegates/dz"))));
  }
});

describe("server-only fields stay server-only", () => {
  test("DENY supervisor changes deleteApproverOrgUids", () =>
    assertFails(updateDoc(doc(as("sup"), "delegate_requests/del1"), {deleteApproverOrgUids: [O1, O3]})));
  test("DENY chain admin adds itself to deleteApproverOrgUids", () =>
    assertFails(updateDoc(doc(as("oa3"), "delegate_requests/del1"), {deleteApproverOrgUids: [O1, O3]})));
  test("DENY super admin writes deleteReview from the client", () =>
    assertFails(updateDoc(doc(as("sa"), "delegate_requests/del1"), {deleteReview: {cleanupDone: true}})));
});

describe("chain admin reads through deleteApproverOrgUids only", () => {
  test("ALLOW the listed chain's admin reads the request", () =>
    assertSucceeds(getDoc(doc(as("oa1"), "delegate_requests/del1"))));
  test("ALLOW the listed chain's admin lists with array-contains", async () => {
    const snap = await assertSucceeds(getDocs(byApprover("oa1", O1)));
    if (!snap.docs.some((d) => d.id === "del1")) throw new Error("del1 missing from the list");
  });
  test("DENY the chain admin lists delegate_requests with no filter", () =>
    assertFails(getDocs(collection(as("oa1"), "delegate_requests"))));
  test("DENY a chain the supervisor wrote in organizationUIDs (not an approver)", () =>
    assertFails(getDoc(doc(as("oa3"), "delegate_requests/del1"))));
  test("another chain's admin, listing its own chain, gets nothing of del1", async () => {
    const snap = await assertSucceeds(getDocs(byApprover("oa3", O3)));
    if (snap.docs.some((d) => d.id === "del1")) throw new Error("del1 leaked to O3");
  });
  test("DENY the base chain's admin (never an approver)", () =>
    assertFails(getDoc(doc(as("oabase"), "delegate_requests/del1"))));
  test("DENY a chain admin reads a not_in_company request", () =>
    assertFails(getDoc(doc(as("oa1"), "delegate_requests/del2"))));
  test("DENY the chain admin approves from the client", () =>
    assertFails(updateDoc(doc(as("oa1"), "delegate_requests/del1"),
      {status: "approved", reviewedBy: "oa1", reviewedAt: "2026-12-10T00:00:00.000Z"})));
});

describe("global roles keep their paths", () => {
  test("ALLOW super admin reads the request", () => assertSucceeds(getDoc(doc(as("sa"), "delegate_requests/del1"))));
  test("ALLOW technical support reads the request", () => assertSucceeds(getDoc(doc(as("ts"), "delegate_requests/del1"))));
  test("ALLOW chain admin deletes a copy outside the nested path in its chain", () =>
    assertSucceeds(deleteDoc(doc(as("oa1"), "delegates/dz"))));
  test("ALLOW super admin deletes the delegate's users doc", () =>
    assertSucceeds(deleteDoc(doc(as("sa"), "users/d1"))));
});
