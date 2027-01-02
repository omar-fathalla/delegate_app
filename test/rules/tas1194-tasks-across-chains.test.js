/**
 * TAS-1194: company staff work with their own company's tasks in every chain
 * (a «الشركات العامة» delegate's task lives in that delegate's chain).
 * Another company stays refused in every chain. Fake data only.
 *
 * Company cA is in chains oF (the supervisor's) and oG (the general
 * delegate's); company cB is in both too; chain oX has no cA.
 *
 * Run: npm run test:rules:tas1194-tasks-across-chains
 * Check the test can fail: TAS1194_RULES=<old rules file> npm run test:rules:tas1194-tasks-across-chains
 */
"use strict";
const {describe, test, before, after, beforeEach} = require("node:test");
const assert = require("node:assert/strict");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {
  doc, setDoc, getDoc, getDocs, updateDoc, deleteDoc, collection, collectionGroup, query, where,
  orderBy, limit, writeBatch, serverTimestamp,
} = require("firebase/firestore");

let env;
const RULES = readFileSync(process.env.TAS1194_RULES || resolve(__dirname, "../../firestore.rules"), "utf8");
const at = (n) => new Date(Date.UTC(2027, 0, 2, 10, n));
const task = (co, over = {}) => ({
  title: "مهمة تجريبية", description: "d", priority: "medium", status: "pending",
  assignedTo: "dG", assignedToName: "Fake", companyId: co, createdBy: "supA",
  createdByName: "Fake Sup", dueDate: at(59), createdAt: at(1), completedAt: null,
  completedBy: null, notes: null, fake: true, ...over,
});

before(async () => {
  const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080").split(":");
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas1194",
    firestore: {host, port: Number(port), rules: RULES},
  });
});
after(async () => { await env?.cleanup(); });

beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    const put = (p, d) => setDoc(doc(db, p), d);
    for (const o of ["oF", "oG", "oX", ...manyChains]) {
      await put(`organizations/${o}`, {name: `Fake ${o}`});
      await put(`organizations/${o}/companies/cB`, {name: "Fake cB"});
      if (o !== "oX") await put(`organizations/${o}/companies/cA`, {name: "Fake cA"});
    }
    await put("users/supA", {role: "admin", organizationUID: "oF", companyUID: "cA"});
    await put("users/supA2", {role: "supervisor", organizationUID: "oF", companyUID: "cA"});
    await put("users/hrA", {role: "hr", organizationUID: "oF", companyUID: "cA"});
    await put("users/supB", {role: "admin", organizationUID: "oF", companyUID: "cB"});
    await put("users/supNoCo", {role: "admin", organizationUID: "oF", companyUID: ""});
    await put("users/orgAdminF", {role: "organization-admin", organizationUID: "oF", companyUID: ""});
    await put("users/mkF", {role: "marketing", organizationUID: "oF", companyUID: "cA"});
    await put("organizations/oF/tasks/tF", task("cA", {assignedTo: "dF", createdAt: at(3)}));
    await put("organizations/oG/tasks/tG", task("cA", {createdAt: at(2)}));
    await put("organizations/oG/tasks/tB", task("cB", {createdBy: "supB"}));
    for (const o of ["oF", "oG"]) {
      await put(`organizations/${o}/tasks/tAll`,
        task("cA", {assignedTo: "all", chainIds: ["oF", "oG"], createdAt: at(4)}));
    }
    await put("organizations/oG/tasks/tAll/completions/dG", {status: "completed"});
    await put("organizations/oG/tasks/tG/proofs/dG", {uploadedBy: "dG", companyUID: "cA", taskId: "tG", imagePaths: []});
  });
});

const manyChains = Array.from({length: 15}, (_, i) => `oM${i}`);
const as = (uid, claims = {}) => env.authenticatedContext(uid, claims).firestore();
const delegate = (uid, org, co = "cA") => as(uid, {
  role: "delegate", delegateId: uid, delegateIds: [uid], orgId: org, companyId: co,
  orgIds: [org], companyIds: [co],
});
const companyTasks = (db, co, ...more) =>
  query(collectionGroup(db, "tasks"), where("companyId", "==", co), ...more, orderBy("createdAt", "desc"), limit(20));

