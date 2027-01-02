/**
 * Emulator test (TAS-1194): a task stored once a chain tells each delegate
 * once, also one who works in two of its chains, whichever copy is handled
 * first; and every recipient may open its photo. Fake data only.
 *
 *   npm run test:rules:tas1194-task-notify
 */
const {getApps, initializeApp} = require("firebase-admin/app");
const {getFirestore} = require("firebase-admin/firestore");
const test = require("node:test");
const assert = require("node:assert/strict");
const live = !!process.env.FIRESTORE_EMULATOR_HOST;

const CO = "tas1194-co";
const F = "tas1194-oF";
const G = "tas1194-oG";

function init() {
  if (!getApps().length) initializeApp({projectId: process.env.GCLOUD_PROJECT || "demo-tas1194-fn"});
  return getFirestore();
}

async function seedDelegates(db) {
  const put = (org, id, over = {}) => db.doc(`organizations/${org}/companies/${CO}/delegates/${id}`).set({
    uid: id, role: "delegate", organizationUID: org, companyUID: CO, status: "active", fake: true, ...over,
  });
  await Promise.all([
    put(F, "own"), put(F, "both"), put(G, "both"), put(G, "general"),
    // Sent to chain F, not approved yet: told by the chain that works.
    put(F, "waiting", {status: "pending", statusReason: "create"}), put(G, "waiting"),
  ]);
}

const taskData = (over = {}) => ({
  title: "مهمة تجريبية", assignedTo: "all", companyId: CO, createdBy: "sup", createdByName: "Fake Sup", fake: true, ...over,
});

async function create(db, orgs, taskId, data) {
  const {onTaskCreated} = require("../lib/task_notify");
  await Promise.all(orgs.map((o) => db.doc(`organizations/${o}/tasks/${taskId}`).set(data)));
  for (const organizationId of orgs) {
    const snap = await db.doc(`organizations/${organizationId}/tasks/${taskId}`).get();
    await onTaskCreated.run(snap, {params: {organizationId, taskId}});
  }
}

const told = async (db, taskId) => (await db.collection("notifications").where("taskId", "==", taskId).get())
  .docs.map((d) => `${d.get("delegateUid")}@${d.get("organizationId")}`).sort();

for (const order of [[F, G], [G, F]]) {
  test(`«الكل» in two chains: one notification a person (${order.join(" then ")})`, {skip: !live}, async () => {
    const db = init();
    await seedDelegates(db);
    const taskId = `tas1194-all-${order[0]}`;
    await create(db, order, taskId, taskData({chainIds: [F, G]}));
    assert.deepEqual(await told(db, taskId), [`both@${F}`, `general@${G}`, `own@${F}`, `waiting@${G}`]);
  });
}

test("a task for one general delegate, in that delegate's chain", {skip: !live}, async () => {
  const db = init();
  await seedDelegates(db);
  await create(db, [G], "tas1194-one", taskData({assignedTo: "general"}));
  assert.deepEqual(await told(db, "tas1194-one"), [`general@${G}`]);
});

test("a task with no chainIds (store versions) works as before", {skip: !live}, async () => {
  const db = init();
  await seedDelegates(db);
  await create(db, [F], "tas1194-old", taskData());
  assert.deepEqual(await told(db, "tas1194-old"), [`both@${F}`, `own@${F}`]);
});

test("the photo grant names the readers of every copy, on create and after an edit", {skip: !live}, async () => {
  const db = init();
  await seedDelegates(db);
  const {onTaskUpdated} = require("../lib/task_notify");
  const path = (n) => `task_images/${CO}/sup/task_sup_${n}.jpg`;
  const readers = async (n) => ((await db.doc(`task_image_grants/task_sup_${n}.jpg`).get()).get("readerUids") || []).sort();
  const everyone = ["both", "general", "own", "sup", "waiting"];
  await create(db, [F, G], "tas1194-img",
    taskData({chainIds: [F, G], imagePath: path(1), imagePaths: [path(1)]}));
  assert.deepEqual(await readers(1), everyone);

  const before = {};
  for (const o of [F, G]) before[o] = await db.doc(`organizations/${o}/tasks/tas1194-img`).get();
  for (const o of [F, G]) {
    await before[o].ref.update({imagePath: path(2), imagePaths: [path(2)]});
  }
  for (const organizationId of [F, G]) {
    await onTaskUpdated.run({before: before[organizationId], after: await before[organizationId].ref.get()},
      {params: {organizationId, taskId: "tas1194-img"}});
  }
  assert.deepEqual(await readers(2), everyone);
  assert.deepEqual(await readers(1), [], "the replaced photo's grant is gone");
});
