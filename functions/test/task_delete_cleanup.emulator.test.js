/**
 * Emulator test (TAS-533): deleting a task deletes its notifications
 * (task with no proofs too), in pages past 400, twice is harmless, and the
 * notifications of another task or of another chain with the same taskId
 * stay. The proofs docs and their files go too. Fake data only.
 *
 *   npm run test:rules:tas533-task-delete-notifications
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

function init() {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas533"});
  return {db: getFirestore()};
}

async function seedNotifications(db, n, data) {
  for (let i = 0; i < n; i += 400) {
    const batch = db.batch();
    for (let j = i; j < Math.min(n, i + 400); j++) {
      batch.set(db.collection("notifications").doc(), {type: "task", isRead: false, fake: true,
        delegateUid: `tas533-d${j}`, ...data});
    }
    await batch.commit();
  }
}

const count = async (db, org, taskId) => (await db.collection("notifications")
  .where("organizationId", "==", org).where("taskId", "==", taskId).get()).size;

test("onTaskDeleted: a task with no proofs loses its notifications, others stay", {skip: !live}, async () => {
  const {db} = init();
  const {onTaskDeleted} = require("../lib/task_proof_access");
  const taskRef = db.doc("organizations/tas533-o1/tasks/tas533-t1");
  await taskRef.set({title: "مهمة تجريبية", assignedTo: "all", fake: true});
  await seedNotifications(db, 3, {organizationId: "tas533-o1", taskId: "tas533-t1"});
  await seedNotifications(db, 2, {organizationId: "tas533-o1", taskId: "tas533-t2"});
  await seedNotifications(db, 2, {organizationId: "tas533-o2", taskId: "tas533-t1"});

  const snap = await taskRef.get();
  await taskRef.delete();
  const context = {params: {orgId: "tas533-o1", taskId: "tas533-t1"}};
  await onTaskDeleted.run(snap, context);
  assert.equal(await count(db, "tas533-o1", "tas533-t1"), 0, "this task's notifications are gone");
  assert.equal(await count(db, "tas533-o1", "tas533-t2"), 2, "another task in the same chain");
  assert.equal(await count(db, "tas533-o2", "tas533-t1"), 2, "another chain, same taskId");

  // A second run (retry / double event) is harmless.
  await onTaskDeleted.run(snap, context);
  assert.equal(await count(db, "tas533-o1", "tas533-t2"), 2);
  assert.equal(await count(db, "tas533-o2", "tas533-t1"), 2);
});

test("deleteTaskNotifications pages past 400 and is idempotent", {skip: !live}, async () => {
  const {db} = init();
  const {deleteTaskNotifications} = require("../lib/task_delete_cleanup");
  await seedNotifications(db, 901, {organizationId: "tas533-o3", taskId: "tas533-big"});
  await seedNotifications(db, 1, {organizationId: "tas533-o3", taskId: "tas533-keep"});
  assert.equal(await deleteTaskNotifications(db, "tas533-o3", "tas533-big"), 901);
  assert.equal(await count(db, "tas533-o3", "tas533-big"), 0);
  assert.equal(await deleteTaskNotifications(db, "tas533-o3", "tas533-big"), 0, "second run");
  assert.equal(await count(db, "tas533-o3", "tas533-keep"), 1);
  assert.equal(await deleteTaskNotifications(db, "", "tas533-keep"), 0, "no org: nothing");
});

test("a task with proofs: proofs docs, their files and the notifications all go", {skip: !live}, async () => {
  const {db} = init();
  const {deleteTaskNotifications, deleteTaskProofs} = require("../lib/task_delete_cleanup");
  const taskRef = db.doc("organizations/tas533-o4/tasks/tas533-t4");
  await taskRef.set({title: "مهمة بإثبات", fake: true});
  const p1 = "task_proof/tas533-c4/tas533-d1/proof_tas533-d1_a1.jpg";
  const p2 = "task_proof/tas533-c4/tas533-d2/proof_tas533-d2_b2.jpg";
  await taskRef.collection("proofs").doc("tas533-d1").set({imagePaths: [p1], fake: true});
  await taskRef.collection("proofs").doc("tas533-d2").set({imagePaths: [p2], fake: true});
  await seedNotifications(db, 2, {organizationId: "tas533-o4", taskId: "tas533-t4"});

  const deletedFiles = [];
  const bucket = {file: (path) => ({delete: async () => {
    if (path === p2) throw new Error("gone already");
    deletedFiles.push(path);
  }})};
  const warnings = [];
  await taskRef.delete();
  assert.equal(await deleteTaskNotifications(db, "tas533-o4", "tas533-t4"), 2);
  assert.equal(await deleteTaskProofs(taskRef, () => bucket, (msg) => warnings.push(msg)), 2);
  assert.deepEqual(deletedFiles, [p1], "p2 failed and was skipped");
  assert.equal((await taskRef.collection("proofs").get()).size, 0, "a failed file delete still drops the doc");
  assert.equal(await count(db, "tas533-o4", "tas533-t4"), 0);
  assert.deepEqual(warnings, ["proof file delete failed"]);
});
