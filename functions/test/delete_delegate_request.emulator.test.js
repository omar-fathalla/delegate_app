/**
 * Emulator test (TAS-666): delete_delegate requests are decided on the
 * server. onDeleteDelegateRequestCreated lists the chains that may review
 * (copies in the request's company, the base chain too since TAS-858) and alerts their
 * admins; approveDelegateDeleteRequest lets the super admin, technical support
 * or one of those chain admins decide, deletes every copy in the company,
 * users/{uid} and the tracking, and finishes a cleanup that stopped half way.
 * Fake data only.
 *
 *   npm run test:e2e:tas666-delete-request
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const BASE = "seed-fake-tas666-base";
const O1 = "seed-fake-tas666-o1";
const O2 = "seed-fake-tas666-o2";
const O3 = "seed-fake-tas666-o3";
const CO = "seed-fake-tas666-co";
const CO2 = "seed-fake-tas666-co2";

const claims = {
  sa: {role: "super-admin"},
  ts: {role: "technical_support"},
  sup: {role: "supervisor", orgId: O1, organizationId: O1, companyId: CO},
  oa1: {role: "organization-admin", orgId: O1, organizationId: O1},
  oa3: {role: "organization-admin", orgId: O3, organizationId: O3},
  oabase: {role: "organization-admin", orgId: BASE, organizationId: BASE},
};

test("delete requests: approver chains, decision, cleanup and resume", {skip: !live}, async (t) => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas666"});
  const {approveDelegateDeleteRequest, onDeleteDelegateRequestCreated} = require("../lib/delete_delegate_request");
  const db = getFirestore();

  const call = (uid, data) => approveDelegateDeleteRequest.run(data, {auth: {uid, token: claims[uid]}});
  const rejects = async (p, code, reason) => {
    await assert.rejects(p, (e) => {
      assert.equal(e.code, code);
      assert.equal(e.details?.reason, reason);
      return true;
    });
  };
  const copy = (org, co, id) => db.doc(`organizations/${org}/companies/${co}/delegates/${id}`);
  const seedCopy = (org, co, id, extra = {uid: id}) => copy(org, co, id).set({
    organizationUID: org, companyUID: co, status: "active", fullName: "مندوب وهمي", fake: true, ...extra,
  });
  const request = (id, data) => db.doc(`delegate_requests/${id}`).set({
    requestType: "delete_delegate", status: "pending", companyUID: CO, companyName: "Fake 666",
    organizationUID: BASE, supervisorUid: "sup", supervisorName: "مشرف وهمي", fullName: "مندوب وهمي",
    rejectionReason: "طلب حذف", fake: true, ...data,
  });
  const fireCreate = async (id) => {
    const snap = await db.doc(`delegate_requests/${id}`).get();
    await onDeleteDelegateRequestCreated.run(snap, {params: {requestId: id}});
    return (await db.doc(`delegate_requests/${id}`).get()).data();
  };
  const exists = async (path) => (await db.doc(path).get()).exists;

  await db.doc("config/subscriptions").set({freeChainOrgUids: [BASE]});
  for (const o of [BASE, O1, O2, O3]) await db.doc(`organizations/${o}`).set({name: o, fake: true});
  await db.doc("users/oa1").set({role: "organization-admin", organizationUID: O1, fullName: "أدمن وهمي", fake: true});
  await db.doc("users/oa2").set({role: "organizationAdmin", organizationUID: O2, fake: true});
  // Listed only through organizationUIDs: the rules and the callable do not
  // accept that chain, so no alert either.
  await db.doc("users/oa2list").set({role: "organizationAdmin", organizationUIDs: [O2], fake: true});
  await db.doc("users/oabase").set({role: "organization-admin", organizationUID: BASE, fake: true});
  await db.doc("users/sup").set({role: "supervisor", organizationUID: O1, companyUID: CO, fake: true});

  // d1: in CO on the base chain, O1 and O2 (the O2 copy has no uid field),
  // and the same uid in another company (CO2 on O3), which must stay.
  await seedCopy(BASE, CO, "d1");
  await seedCopy(O1, CO, "d1");
  await seedCopy(O2, CO, "d1", {});
  await seedCopy(O3, CO2, "d1");
  await db.doc("users/d1").set({role: "delegate", companyUID: CO, fake: true});
  await db.doc("delegate_tracking/d1").set({uid: "d1", fake: true});
  await db.doc("delegate_tracking/d1/breadcrumbs/b1").set({lat: 0, fake: true});
  // dx: only in CO2. A CO supervisor's request for it has no approver.
  await seedCopy(O3, CO2, "dx");

  await t.test("trigger lists the request company's chains, base chain included, and alerts their admins", async () => {
    await request("r1", {existingDelegateUid: "d1"});
    const r1 = await fireCreate("r1");
    // TAS-858: the base chain holds d1 in CO, so its admin reviews too.
    assert.deepEqual(r1.deleteApproverOrgUids, [BASE, O1, O2].sort());
    assert.equal(r1.deleteCheck, "ok");
    assert.equal(await exists("notifications/delete_request_r1_oa1"), true);
    assert.equal(await exists("notifications/delete_request_r1_oa2"), true);
    assert.equal(await exists("notifications/delete_request_r1_oabase"), true);
    assert.equal(await exists("notifications/delete_request_r1_oa2list"), false);
    // TAS-851: the alert must match the app's org-admin queries (the list,
    // and markAllAsRead adds isRead == false), or the admin never sees it.
    for (const [uid, org] of [["oa1", O1], ["oa2", O2], ["oabase", BASE]]) {
      const q = await db.collection("notifications")
        .where("delegateUid", "==", uid).where("organizationId", "==", org)
        .where("isRead", "==", false).get();
      assert.deepEqual(q.docs.map((d) => d.id), [`delete_request_r1_${uid}`]);
      assert.equal(q.docs[0].get("organizationUID"), org);
    }
  });

  await t.test("a delegate outside the request's company: no approvers, no alert, refused for everyone", async () => {
    await request("rx", {existingDelegateUid: "dx"});
    const rx = await fireCreate("rx");
    assert.deepEqual(rx.deleteApproverOrgUids, []);
    assert.equal(rx.deleteCheck, "not_in_company");
    const alerts = await db.collection("notifications").where("requestId", "==", "rx").get();
    assert.equal(alerts.size, 0);
    await rejects(call("sa", {requestId: "rx", approve: true}), "failed-precondition", "not_in_company");
    assert.equal(await exists(`organizations/${O3}/companies/${CO2}/delegates/dx`), true);
  });

  await t.test("the trigger ignores other request types", async () => {
    await request("rn", {requestType: "new_delegate"});
    const rn = await fireCreate("rn");
    assert.equal(rn.deleteCheck, undefined);
  });

  await t.test("not approvers: supervisor, the admin of a chain with no copy in the company", async () => {
    await rejects(call("sup", {requestId: "r1", approve: true}), "permission-denied", "not_approver");
    // O3 holds d1 only in another company (CO2): not an approver here.
    await rejects(call("oa3", {requestId: "r1", approve: true}), "permission-denied", "org_not_approver");
    await rejects(call("sa", {requestId: "rn", approve: true}), "failed-precondition", "not_delete_request");
    assert.equal((await db.doc("delegate_requests/r1").get()).get("status"), "pending");
  });

  await t.test("a chain admin approves: every company copy goes; users and tracking stay for the other company", async () => {
    const res = await call("oa1", {requestId: "r1", approve: true, reviewerName: "السوبر أدمن"});
    assert.equal(res.approved, true);
    for (const o of [BASE, O1, O2]) assert.equal(await exists(`organizations/${o}/companies/${CO}/delegates/d1`), false, o);
    assert.equal(await exists(`organizations/${O3}/companies/${CO2}/delegates/d1`), true, "other company kept");
    assert.equal(await exists("users/d1"), true, "still works for CO2");
    assert.equal(await exists("delegate_tracking/d1"), true);
    const r1 = (await db.doc("delegate_requests/r1").get()).data();
    assert.equal(r1.status, "approved");
    assert.equal(r1.reviewedBy, "أدمن وهمي");
    assert.equal(r1.deleteReview.role, "org_admin");
    assert.equal(r1.deleteReview.orgUid, O1);
    assert.equal(r1.deleteReview.byUid, "oa1");
    assert.equal(r1.deleteReview.cleanupDone, true);
    const n = (await db.doc("notifications/delete_request_decision_r1").get()).data();
    assert.equal(n.delegateUid, "sup");
    assert.equal(n.type, "delegate_deleted");
    assert.equal(n.senderName, "أدمن وهمي", "name from the users doc, not the client");
    assert.equal(n.senderRole, "organizationAdmin");
    assert.equal((await call("sa", {requestId: "r1", approve: true})).alreadyDone, true);
    await rejects(call("sa", {requestId: "r1", approve: false, reason: "x"}), "failed-precondition", "not_pending");
  });

  // TAS-858 (user decision 2026-12-12): the base chain's admin approves a
  // delegate it holds in the request's company; every company copy goes.
  await t.test("the base chain's admin approves: every company copy goes, the other company's stays", async () => {
    await seedCopy(BASE, CO, "d11");
    await seedCopy(O1, CO, "d11");
    await seedCopy(O3, CO2, "d11");
    await db.doc("users/d11").set({role: "delegate", companyUID: CO, fake: true});
    await request("r11", {existingDelegateUid: "d11", organizationUID: O1});
    const r11 = await fireCreate("r11");
    assert.deepEqual(r11.deleteApproverOrgUids, [BASE, O1].sort());
    const n = (await db.doc("notifications/delete_request_r11_oabase").get()).data();
    assert.equal(n.organizationId, BASE);
    assert.equal(n.organizationUID, BASE);
    await rejects(call("oa3", {requestId: "r11", approve: true}), "permission-denied", "org_not_approver");
    const res = await call("oabase", {requestId: "r11", approve: true});
    assert.equal(res.approved, true);
    for (const o of [BASE, O1]) assert.equal(await exists(`organizations/${o}/companies/${CO}/delegates/d11`), false, o);
    assert.equal(await exists(`organizations/${O3}/companies/${CO2}/delegates/d11`), true, "other company kept");
    const done = (await db.doc("delegate_requests/r11").get()).data();
    assert.equal(done.deleteReview.role, "org_admin");
    assert.equal(done.deleteReview.orgUid, BASE);
    assert.equal(done.deleteReview.cleanupDone, true);
  });

  // A delegate with no copy on the base chain: its admin is not an approver.
  await t.test("the base chain's admin is not an approver when the base chain does not hold the delegate", async () => {
    await seedCopy(O1, CO, "d12");
    await request("r12", {existingDelegateUid: "d12", organizationUID: O1});
    const r12 = await fireCreate("r12");
    assert.deepEqual(r12.deleteApproverOrgUids, [O1]);
    assert.equal(await exists("notifications/delete_request_r12_oabase"), false);
    await rejects(call("oabase", {requestId: "r12", approve: true}), "permission-denied", "org_not_approver");
    assert.equal((await db.doc("delegate_requests/r12").get()).get("status"), "pending");
  });

  await t.test("a cleanup that stopped after the claim finishes on the next call, alert sent once", async () => {
    await seedCopy(O1, CO, "d2");
    await db.doc("users/d2").set({role: "delegate", fake: true});
    await request("r2", {
      existingDelegateUid: "d2", status: "approved",
      deleteReview: {decision: "approved", byUid: "oa1", role: "org_admin", orgUid: O1, approverOrgUids: [O1],
        targets: [`organizations/${O1}/companies/${CO}/delegates/d2`], cleanupDone: false},
    });
    await rejects(call("oa3", {requestId: "r2", approve: true}), "permission-denied", "org_not_approver");
    const res = await call("oa1", {requestId: "r2", approve: true});
    assert.equal(res.approved, true);
    assert.equal(await exists(`organizations/${O1}/companies/${CO}/delegates/d2`), false);
    assert.equal(await exists("users/d2"), false);
    assert.equal((await db.doc("delegate_requests/r2").get()).get("deleteReview.cleanupDone"), true);
    assert.equal((await call("oa1", {requestId: "r2", approve: true})).alreadyDone, true);
    const alerts = await db.collection("notifications").where("requestId", "==", "r2").get();
    assert.equal(alerts.size, 1);
  });

  await t.test("two approvals at once run the delete once and alert once", async () => {
    await seedCopy(O1, CO, "d3");
    await db.doc("users/d3").set({role: "delegate", companyUID: CO, fake: true});
    await db.doc("delegate_tracking/d3").set({uid: "d3", fake: true});
    await db.doc("delegate_tracking/d3/breadcrumbs/b1").set({lat: 0, fake: true});
    await request("r3", {existingDelegateUid: "d3"});
    const results = await Promise.all([
      call("sa", {requestId: "r3", approve: true}),
      call("ts", {requestId: "r3", approve: true}),
    ]);
    assert.ok(results.every((r) => r.done === true));
    assert.equal(await exists(`organizations/${O1}/companies/${CO}/delegates/d3`), false);
    assert.equal(await exists("users/d3"), false, "no copy left anywhere: users goes");
    assert.equal(await exists("delegate_tracking/d3"), false);
    assert.equal(await exists("delegate_tracking/d3/breadcrumbs/b1"), false);
    const r3 = (await db.doc("delegate_requests/r3").get()).data();
    assert.equal(r3.status, "approved");
    assert.equal(r3.deleteReview.cleanupDone, true);
    const alerts = await db.collection("notifications").where("requestId", "==", "r3").get();
    assert.equal(alerts.size, 1);
  });

  // Grok review: an older copy in another company with no uid field is not
  // found by the uid query; the path lookup over the companies the delegate
  // is known in (users/{uid}) finds it, so users and tracking stay.
  await t.test("an old copy with no uid in another company keeps users and tracking", async () => {
    await seedCopy(O1, CO, "d8");
    await seedCopy(O3, CO2, "d8", {});
    await db.doc("users/d8").set({role: "delegate", companyUID: CO2, fake: true});
    await db.doc("delegate_tracking/d8").set({uid: "d8", fake: true});
    await request("r8", {existingDelegateUid: "d8"});
    const res = await call("sa", {requestId: "r8", approve: true});
    assert.equal(res.approved, true);
    assert.equal(await exists(`organizations/${O1}/companies/${CO}/delegates/d8`), false);
    assert.equal(await exists(`organizations/${O3}/companies/${CO2}/delegates/d8`), true, "other company untouched");
    assert.equal(await exists("users/d8"), true, "still works for CO2");
    assert.equal(await exists("delegate_tracking/d8"), true);
  });

  await t.test("an old top-level delegates/{uid} copy with no uid keeps users", async () => {
    await seedCopy(O1, CO, "d9");
    await db.doc("delegates/d9").set({organizationUID: O3, companyUID: CO2, status: "active", fake: true});
    await db.doc("users/d9").set({role: "delegate", companyUID: CO, fake: true});
    await request("r9", {existingDelegateUid: "d9"});
    await call("sa", {requestId: "r9", approve: true});
    assert.equal(await exists(`organizations/${O1}/companies/${CO}/delegates/d9`), false);
    assert.equal(await exists("users/d9"), true);
  });

  // code-review: a legacy top-level copy of the SAME company with no uid is a
  // target, so it is deleted and does not keep users/{uid} alive.
  await t.test("an old top-level copy of the request's company is deleted with the rest", async () => {
    await seedCopy(O1, CO, "d10");
    await db.doc("delegates/d10").set({organizationUID: O1, companyUID: CO, status: "active", fake: true});
    await db.doc("users/d10").set({role: "delegate", companyUID: CO, fake: true});
    await request("r10", {existingDelegateUid: "d10"});
    await call("sa", {requestId: "r10", approve: true});
    assert.equal(await exists("delegates/d10"), false);
    assert.equal(await exists("users/d10"), false, "no copy left anywhere: users goes");
  });

  await t.test("reject: status, reason, supervisor alert; the delegate stays", async () => {
    await seedCopy(O1, CO, "d4");
    await request("r4", {existingDelegateUid: "d4"});
    await rejects(call("sa", {requestId: "r4", approve: false, reason: ""}), "invalid-argument", "reason_required");
    await call("oa1", {requestId: "r4", approve: false, reason: "المندوب لسه شغال"});
    const r4 = (await db.doc("delegate_requests/r4").get()).data();
    assert.equal(r4.status, "rejected");
    assert.equal(r4.rejectionReason, "المندوب لسه شغال");
    assert.equal(r4.deleteReview.decision, "rejected");
    assert.equal(await exists(`organizations/${O1}/companies/${CO}/delegates/d4`), true);
    assert.equal((await db.doc("notifications/delete_request_decision_r4").get()).get("type"), "subscription_rejected");
    await rejects(call("sa", {requestId: "r4", approve: true}), "failed-precondition", "not_pending");
  });

  await t.test("technical support cannot decide a request it supervises", async () => {
    await seedCopy(O1, CO, "d5");
    await request("r5", {existingDelegateUid: "d5", supervisorUid: "ts"});
    await rejects(call("ts", {requestId: "r5", approve: true}), "permission-denied", "own_request");
  });

  await t.test("a stale request (delegate already gone) can still be rejected", async () => {
    await request("r6", {existingDelegateUid: "gone", deleteApproverOrgUids: [O1], deleteCheck: "ok"});
    await rejects(call("sa", {requestId: "r6", approve: true}), "failed-precondition", "not_in_company");
    await rejects(call("oa3", {requestId: "r6", approve: false, reason: "x"}), "permission-denied", "org_not_approver");
    await call("oa1", {requestId: "r6", approve: false, reason: "المندوب اتمسح"});
    assert.equal((await db.doc("delegate_requests/r6").get()).get("status"), "rejected");
  });

  await t.test("an old request with no company finds it from the request's chain", async () => {
    await db.doc(`organizations/${O1}/companies/${CO}`).set({name: "Fake 666", fake: true});
    await seedCopy(O1, CO, "d7");
    await request("r7", {existingDelegateUid: "d7", companyUID: "", organizationUID: O1});
    const res = await call("sa", {requestId: "r7", approve: true});
    assert.equal(res.approved, true);
    assert.equal(await exists(`organizations/${O1}/companies/${CO}/delegates/d7`), false);
  });
});
