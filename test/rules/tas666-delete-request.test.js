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
const {initializeTestEnvironment, assertSucceeds, assertFails, assertDeniedByRule} = require("./_rules_testing");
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
  // TAS-853: marketing in O3, and an O3 admin with a phone number.
  "mk3": {role: "marketing", organizationUID: O3},
  "oa3p": {role: "organizationAdmin", organizationUID: O3, phoneNumber: "01000008530"},
  // TAS-853 (Grok round 2): older staff docs with an empty phone.
  "oa3e": {role: "organizationAdmin", organizationUID: O3, phoneNumber: ""},
  "mk3e": {role: "marketing", organizationUID: O3, phoneNumber: ""},
  "mk3p": {role: "marketing", organizationUID: O3, phoneNumber: "01000008531"},
  "oa3n": {role: "organizationAdmin", organizationUID: O3, phoneNumber: null},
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
    // TAS-858: the delegate also has a copy on the base chain in CO, so the
    // trigger lists the base chain too. And a new-delegate request on the
    // base chain, which its admin still must not read (TAS-254).
    await setDoc(doc(db, "delegate_requests/del4"), deleteRequest({
      existingDelegateUid: "d4", organizationUID: O1, deleteApproverOrgUids: [BASE, O1], deleteCheck: "ok",
    }));
    await setDoc(doc(db, "delegate_requests/new-base"), deleteRequest({
      requestType: "new_delegate", existingDelegateUid: "", fake: true,
    }));
    // TAS-851: the trigger's chain-admin alerts (chainAdminNotifications):
    // del1 for O1's admin, and one for O3's admin on another request (del3).
    for (const [req, uid, org] of [["del1", "oa1", O1], ["del3", "oa3", O3], ["del4", "oabase", BASE]]) {
      await setDoc(doc(db, `notifications/delete_request_${req}_${uid}`), {
        delegateUid: uid, title: "طلب حذف مندوب", body: "Fake", type: "delegate_delete_request",
        requestId: req, organizationUID: org, organizationId: org, companyUID: CO, isRead: false, fake: true,
      });
    }
    // TAS-853: broadcasts an org admin must keep reading.
    await setDoc(doc(db, "notifications/tas853-all"), {delegateUid: "all", title: "Fake", fake: true});
    await setDoc(doc(db, "notifications/tas853-role"), {delegateUid: "organizationAdmin", title: "Fake", fake: true});
    await setDoc(doc(db, "notifications/tas853-mk-role"), {delegateUid: "marketing", title: "Fake", fake: true});
    await setDoc(doc(db, "notifications/tas853-phone"), {
      delegateUid: "someone", phoneNumber: "01000008530", organizationUID: O1, organizationId: O1, title: "Fake", fake: true,
    });
    // Other chain's docs with an explicit empty / null phone (the app can
    // write '' when a delegate has no phone).
    await setDoc(doc(db, "notifications/tas853-empty-phone"), {
      delegateUid: "someone", phoneNumber: "", organizationUID: O1, organizationId: O1, title: "Fake", fake: true,
    });
    await setDoc(doc(db, "notifications/tas853-null-phone"), {
      delegateUid: "someone", phoneNumber: null, organizationUID: O1, organizationId: O1, title: "Fake", fake: true,
    });
    await setDoc(doc(db, "notifications/tas853-mk-phone"), {
      delegateUid: "someone", phoneNumber: "01000008531", organizationUID: O1, organizationId: O1, title: "Fake", fake: true,
    });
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
  // Cancelling its own web registration (delegate-request.service.ts
  // cancelRequest$ on a create request): the web create writes
  // status 'pending' + statusReason 'create', and such a copy was never active.
  const NEST = (id) => `organizations/${O1}/companies/${CO}/delegates/${id}`;
  const seedCopy = (id, data, path = NEST(id)) => env.withSecurityRulesDisabled((c) =>
    setDoc(doc(c.firestore(), path), {uid: id, organizationUID: O1, companyUID: CO, fake: true, ...data}));
  for (const w of ["sup", "ca", "hr"]) {
    test(`ALLOW ${w} deletes a web registration still pending (cancelled create)`, async () => {
      await seedCopy(`p1-${w}`, {status: "pending", statusReason: "create"});
      await assertSucceeds(deleteDoc(doc(as(w), NEST(`p1-${w}`))));
    });
    // Grok review: the supervisor's ID re-upload (supervisorReuploadDelegateDocument)
    // moves an ACTIVE copy to pending with this reason; it is still a working
    // delegate, so it goes through the delete request.
    test(`DENY ${w} deletes a copy moved active -> pending by an ID re-upload`, async () => {
      await seedCopy(`r1-${w}`, {status: "pending", statusReason: "supervisor_id_reupload"});
      await assertFails(deleteDoc(doc(as(w), NEST(`r1-${w}`))));
    });
    // A pending copy with no reason (e.g. the Paymob placeholder, or an older
    // copy) is not a web registration: no direct delete.
    test(`DENY ${w} deletes a pending copy without statusReason 'create'`, async () => {
      await seedCopy(`n1-${w}`, {status: "pending"});
      await assertFails(deleteDoc(doc(as(w), NEST(`n1-${w}`))));
    });
    // The lock that keeps the exception honest: company staff cannot write
    // statusReason back to 'create' on a re-upload copy, then delete it.
    test(`DENY ${w} rewrites statusReason to 'create' on a re-upload copy`, async () => {
      await seedCopy(`w1-${w}`, {status: "pending", statusReason: "supervisor_id_reupload"});
      await assertFails(updateDoc(doc(as(w), NEST(`w1-${w}`)), {statusReason: "create"}));
    });
  }
  test("DENY supervisor deletes an active copy whose statusReason is still 'create'", async () => {
    await seedCopy("a1", {status: "active", statusReason: "create"});
    await assertFails(deleteDoc(doc(as("sup"), NEST("a1"))));
  });
  // code-review: approval keeps statusReason 'create' on the active copy, so
  // no client may move a copy back to pending with that reason (it would
  // reopen the delete exception). Another reason is fine.
  test("DENY super admin moves an active 'create' copy to pending keeping 'create'", async () => {
    await seedCopy("a2", {status: "active", statusReason: "create"});
    await assertFails(updateDoc(doc(as("sa"), NEST("a2")), {status: "pending"}));
  });
  test("ALLOW super admin moves an active copy to pending with another reason", async () => {
    await seedCopy("a3", {status: "active", statusReason: "create"});
    await assertSucceeds(updateDoc(doc(as("sa"), NEST("a3")), {status: "pending", statusReason: "staff_review"}));
  });
  test("ALLOW super admin still deletes a re-upload copy", async () => {
    await seedCopy("r2", {status: "pending", statusReason: "supervisor_id_reupload"});
    await assertSucceeds(deleteDoc(doc(as("sa"), NEST("r2"))));
  });
  test("ALLOW super admin still writes statusReason", async () => {
    await seedCopy("r3", {status: "pending", statusReason: "supervisor_id_reupload"});
    await assertSucceeds(updateDoc(doc(as("sa"), NEST("r3")), {statusReason: "create"}));
  });
  test("DENY supervisor deletes a pending web registration in another company", async () => {
    const path = `organizations/${O3}/companies/${CO2}/delegates/p2`;
    await seedCopy("p2", {organizationUID: O3, companyUID: CO2, status: "pending", statusReason: "create"}, path);
    await assertFails(deleteDoc(doc(as("sup"), path)));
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
  test("DENY the base chain's admin when the base chain is not listed", () =>
    assertFails(getDoc(doc(as("oabase"), "delegate_requests/del1"))));
  test("DENY a chain admin reads a not_in_company request", () =>
    assertFails(getDoc(doc(as("oa1"), "delegate_requests/del2"))));
  test("DENY the chain admin approves from the client", () =>
    assertFails(updateDoc(doc(as("oa1"), "delegate_requests/del1"),
      {status: "approved", reviewedBy: "oa1", reviewedAt: "2026-12-10T00:00:00.000Z"})));
});

