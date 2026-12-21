/**
 * Emulator test (TAS-914): the orphan delegate_requests script.
 *   npm --prefix functions run build && bash scripts/emulators_exec.sh --only firestore,auth \
 *     --project demo-tas914 "node --test --test-concurrency=1 functions/scripts/tas914-close-orphan-requests.emulator.test.js"
 *   (or: npm run test:scripts:tas914)
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {FieldValue, getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");

const live = !!process.env.FIRESTORE_EMULATOR_HOST;
const ORG = "seed-fake-tas914-org";
const ORG2 = "seed-fake-tas914-org2";
const CO = "seed-fake-tas914-co";
const CO2 = "seed-fake-tas914-co2";

test("guards: prod needs the allow flag; apply needs the reviewed ids file", () => {
  const {parseArgs} = require("./tas914-close-orphan-requests");
  assert.throws(() => parseArgs(["--project", "practice-firebase-72df1"]), /allow-list/);
  assert.equal(parseArgs(["--project", "practice-firebase-72df1",
    "--allow-prod-project=practice-firebase-72df1"]).isProd, true);
  assert.throws(() => parseArgs(["--project", "tashil-dev", "--apply"]), /--ids/);
  assert.throws(() => parseArgs(["--project", "tashil-dev", "--ids", "x"]), /only for --apply/);
  assert.throws(() => parseArgs(["--project", "tashil-dev", "--apply", "--ids", "x", "--out", "y"]), /dry run/);
  assert.equal(parseArgs(["--project", "tashil-dev", "--apply", "--ids", "x", "--include-dead-copies"])
      .includeDeadCopies, true);
});

test("dry run writes nothing; apply closes only reviewed orphans, once, like the trigger", {skip: !live}, async () => {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas914"});
  const db = getFirestore();
  const {dryRun, applyReviewed} = require("./tas914-close-orphan-requests");
  const {checkDelegateDuplicate} = require("../lib/check_delegate_duplicate");
  const FV = FieldValue;

  const dele = (org, co, id, data) => db.doc(`organizations/${org}/companies/${co}/delegates/${id}`).set(data);
  const req = (id, data) => db.doc(`delegate_requests/${id}`).set({companyUID: CO, organizationUID: ORG, ...data});
  const get = async (id) => (await db.doc(`delegate_requests/${id}`).get()).data();

  // live copy of d-live in another company, with no `uid` field (TAS-540)
  await dele(ORG2, CO2, "d-live", {fullName: "مندوب حي", status: "active", nationalityID: "29001010109142"});
  // only a ghost and a deleted copy for d-dead
  await dele(ORG, CO, "d-dead", {status: "active"});
  await dele(ORG2, CO2, "d-dead", {fullName: "x", status: "deleted"});

  await req("r-unpaid", {requestType: "update_national_id", status: "pending", existingDelegateUid: "d-gone",
    paymentStatus: "not_required", nationalId: "29001010109141"});
  await req("r-paid", {requestType: "update_phone", status: "pending", delegateUid: "d-gone2",
    paymentStatus: "paid", autoApproveQueue: "pending", nationalId: "29001010109143"});
  await req("r-approved", {requestType: "update_national_id", status: "approved", existingDelegateUid: "d-gone3",
    paymentStatus: "paid", nationalId: "29001010109144"});
  await req("r-new-unpaid", {requestType: "new_delegate", status: "pending", paymentStatus: "pending",
    nationalId: "29001010109145"});
  await req("r-new-paid", {requestType: "new_delegate", status: "pending", paymentStatus: "paid",
    nationalId: "29001010109146"});
  await req("r-live", {requestType: "update_phone", status: "pending", existingDelegateUid: "d-live",
    nationalId: "29001010109142"});
  await req("r-dead", {requestType: "update_phone", status: "pending", existingDelegateUid: "d-dead"});
  await req("r-renewal", {requestType: "renewal", status: "pending", existingDelegateUid: "d-gone4",
    paymentStatus: "paid"});
  await req("r-noowner", {requestType: "update_phone", status: "pending", nationalId: "29001010109147"});
  await req("r-del", {requestType: "delete_delegate", status: "pending", existingDelegateUid: "d-gone5"});
  await req("r-changes", {requestType: "update_phone", status: "pending", existingDelegateUid: "d-gone6",
    paymentStatus: "pending"});

  const before = JSON.stringify((await db.collection("delegate_requests").get()).docs.map((d) => d.data()));
  const dry = await dryRun(db, {pageSize: 3});
  assert.equal(JSON.stringify((await db.collection("delegate_requests").get()).docs.map((d) => d.data())), before,
      "dry run writes nothing");
  const cat = Object.fromEntries(dry.rows.map((r) => [r.id, r.category]));
  assert.deepEqual(cat, {
    "r-unpaid": "orphan", "r-paid": "orphan", "r-approved": "orphan", "r-del": "orphan", "r-changes": "orphan",
    "r-new-unpaid": "info_new_delegate", "r-new-paid": "info_new_delegate",
    "r-live": "has_live_copy", "r-dead": "dead_copies_only", "r-renewal": "info_renewal", "r-noowner": "no_owner",
  });
  assert.ok(!JSON.stringify(dry.rows).includes("29001010109"), "no national IDs in the report");

  // r-changes gets paid between the dry run and the apply: skipped.
  await db.doc("delegate_requests/r-changes").update({paymentStatus: "paid"});
  const file = {project: "demo-tas914", rows: dry.rows};
  const res = await applyReviewed(db, FV, file, {});
  assert.deepEqual([res.targets, res.cancelled, res.marked], [5, 2, 2]);
  assert.deepEqual(res.skipped, {changed: 1});

  const unpaid = await get("r-unpaid");
  assert.equal(unpaid.status, "cancelled");
  assert.equal(unpaid.statusReason, "delegate_deleted");
  assert.equal(unpaid.cancelledReason, "delegate_deleted");
  assert.equal(unpaid.delegateDeletedBy, "tas914_script");
  assert.equal(unpaid.delegateDeletedPath, null);
  assert.ok(unpaid.delegateDeletedAt);
  const paid = await get("r-paid");
  assert.equal(paid.status, "pending");
  assert.equal(paid.paymentStatus, "paid");
  assert.equal(paid.needsReview, true);
  assert.equal(paid.autoApproveBlocked, "delegate_deleted");
  assert.equal(paid.autoApproveQueue, undefined);
  const approved = await get("r-approved");
  assert.equal(approved.status, "approved");
  assert.equal(approved.paymentStatus, "paid");
  assert.ok(approved.delegateDeletedAt);
  assert.equal(approved.needsReview, undefined);
  assert.equal((await get("r-del")).status, "cancelled");
  for (const id of ["r-new-unpaid", "r-new-paid", "r-live", "r-dead", "r-renewal", "r-noowner", "r-changes"]) {
    assert.equal((await get(id)).delegateDeletedAt, undefined, id);
  }

  // second apply writes nothing
  const again = await applyReviewed(db, FV, file, {});
  assert.deepEqual([again.cancelled, again.marked], [0, 0]);
  assert.equal(again.skipped.already_marked, 4);
  assert.equal(again.skipped.changed, 1);

  // dead copies only: applied with the flag
  const dead = await applyReviewed(db, FV, file, {includeDeadCopies: true});
  assert.equal(dead.cancelled, 1);
  assert.equal((await get("r-dead")).status, "cancelled");

  // checkDelegateDuplicate: the marked national ID is free, the live and new ones are not
  await db.doc("users/hr914").set({role: "hr", organizationUID: ORG, companyUID: CO});
  const call = (nationalId) => checkDelegateDuplicate.run({nationalId, companyUID: CO}, {
    auth: {uid: "hr914", token: {role: "hr", orgId: ORG, organizationId: ORG, companyId: CO}},
  });
  assert.equal((await call("29001010109141")).duplicate, false, "orphan freed");
  assert.equal((await call("29001010109145")).duplicate, true, "pending new_delegate kept");
});
