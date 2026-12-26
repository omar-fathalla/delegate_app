/**
 * A delegate assigned a task by id in a chain other than the users doc's
 * organizationUID could not save its proof (prod 2026-12-21: «تعذّر رفع
 * الصورة» on the task details screen; the photo uploaded, proofs/{uid} was
 * refused). proofAssignedOk took the `assigned == auth.uid` branch, which
 * checks only the users doc chain (proofStaffCoOk), so the delegate-path
 * check (proofDelegateIn && ownsDelegateId) was never reached.
 *
 * Fake data only. Delegate dM (users doc role delegate, organizationUID o0,
 * companyUID c0) works for company c0 in chains o0 and o5 with one id.
 * Colleague dB is in o5/c0. Chain o7 is not in dM's membership.
 *
 * Run: npm run test:rules:task-proof-chain
 * Check the test can fail: TASK_PROOF_RULES=<old rules file> npm run test:rules:task-proof-chain
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {
  initializeTestEnvironment, assertSucceeds, assertFails,
} = require("./_rules_testing");
const {doc, setDoc} = require("firebase/firestore");

const FS_RULES = readFileSync(
  process.env.TASK_PROOF_RULES || resolve(__dirname, "../../firestore.rules"), "utf8");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const CLAIMS = {
  firebase: {sign_in_provider: "custom"}, role: "delegate",
  delegateId: "dM", delegateIds: ["dM"], orgId: "o0", companyId: "c0",
  orgIds: ["o0", "o5"], companyIds: ["c0"],
};

const proof = (taskId, over = {}) => ({
  uploadedBy: "dM", companyUID: "c0", taskId,
  imagePaths: ["task_proof/c0/dM/proof_dM_1797864046065.jpg"], ...over,
});

describe("task proof: delegate assigned by id in a non-primary chain", () => {
  let env;
  const fs = () => env.authenticatedContext("dM", CLAIMS).firestore();

  before(async () => {
    const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
    env = await initializeTestEnvironment({
      projectId: process.env.GCLOUD_PROJECT || "demo-task-proof-chain",
      firestore: {host: fsHost.host, port: fsHost.port, rules: FS_RULES},
    });
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const put = (p, d) => setDoc(doc(db, p), d);
      for (const o of ["o0", "o5", "o7"]) {
        await put(`organizations/${o}`, {name: `Fake Chain ${o}`});
        await put(`organizations/${o}/companies/c0`, {name: "Fake Co c0"});
      }
      await put("users/dM", {role: "delegate", organizationUID: "o0", companyUID: "c0", status: "active"});
      await put("delegate_memberships/dM", {delegateIds: ["dM"], orgIds: ["o0", "o5"], companyIds: ["c0"]});
      for (const o of ["o0", "o5"]) {
        await put(`organizations/${o}/companies/c0/delegates/dM`,
          {uid: "dM", role: "delegate", organizationUID: o, companyUID: "c0", status: "active"});
      }
      await put("organizations/o5/companies/c0/delegates/dB",
        {uid: "dB", role: "delegate", organizationUID: "o5", companyUID: "c0", status: "active"});
      const task = (o, id, assignedTo, over = {}) => put(`organizations/${o}/tasks/${id}`, {
        title: "Fake task", companyId: "c0", assignedTo, status: "pending",
        proofRequired: true, createdBy: "sup-fake", ...over,
      });
      await task("o0", "t-home", "dM");
      await task("o5", "t-other", "dM");
      await task("o5", "t-colleague", "dB");
      await task("o5", "t-cancelled", "dM", {status: "cancelled"});
      await task("o7", "t-outside", "dM");
    });
  });

  after(async () => { await env?.cleanup(); });

  test("own task in the users-doc chain (unchanged)", () =>
    assertSucceeds(setDoc(doc(fs(), "organizations/o0/tasks/t-home/proofs/dM"), proof("t-home"))));
  test("own task in another chain of the membership (the prod case)", () =>
    assertSucceeds(setDoc(doc(fs(), "organizations/o5/tasks/t-other/proofs/dM"), proof("t-other"))));
  test("a colleague's task stays denied", () =>
    assertFails(setDoc(doc(fs(), "organizations/o5/tasks/t-colleague/proofs/dM"), proof("t-colleague"))));
  test("a cancelled task stays denied", () =>
    assertFails(setDoc(doc(fs(), "organizations/o5/tasks/t-cancelled/proofs/dM"), proof("t-cancelled"))));
  test("a chain outside the membership stays denied", () =>
    assertFails(setDoc(doc(fs(), "organizations/o7/tasks/t-outside/proofs/dM"), proof("t-outside"))));
  test("paths under another uid stay denied", () =>
    assertFails(setDoc(doc(fs(), "organizations/o5/tasks/t-other/proofs/dM"),
      proof("t-other", {imagePaths: ["task_proof/c0/dB/proof_dB_1.jpg"]}))));
});