// TAS-858 (user decision 2026-12-12): the base chain's admin reviews a delete
// request when the base chain holds the delegate in the request's company
// (listed by the server). Its other base-chain requests stay hidden (TAS-254).
describe("base chain admin reads a delete request listed for it (TAS-858)", () => {
  test("ALLOW the base chain's admin reads a request that lists the base chain", () =>
    assertSucceeds(getDoc(doc(as("oabase"), "delegate_requests/del4"))));
  test("ALLOW the base chain's admin lists with array-contains, only what lists it", async () => {
    const snap = await assertSucceeds(getDocs(byApprover("oabase", BASE)));
    const ids = snap.docs.map((d) => d.id);
    if (!ids.includes("del4")) throw new Error("del4 missing from the list");
    if (ids.some((id) => id !== "del4")) throw new Error(`leaked: ${ids.join()}`);
  });
  test("DENY the base chain's admin reads a new-delegate request on the base chain", () =>
    assertFails(getDoc(doc(as("oabase"), "delegate_requests/new-base"))));
  test("DENY the base chain's admin lists its chain's requests by organizationUID", () =>
    assertFails(getDocs(query(collection(as("oabase"), "delegate_requests"), where("organizationUID", "==", BASE)))));
  test("DENY the base chain's admin approves from the client", () =>
    assertFails(updateDoc(doc(as("oabase"), "delegate_requests/del4"),
      {status: "approved", reviewedBy: "oabase", reviewedAt: "2026-12-12T00:00:00.000Z"})));
  test("DENY another chain's admin (not listed) reads it", () =>
    assertFails(getDoc(doc(as("oa3"), "delegate_requests/del4"))));
  test("ALLOW the base chain's admin gets its alert with the app's query", async () => {
    const snap = await assertSucceeds(getDocs(query(collection(as("oabase"), "notifications"),
      where("delegateUid", "==", "oabase"), where("organizationId", "==", BASE))));
    const ids = snap.docs.map((d) => d.id);
    if (ids.join() !== "delete_request_del4_oabase") throw new Error(`got ${ids.join()}`);
  });
});