describe("own company, another chain", () => {
  test("one list of every chain, with and without a status", async () => {
    for (const uid of ["supA", "supA2", "hrA"]) {
      const snap = await assertSucceeds(getDocs(companyTasks(as(uid), "cA")));
      assert.deepEqual(snap.docs.map((d) => d.id), ["tAll", "tAll", "tF", "tG"]);
    }
    await assertSucceeds(getDocs(companyTasks(as("supA"), "cA", where("status", "==", "pending"))));
  });
  test("create, read, edit, complete and delete", async () => {
    const db = as("supA");
    const ref = doc(db, "organizations/oG/tasks/new");
    await assertSucceeds(setDoc(ref, task("cA")));
    await assertSucceeds(getDoc(ref));
    await assertSucceeds(updateDoc(ref, {title: "اتعدلت", editedAt: serverTimestamp()}));
    await assertSucceeds(updateDoc(ref, {status: "completed", completedAt: serverTimestamp()}));
    await assertSucceeds(deleteDoc(ref));
  });
  test("a new task needs the company in that chain", () =>
    assertFails(setDoc(doc(as("supA"), "organizations/oX/tasks/new"), task("cA"))));
  test("15 copies in one batch", async () => {
    const db = as("supA");
    const batch = writeBatch(db);
    for (const o of manyChains) {
      batch.set(doc(db, `organizations/${o}/tasks/same`), task("cA", {assignedTo: "all", chainIds: manyChains}));
    }
    await assertSucceeds(batch.commit());
  });
  test("the copies are edited and deleted together", async () => {
    const db = as("supA");
    const refs = ["oF", "oG"].map((o) => doc(db, `organizations/${o}/tasks/tAll`));
    const edit = writeBatch(db);
    refs.forEach((r) => edit.update(r, {title: "اتعدلت", chainIds: ["oF", "oG"]}));
    await assertSucceeds(edit.commit());
    const del = writeBatch(db);
    refs.forEach((r) => del.delete(r));
    await assertSucceeds(del.commit());
  });
  test("completions and proofs", async () => {
    await assertSucceeds(getDocs(collection(as("supA"), "organizations/oG/tasks/tAll/completions")));
    await assertSucceeds(getDocs(collection(as("supA"), "organizations/oG/tasks/tG/proofs")));
  });
  test("a colleague is not the sender: status yes; content, chains and delete no", async () => {
    const ref = doc(as("supA2"), "organizations/oG/tasks/tAll");
    await assertSucceeds(updateDoc(ref, {status: "inProgress"}));
    await assertFails(updateDoc(ref, {title: "x"}));
    await assertFails(updateDoc(ref, {chainIds: ["oG"]}));
    await assertFails(deleteDoc(ref));
  });
});

describe("another company stays refused in every chain", () => {
  test("lists", async () => {
    await assertFails(getDocs(companyTasks(as("supB"), "cA")));
    await assertFails(getDocs(query(collectionGroup(as("supB"), "tasks"))));
    await assertFails(getDocs(companyTasks(as("supNoCo"), "")));
  });
  test("read, create, edit, delete, completions, proofs", async () => {
    const db = as("supB");
    for (const o of ["oF", "oG"]) {
      const ref = doc(db, `organizations/${o}/tasks/tAll`);
      await assertFails(getDoc(ref));
      await assertFails(updateDoc(ref, {status: "completed"}));
      await assertFails(updateDoc(ref, {companyId: "cB"}));
      await assertFails(deleteDoc(ref));
      await assertFails(setDoc(doc(db, `organizations/${o}/tasks/new`), task("cA", {createdBy: "supB"})));
    }
    await assertFails(getDocs(collection(db, "organizations/oG/tasks/tAll/completions")));
    await assertFails(getDocs(collection(db, "organizations/oG/tasks/tG/proofs")));
  });
});

describe("who did not change", () => {
  test("chain-level staff stay in their own chain", async () => {
    for (const uid of ["orgAdminF", "mkF"]) {
      await assertSucceeds(getDoc(doc(as(uid), "organizations/oF/tasks/tF")));
      await assertFails(getDoc(doc(as(uid), "organizations/oG/tasks/tG")));
      await assertFails(getDocs(companyTasks(as(uid), "cA")));
      await assertFails(setDoc(doc(as(uid), "organizations/oG/tasks/new"), task("cA", {createdBy: uid})));
    }
  });
  test("store versions: own-chain list, old task, create, edit, delete", async () => {
    const db = as("supA");
    await assertSucceeds(getDocs(query(collection(db, "organizations/oF/tasks"),
      where("companyId", "==", "cA"), orderBy("createdAt", "desc"), limit(20))));
    await assertSucceeds(updateDoc(doc(db, "organizations/oF/tasks/tF"), {status: "inProgress"}));
    await assertSucceeds(setDoc(doc(db, "organizations/oF/tasks/old"), task("cA", {assignedTo: "all"})));
    await assertSucceeds(deleteDoc(doc(db, "organizations/oF/tasks/tF")));
  });
  test("the general delegate reads and completes the task of its chain only", async () => {
    const db = delegate("dG", "oG");
    await assertSucceeds(getDoc(doc(db, "organizations/oG/tasks/tG")));
    await assertSucceeds(updateDoc(doc(db, "organizations/oG/tasks/tG"),
      {status: "completed", completedAt: serverTimestamp(), completedBy: null}));
    await assertSucceeds(setDoc(doc(db, "organizations/oG/tasks/tAll/completions/dG"),
      {status: "completed", completedAt: serverTimestamp(), updatedAt: serverTimestamp()}));
    await assertFails(getDoc(doc(db, "organizations/oF/tasks/tF")));
    await assertFails(getDocs(companyTasks(db, "cA")));
  });
  test("own completion in another chain is an empty answer, not a refusal", () =>
    assertSucceeds(getDoc(doc(delegate("dG", "oG"), "organizations/oF/tasks/tAll/completions/dG"))));
});
