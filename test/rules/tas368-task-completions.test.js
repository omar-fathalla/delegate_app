/**
 * TAS-368: a delegate marks a shared task («الكل») done for itself only, in
 * tasks/{taskId}/completions/{uid}. Never a colleague's doc, never cancelled,
 * proof first when the task needs one. Fake data only.
 *
 * npm run test:rules:tas368-completions
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, getDoc, getDocs, collection, updateDoc, serverTimestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas368-org";
const CO = "seed-fake-tas368-co";
const task = (id) => `organizations/${ORG}/tasks/${id}`;
const SHARED = ["all", "الكل", "all_marketing_promotion", "all_branch_marketing"];
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas368",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "users/hr"), {role: "hr", organizationUID: ORG, companyUID: CO, fake: true});
    const base = {title: "t", status: "pending", companyId: CO, createdBy: "hr", fake: true};
    await setDoc(doc(db, task("shared")), {...base, assignedTo: "all"});
    await setDoc(doc(db, task("shared-proof")), {...base, assignedTo: "all", proofRequired: true});
    await setDoc(doc(db, task("cancelled")), {...base, assignedTo: "all", status: "cancelled"});
    await setDoc(doc(db, task("own")), {...base, assignedTo: "del-1"});
    // TAS-497: one shared task per assignee value, a task assigned by
    // delegateId (TAS-28), and an old shared task a delegate sent.
    for (const v of SHARED) await setDoc(doc(db, task(`shared-${v}`)), {...base, assignedTo: v});
    await setDoc(doc(db, task("own-by-id")), {...base, assignedTo: "dlg-id-7"});
    await setDoc(doc(db, task("sent-shared")), {...base, assignedTo: "all", createdBy: "del-5"});
  });
});

after(async () => env && env.cleanup());

const asDel = (uid) => env.authenticatedContext(uid, {role: "delegate", orgId: ORG, companyId: CO, delegateId: uid})
  .firestore();
const done = (extra = {}) => ({status: "completed", completedAt: serverTimestamp(), updatedAt: serverTimestamp(), ...extra});
const comp = (db, t, uid) => doc(db, `${task(t)}/completions/${uid}`);

describe("task completions (TAS-368)", () => {
  test("a delegate marks a shared task done for itself", async () => {
    await assertSucceeds(setDoc(comp(asDel("del-1"), "shared", "del-1"), done({notes: "تم"})));
    await assertSucceeds(getDoc(comp(asDel("del-1"), "shared", "del-1")));
  });
  test("never a colleague's completion, and cannot read it", async () => {
    await assertFails(setDoc(comp(asDel("del-1"), "shared", "del-2"), done()));
    await assertFails(getDoc(comp(asDel("del-2"), "shared", "del-1")));
  });
  test("no cancelled, no extra fields, server times only", async () => {
    const db = asDel("del-3");
    await assertFails(setDoc(comp(db, "shared", "del-3"), {status: "cancelled", updatedAt: serverTimestamp()}));
    await assertFails(setDoc(comp(db, "shared", "del-3"), done({completedBy: "someone"})));
    await assertFails(setDoc(comp(db, "shared", "del-3"), {status: "completed", completedAt: new Date(), updatedAt: serverTimestamp()}));
    await assertSucceeds(setDoc(comp(db, "shared", "del-3"), {status: "inProgress", updatedAt: serverTimestamp()}));
  });
  test("cancelled task and an individual task: no completions", async () => {
    await assertFails(setDoc(comp(asDel("del-1"), "cancelled", "del-1"), done()));
    await assertFails(setDoc(comp(asDel("del-1"), "own", "del-1"), done()));
  });
  test("proofRequired: completed only after the delegate's own proof", async () => {
    const db = asDel("del-4");
    await assertFails(setDoc(comp(db, "shared-proof", "del-4"), done()));
    await assertSucceeds(setDoc(comp(db, "shared-proof", "del-4"), {status: "inProgress", updatedAt: serverTimestamp()}));
    await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(), `${task("shared-proof")}/proofs/del-4`),
      {uploadedBy: "del-4", companyUID: CO, taskId: "shared-proof", imagePaths: []}));
    await assertSucceeds(setDoc(comp(db, "shared-proof", "del-4"), done()));
  });
  test("another company's delegate cannot write", async () => {
    const other = env.authenticatedContext("del-x", {role: "delegate", orgId: ORG, companyId: "other-co", delegateId: "del-x"})
      .firestore();
    await assertFails(setDoc(comp(other, "shared", "del-x"), done()));
  });
  test("staff of the company list everyone's completions", async () => {
    const hr = env.authenticatedContext("hr").firestore();
    const snap = await assertSucceeds(getDocs(collection(hr, `${task("shared")}/completions`)));
    if (snap.size < 1) throw new Error("expected completions");
  });
  test("individual task: delegate moves its own task, but not to cancelled", async () => {
    const db = asDel("del-1");
    await assertSucceeds(updateDoc(doc(db, task("own")), {status: "inProgress"}));
    await assertFails(updateDoc(doc(db, task("own")), {status: "cancelled"}));
    await assertFails(updateDoc(doc(db, task("own")), {completedBy: "del-9"}));
  });
});

describe("shared task doc stays the sender's (TAS-497)", () => {
  const byClaim = () => env.authenticatedContext("auth-uid-7",
    {role: "delegate", orgId: ORG, companyId: CO, delegateId: "dlg-id-7"}).firestore();
  const byList = () => env.authenticatedContext("del-6",
    {role: "delegate", orgId: ORG, companyId: "other-co", companyIds: ["other-co", CO], delegateId: "del-6"}).firestore();
  test("no delegate moves status or notes on a shared task, any assignee value", async () => {
    for (const v of SHARED) {
      for (const db of [asDel("del-1"), byClaim(), byList()]) {
        await assertFails(updateDoc(doc(db, task(`shared-${v}`)), {status: "inProgress"}));
        await assertFails(updateDoc(doc(db, task(`shared-${v}`)), {status: "completed", completedBy: null}));
        await assertFails(updateDoc(doc(db, task(`shared-${v}`)), {notes: "x"}));
      }
    }
  });
  test("its own completion still works on every shared value", async () => {
    for (const v of SHARED) {
      await assertSucceeds(setDoc(comp(asDel("del-1"), `shared-${v}`, "del-1"), done()));
    }
  });
  test("individual task still moves by uid and by delegateId claim", async () => {
    await assertSucceeds(updateDoc(doc(asDel("del-1"), task("own")), {status: "completed", completedBy: null}));
    await assertSucceeds(updateDoc(doc(byClaim(), task("own-by-id")), {status: "inProgress", notes: "ok"}));
  });
  test("a delegate who sent an old shared task still moves it", async () => {
    await assertSucceeds(updateDoc(doc(asDel("del-5"), task("sent-shared")), {status: "inProgress"}));
    await assertFails(updateDoc(doc(asDel("del-5"), task("sent-shared")), {status: "cancelled"}));
  });
  test("staff still move the shared task", async () => {
    const hr = env.authenticatedContext("hr").firestore();
    await assertSucceeds(updateDoc(doc(hr, task("shared-all")), {status: "completed"}));
  });
});