describe("chain admin sees its delete-request alert (TAS-851)", () => {
  // The app's org-admin notifications query (notification_remote_data_source.dart).
  const appQuery = (uid, org) => query(collection(as(uid), "notifications"),
    where("delegateUid", "==", uid), where("organizationId", "==", org));
  test("ALLOW the chain admin runs the app's query and gets its own alert only", async () => {
    const snap = await assertSucceeds(getDocs(appQuery("oa1", O1)));
    const ids = snap.docs.map((d) => d.id);
    if (ids.join() !== "delete_request_del1_oa1") throw new Error(`got ${ids.join()}`);
  });
  // This query filters delegateUid == oa3, so it cannot prove a DENY on oa1's
  // alert; the explicit DENY is in the TAS-853 block below.
  test("another chain's admin gets its own alert, not oa1's", async () => {
    const snap = await assertSucceeds(getDocs(appQuery("oa3", O3)));
    const ids = snap.docs.map((d) => d.id);
    if (ids.join() !== "delete_request_del3_oa3") throw new Error(`got ${ids.join()}`);
  });
});

describe("global roles keep their paths", () => {
  test("ALLOW super admin reads the request", () => assertSucceeds(getDoc(doc(as("sa"), "delegate_requests/del1"))));
  test("ALLOW technical support reads the request", () => assertSucceeds(getDoc(doc(as("ts"), "delegate_requests/del1"))));
  test("ALLOW chain admin deletes a copy outside the nested path in its chain", () =>
    assertSucceeds(deleteDoc(doc(as("oa1"), "delegates/dz"))));
  test("ALLOW super admin deletes the delegate's users doc", () =>
    assertSucceeds(deleteDoc(doc(as("sa"), "users/d1"))));
});

