/**
 * Emulator test (TAS-905): requestPhotoPermission against a real Firestore:
 * two requests at the same moment for one company (same chain and two chains)
 * give one permission and one `already-exists` (or `aborted` busy_retry, TAS-971); a request after a rejection
 * or an ended approval passes; out of scope is refused; a supervisor whose
 * chain is only in delegate_memberships passes; the payload cannot write an
 * approved permission.
 *
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore \
 *     --project demo-tas905 "node --test functions/test/photo_permission_request.emulator.test.js"
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore, Timestamp} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const ORG_A = "seed-fake-tas905-orgA";
const ORG_B = "seed-fake-tas905-orgB";
const DAY = 24 * 60 * 60 * 1000;

test("requestPhotoPermission: one open permission per company, server-built doc", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas905"});
  const {requestPhotoPermission} = require("../lib/photo_permission_request");
  const db = getFirestore();

  const setup = async (co) => {
    await db.doc(`organizations/${ORG_A}/branches/${co}-b1`).set({branchName: "Fake Alpha"});
    await db.doc(`branches/${co}-b2`).set({name: "Fake Root", organizationUID: ORG_B});
    await db.doc(`organizations/${ORG_A}/companies/${co}`).set({companyName: "Fake Co"});
    await db.doc(`organizations/${ORG_B}/companies/${co}`).set({companyName: "Fake Co"});
    await db.doc(`organizations/${ORG_A}/companies/${co}/delegates/${co}-sup`).set({status: "active"});
  };
  const sup = (co, extra = {}) => ({auth: {uid: `${co}-sup`, token: {role: "delegate", delegateId: `${co}-sup`,
    orgId: ORG_A, companyId: co, ...extra}}});
  const supB = (co) => ({auth: {uid: `${co}-supB`, token: {role: "delegate", delegateId: `${co}-supB`,
    orgId: ORG_B, companyId: co}}});
  const hrStaff = (co) => ({auth: {uid: `${co}-hr`, token: {role: "hr"}}});
  const now = Date.now();
  const req = (co, org = ORG_A, branch = `${co}-b1`, extra = {}) => ({organizationUID: org, companyUID: co,
    branchIds: [branch], branchNames: ["x"], startDateMs: now, endDateMs: now + 3 * DAY, ...extra});
  const outcome = async (p) => {
    try {
      await p;
      return "ok";
    } catch (e) {
      const out = `${e.code}:${e.details && e.details.reason}`;
      // TAS-971: a bare Firestore error (no HttpsError reason) shows its
      // message, so a CI failure says what the emulator answered.
      if (!(e.details && e.details.reason)) console.error(`requestPhotoPermission: ${out} ${e.message}`);
      return out;
    }
  };
  // TAS-971: the two requests are sent at the same moment. The loser runs
  // its transaction again (TAS-1021) and then sees the winner's permission
  // (`already-exists`), or, if it kept losing the race, gets `aborted`
  // busy_retry ("try again"). Both are right; what matters is one winner and
  // exactly one permission. A bare error (`3:undefined`) still fails.
  const RACE_LOSER = ["already-exists:photo_permission_exists", "aborted:busy_retry"];
  const assertOneWinner = (outcomes) => {
    assert.equal(outcomes.filter((o) => o === "ok").length, 1, `one ok: ${outcomes}`);
    assert.ok(RACE_LOSER.includes(outcomes.find((o) => o !== "ok")), `loser: ${outcomes}`);
  };
  const permsOf = async (co) => (await db.collectionGroup("photo_permissions").where("companyUID", "==", co).get())
    .docs;

  // 1. Same chain, supervisor and HR at the same moment.
  const co1 = "seed-fake-tas905-co1";
  await setup(co1);
  await db.doc(`users/${co1}-hr`).set({role: "hr", companyUID: co1, organizationUID: ORG_A});
  const both = await Promise.all([
    outcome(requestPhotoPermission.run(req(co1), sup(co1))),
    outcome(requestPhotoPermission.run(req(co1), hrStaff(co1))),
  ]);
  assertOneWinner(both);
  const p1 = await permsOf(co1);
  assert.equal(p1.length, 1);
  assert.equal((await db.doc(`photo_permission_locks/${co1}`).get()).data().lastPermissionId, p1[0].id);

  // 2. Two chains of the same company at the same moment.
  const co2 = "seed-fake-tas905-co2";
  await setup(co2);
  const two = await Promise.all([
    outcome(requestPhotoPermission.run(req(co2), sup(co2))),
    outcome(requestPhotoPermission.run(req(co2, ORG_B, `${co2}-b2`), supB(co2))),
  ]);
  assertOneWinner(two);
  assert.equal((await permsOf(co2)).length, 1);

  // 3. The payload cannot approve; the server builds the doc.
  const co3 = "seed-fake-tas905-co3";
  await setup(co3);
  const res = await requestPhotoPermission.run(req(co3, ORG_A, `${co3}-b1`,
    {status: "approved", approvedBy: "x", requestedBy: "attacker", companyName: "Spoof"}), sup(co3));
  const doc = (await db.doc(`organizations/${ORG_A}/companies/${co3}/photo_permissions/${res.permissionId}`).get())
    .data();
  assert.equal(doc.status, "pending");
  assert.equal(doc.approvedBy, null);
  assert.equal(doc.requestedBy, `${co3}-sup`);
  assert.equal(doc.companyName, "Fake Co");
  assert.deepEqual(doc.branchNames, ["Fake Alpha"]);
  assert.ok(doc.createdAt && doc.startDate && doc.endDate);
  assert.equal(res.permission.status, "pending");

  // 4. After a rejection, and after an approval that ended, a new request passes.
  await db.doc(`organizations/${ORG_A}/companies/${co3}/photo_permissions/${res.permissionId}`)
    .update({status: "rejected"});
  const again = await requestPhotoPermission.run(req(co3), sup(co3));
  await db.doc(`organizations/${ORG_A}/companies/${co3}/photo_permissions/${again.permissionId}`)
    .update({status: "approved", endDate: Timestamp.fromMillis(now - 3 * DAY)});
  assert.equal(await outcome(requestPhotoPermission.run(req(co3), sup(co3))), "ok");
  // ...and while one is pending, refused.
  assert.equal(await outcome(requestPhotoPermission.run(req(co3), sup(co3))),
    "already-exists:photo_permission_exists");

  // 5. Out of scope: another company in the claims, a staff of another company,
  // and a branch of another chain.
  const co4 = "seed-fake-tas905-co4";
  await setup(co4);
  assert.equal(await outcome(requestPhotoPermission.run(req(co4), sup(co1))), "permission-denied:out_of_scope");
  await db.doc(`users/${co4}-hr`).set({role: "hr", companyUID: "other-co"});
  assert.equal(await outcome(requestPhotoPermission.run(req(co4), hrStaff(co4))), "permission-denied:out_of_scope");
  assert.equal(await outcome(requestPhotoPermission.run(req(co4, ORG_A, `${co2}-b2`), sup(co4))),
    "invalid-argument:branch_not_in_chain");
  assert.equal(await outcome(requestPhotoPermission.run(req(co4, ORG_A, `${co4}-b1`,
    {endDateMs: now - DAY}), sup(co4))), "invalid-argument:invalid_dates");
  assert.equal(await outcome(requestPhotoPermission.run(req(co4), {})), "unauthenticated:sign_in_required");
  assert.equal((await permsOf(co4)).length, 0);

  // 6. TAS-674: claims cut to fit; the chain is only in delegate_memberships
  // and there is no delegate doc under it.
  const co5 = "seed-fake-tas905-co5";
  await setup(co5);
  await db.doc(`delegate_memberships/${co5}-multi`).set({orgIds: [ORG_A], companyIds: [co5]});
  const multi = {auth: {uid: `${co5}-multi`, token: {role: "delegate", delegateId: `${co5}-multi`, orgId: "org-x"}}};
  assert.equal(await outcome(requestPhotoPermission.run(req(co5), multi)), "ok");

  // 7. A supervisor in several chains acts as its profile in this chain
  // (requestedBy from the screen, kept because it is one of its ids).
  const co6 = "seed-fake-tas905-co6";
  await setup(co6);
  await db.doc(`organizations/${ORG_A}/companies/${co6}/delegates/${co6}-pA`).set({status: "active"});
  const multiSup = {auth: {uid: `${co6}-pB`, token: {role: "delegate", delegateId: `${co6}-pB`, orgId: ORG_B,
    companyId: co6, delegateIds: [`${co6}-pB`, `${co6}-pA`]}}};
  const acted = await requestPhotoPermission.run(req(co6, ORG_A, `${co6}-b1`, {requestedBy: `${co6}-pA`}), multiSup);
  assert.equal(acted.permission.requestedBy, `${co6}-pA`);

  // 8. A company that is not under the requested chain: refused, even for
  // chain staff (no company doc and no delegate of it there).
  const orgStaff = {auth: {uid: "seed-fake-tas905-orgadmin", token: {role: "organization-admin"}}};
  await db.doc("users/seed-fake-tas905-orgadmin").set({role: "organization-admin", organizationUID: ORG_A});
  await db.doc(`organizations/${ORG_A}/branches/stray-b1`).set({branchName: "Stray"});
  assert.equal(await outcome(requestPhotoPermission.run(req("seed-fake-tas905-stray", ORG_A, "stray-b1"), orgStaff)),
    "permission-denied:out_of_scope");
  assert.equal(await outcome(requestPhotoPermission.run(req(co6, ORG_A, `${co6}-b1`), orgStaff)),
    "already-exists:photo_permission_exists");
});
