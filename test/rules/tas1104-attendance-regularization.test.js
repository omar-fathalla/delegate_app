/**
 * TAS-1104: attendance correction requests are written by the server only.
 * The delegate reads its own requests; the company's staff read the
 * company's; another company's staff and other delegates read nothing.
 * The lock is never readable or writable from a client, and a
 * `regularization` adjustment log cannot be created, changed or deleted by
 * a client (like `manual_entry`).
 *
 * Run: npm run test:rules:tas1104
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc, getDoc, getDocs, updateDoc, deleteDoc, collection, query, where} =
  require("firebase/firestore");

const FS_RULES = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
const raw = process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8080";
const [host, port] = raw.split(":");

const DEL = {role: "delegate", orgId: "o1", companyId: "c1", delegateId: "d1", delegateIds: ["d1"],
  firebase: {sign_in_provider: "custom"}};
const REQ = {companyUID: "c1", organizationUID: "o1", delegateUID: "d1", status: "pending", day: "2026-12-20",
  reason: "نسيت"};

describe("TAS-1104 attendance_regularization_requests rules", () => {
  let env;
  const as = (uid, claims) => env.authenticatedContext(uid, claims).firestore();
  const d1 = () => as("d1", DEL);
  const d2 = () => as("d2", {...DEL, delegateId: "d2", delegateIds: ["d2"]});
  const hr = () => as("hr1", {role: "hr"});
  const acc = () => as("acc1", {role: "accountant"});
  const hrOther = () => as("hr9", {role: "hr"});

  before(async () => {
    env = await initializeTestEnvironment({projectId: "demo-tas1104", firestore: {host, port: Number(port),
      rules: FS_RULES}});
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "users/hr1"), {role: "hr", companyUID: "c1", organizationUID: "o1"});
      await setDoc(doc(db, "users/acc1"), {role: "accountant", companyUID: "c1", organizationUID: "o1"});
      await setDoc(doc(db, "users/hr9"), {role: "hr", companyUID: "c9", organizationUID: "o1"});
      const del = {role: "delegate", organizationUID: "o1", companyUID: "c1", status: "active"};
      await setDoc(doc(db, "organizations/o1/companies/c1/delegates/d1"), {...del, uid: "d1"});
      await setDoc(doc(db, "organizations/o1/companies/c1/delegates/d2"), {...del, uid: "d2"});
      await setDoc(doc(db, "attendance_regularization_requests/r1"), REQ);
      await setDoc(doc(db, "attendance_regularization_requests/r2"), {...REQ, delegateUID: "d2"});
      await setDoc(doc(db, "attendance_regularization_locks/c1_d1_2026-12-20"), {requestId: "r1"});
      await setDoc(doc(db, "attendance_adjustment_logs/a1"), {type: "regularization", companyUID: "c1"});
    });
  });
  after(async () => env && env.cleanup());

  test("delegate reads its own request and lists its own, not another's", async () => {
    await assertSucceeds(getDoc(doc(d1(), "attendance_regularization_requests/r1")));
    await assertFails(getDoc(doc(d1(), "attendance_regularization_requests/r2")));
    await assertSucceeds(getDocs(query(collection(d1(), "attendance_regularization_requests"),
      where("companyUID", "==", "c1"), where("delegateUID", "==", "d1"))));
    await assertFails(getDocs(query(collection(d1(), "attendance_regularization_requests"),
      where("companyUID", "==", "c1"))));
    await assertFails(getDoc(doc(d2(), "attendance_regularization_requests/r1")));
  });

  test("company staff list the company's pending requests; other company cannot", async () => {
    const pending = (db) => query(collection(db, "attendance_regularization_requests"),
      where("companyUID", "==", "c1"), where("status", "==", "pending"));
    await assertSucceeds(getDocs(pending(hr())));
    await assertSucceeds(getDocs(pending(acc())));
    await assertFails(getDocs(pending(hrOther())));
    await assertFails(getDoc(doc(hrOther(), "attendance_regularization_requests/r1")));
  });

  test("no client writes on requests or locks", async () => {
    for (const db of [d1(), hr()]) {
      await assertFails(setDoc(doc(db, "attendance_regularization_requests/new"), REQ));
      await assertFails(updateDoc(doc(db, "attendance_regularization_requests/r1"), {status: "approved"}));
      await assertFails(deleteDoc(doc(db, "attendance_regularization_requests/r1")));
      await assertFails(getDoc(doc(db, "attendance_regularization_locks/c1_d1_2026-12-20")));
      await assertFails(setDoc(doc(db, "attendance_regularization_locks/x"), {requestId: "r9"}));
      await assertFails(deleteDoc(doc(db, "attendance_regularization_locks/c1_d1_2026-12-20")));
    }
  });

  test("regularization adjustment logs are server-only; other logs keep HR writes", async () => {
    await assertSucceeds(getDoc(doc(hr(), "attendance_adjustment_logs/a1")));
    await assertFails(setDoc(doc(hr(), "attendance_adjustment_logs/a2"), {type: "regularization",
      companyUID: "c1"}));
    await assertFails(updateDoc(doc(hr(), "attendance_adjustment_logs/a1"), {reason: "x"}));
    await assertFails(deleteDoc(doc(hr(), "attendance_adjustment_logs/a1")));
    await assertSucceeds(setDoc(doc(hr(), "attendance_adjustment_logs/a3"), {companyUID: "c1", reason: "edit"}));
    await assertFails(updateDoc(doc(hr(), "attendance_adjustment_logs/a3"), {type: "regularization"}));
  });
});