// TAS-853: another chain's org admin (or marketing) reading oa1's alert was
// refused by the 1000-expression budget, not by a rule. Now a cheap branch
// decides org-scoped staff tokens on another chain's docs (only a phone
// match is granted there, as in the general helper). Same-chain docs are
// not touched by this change: another admin / marketing of the same chain is
// still refused by the budget, not by a rule (follow-up TAS-969).
describe("org-scoped staff of another chain is refused by a rule (TAS-853)", () => {
  const alert = (uid) => doc(as(uid), "notifications/delete_request_del1_oa1");
  const theirQuery = (uid) => query(collection(as(uid), "notifications"),
    where("delegateUid", "==", "oa1"), where("organizationId", "==", O1));
  test("DENY oa3 gets oa1's alert (rule, not budget)", () => assertDeniedByRule(getDoc(alert("oa3"))));
  test("DENY oa3 runs oa1's query (rule, not budget)", () => assertDeniedByRule(getDocs(theirQuery("oa3"))));
  test("DENY marketing of another chain gets oa1's alert (rule, not budget)", () =>
    assertDeniedByRule(getDoc(alert("mk3"))));
  test("DENY oa3 with a phone on its users doc, doc without phoneNumber (rule, not error)", () =>
    assertDeniedByRule(getDoc(alert("oa3p"))));
  test("ALLOW oa3 reads another chain's doc sent to its own phone number", () =>
    assertSucceeds(getDoc(doc(as("oa3p"), "notifications/tas853-phone"))));
  // Grok round 2: an empty phone on the users doc must not match a doc
  // without phoneNumber ('' == '').
  test("DENY org admin with an empty phone gets oa1's alert (no phoneNumber on it)", () =>
    assertDeniedByRule(getDoc(alert("oa3e"))));
  test("DENY marketing with an empty phone gets oa1's alert (no phoneNumber on it)", () =>
    assertDeniedByRule(getDoc(alert("mk3e"))));
  test("DENY empty / null phones on another chain's docs with phoneNumber '' or null", async () => {
    for (const uid of ["oa3e", "mk3e", "oa3n"]) {
      for (const id of ["tas853-empty-phone", "tas853-null-phone"]) {
        await assertDeniedByRule(getDoc(doc(as(uid), `notifications/${id}`)));
      }
    }
    await assertDeniedByRule(getDoc(alert("oa3n")));
  });
  // The app's phone query (notification_remote_data_source.dart) is a list,
  // not a get: it must still pass the !orgScoped() branch.
  test("ALLOW org admin's phone query (list) returns its phone doc", async () => {
    const snap = await assertSucceeds(getDocs(query(collection(as("oa3p"), "notifications"),
      where("phoneNumber", "==", "01000008530"))));
    if (!snap.docs.map((d) => d.id).includes("tas853-phone")) throw new Error("phone doc missing");
  });
  test("ALLOW marketing's phone query (list) returns its phone doc", async () => {
    const snap = await assertSucceeds(getDocs(query(collection(as("mk3p"), "notifications"),
      where("phoneNumber", "==", "01000008531"))));
    if (!snap.docs.map((d) => d.id).includes("tas853-mk-phone")) throw new Error("phone doc missing");
  });
  test("ALLOW oa1 still reads its own alert", () => assertSucceeds(getDoc(alert("oa1"))));
  test("ALLOW org admin and marketing keep the 'all' and role broadcasts", async () => {
    await assertSucceeds(getDoc(doc(as("oa3"), "notifications/tas853-all")));
    await assertSucceeds(getDoc(doc(as("oa3"), "notifications/tas853-role")));
    await assertSucceeds(getDoc(doc(as("mk3"), "notifications/tas853-all")));
    await assertSucceeds(getDoc(doc(as("mk3"), "notifications/tas853-mk-role")));
  });
});
