/**
 * TAS-527: documents how the task read rule answers for a task that does not
 * exist. The rule reads `resource.data`, so a deleted task is DENIED (not an
 * empty snapshot) for a delegate and for staff. The app turns that denial
 * into «the task is gone» only when a Firebase user is signed in.
 * Fake data only.
 *
 * npm run test:rules:tas527
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, getDoc, deleteDoc} = require("firebase/firestore");

const ORG = "seed-fake-tas527-org";
const CO = "seed-fake-tas527-co";
const task = (id) => `organizations/${ORG}/tasks/${id}`;
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas527",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "users/hr"), {role: "hr", organizationUID: ORG, companyUID: CO, fake: true});
    await setDoc(doc(db, task("live")), {title: "t", status: "pending", companyId: CO, createdBy: "hr",
      assignedTo: "del-1", fake: true});
  });
});

after(async () => env && env.cleanup());

const asDel = () => env.authenticatedContext("del-1", {role: "delegate", orgId: ORG, companyId: CO, delegateId: "del-1"})
  .firestore();
const asHr = () => env.authenticatedContext("hr").firestore();

describe("deleted task read (TAS-527)", () => {
  test("an existing task is readable by its delegate and by staff", async () => {
    await assertSucceeds(getDoc(doc(asDel(), task("live"))));
    await assertSucceeds(getDoc(doc(asHr(), task("live"))));
  });
  test("a task that never existed: denied, not an empty snapshot", async () => {
    await assertFails(getDoc(doc(asDel(), task("never"))));
    await assertFails(getDoc(doc(asHr(), task("never"))));
  });
  test("after the task is deleted: denied for the delegate and for staff", async () => {
    await env.withSecurityRulesDisabled((ctx) => deleteDoc(doc(ctx.firestore(), task("live"))));
    await assertFails(getDoc(doc(asDel(), task("live"))));
    await assertFails(getDoc(doc(asHr(), task("live"))));
  });
  test("signed out: denied as well (the app keeps retry for this case)", async () => {
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), task("never"))));
  });
});
