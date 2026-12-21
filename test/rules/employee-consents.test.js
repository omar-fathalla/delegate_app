/**
 * TAS-850: employee_consents (append-only consent records).
 * create: the signed-in delegate, own uid, server time, fixed fields.
 * read: owner, super admin, technical support. update/delete: nobody.
 * Emulator: npm run test:rules:employee-consents
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {collection, doc, getDoc, getDocs, query, where, orderBy, limit, addDoc, setDoc, updateDoc,
  deleteDoc, serverTimestamp} = require("firebase/firestore");

const PROJECT_ID = "demo-employee-consents";
const RECORD = (uid, extra = {}) => ({
  uid,
  event: "accept",
  consentVersion: "2026-12-v1",
  language: "ar",
  deviceId: "dev-1",
  box1: true,
  box2: true,
  box3: true,
  delegateId: "d1",
  companyId: "co1",
  createdAt: serverTimestamp(),
  ...extra,
});

describe("employee_consents rules", () => {
  let env;
  const as = (uid, claims) => env.authenticatedContext(uid, {
    firebase: {sign_in_provider: "custom"},
    ...claims,
  }).firestore();
  const delegate = () => as("dlg_a", {role: "delegate", orgId: "org1", companyId: "co1", delegateId: "d1"});
  const otherDelegate = () => as("dlg_b", {role: "delegate", orgId: "org1", companyId: "co1"});
  const otpPending = () => as("dlg_c", {role: "delegate", otp_required: true, otp_verified: false});
  const hr = () => as("hr1", {role: "hr", orgId: "org1", companyId: "co1"});
  const sup = () => as("sup1", {role: "supervisor", orgId: "org1", companyId: "co1"});
  const orgAdmin = () => as("oa1", {role: "organization-admin", orgId: "org1"});
  const sa = () => as("sa1", {role: "super-admin"});
  const ts = () => as("ts1", {role: "technical_support"});
  const noRole = () => as("free1", {});

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
    });
  });
  after(async () => env.cleanup());

  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "employee_consents/old_a"), {...RECORD("dlg_a"), createdAt: new Date("2026-12-01T10:00:00Z")});
      await setDoc(doc(db, "employee_consents/old_b"), {...RECORD("dlg_b"), createdAt: new Date("2026-12-01T10:00:00Z")});
    });
  });

  const latest = (db, uid) => getDocs(query(collection(db, "employee_consents"),
    where("uid", "==", uid), orderBy("createdAt", "desc"), limit(1)));

  test("the delegate creates their own record", async () => {
    await assertSucceeds(addDoc(collection(delegate(), "employee_consents"), RECORD("dlg_a")));
    await assertSucceeds(addDoc(collection(delegate(), "employee_consents"),
      RECORD("dlg_a", {event: "withdraw", box2: false, box3: false})));
  });

  test("create is refused for another uid, a non-delegate, an unfinished OTP or no role", async () => {
    await assertFails(addDoc(collection(delegate(), "employee_consents"), RECORD("dlg_b")));
    await assertFails(addDoc(collection(otpPending(), "employee_consents"), RECORD("dlg_c")));
    await assertFails(addDoc(collection(hr(), "employee_consents"), RECORD("hr1")));
    await assertFails(addDoc(collection(noRole(), "employee_consents"), RECORD("free1")));
  });

  test("create is refused without server time, with extra or missing fields, or a bad event", async () => {
    const db = delegate();
    await assertFails(addDoc(collection(db, "employee_consents"), RECORD("dlg_a", {createdAt: new Date()})));
    await assertFails(addDoc(collection(db, "employee_consents"), RECORD("dlg_a", {role: "admin"})));
    const missing = RECORD("dlg_a");
    delete missing.box3;
    await assertFails(addDoc(collection(db, "employee_consents"), missing));
    await assertFails(addDoc(collection(db, "employee_consents"), RECORD("dlg_a", {event: "deny"})));
    await assertFails(addDoc(collection(db, "employee_consents"), RECORD("dlg_a", {box2: "yes"})));
  });

  test("nobody updates or deletes a record", async () => {
    await assertFails(updateDoc(doc(delegate(), "employee_consents/old_a"), {box2: false}));
    await assertFails(deleteDoc(doc(delegate(), "employee_consents/old_a")));
    await assertFails(updateDoc(doc(sa(), "employee_consents/old_a"), {box2: false}));
    await assertFails(deleteDoc(doc(ts(), "employee_consents/old_a")));
  });

  test("read: the owner (latest-record query too), super admin and technical support", async () => {
    await assertSucceeds(getDoc(doc(delegate(), "employee_consents/old_a")));
    await assertSucceeds(latest(delegate(), "dlg_a"));
    await assertSucceeds(getDoc(doc(sa(), "employee_consents/old_a")));
    await assertSucceeds(getDoc(doc(ts(), "employee_consents/old_b")));
  });

  test("read is refused to other delegates, HR, supervisor and chain admin", async () => {
    await assertFails(getDoc(doc(otherDelegate(), "employee_consents/old_a")));
    await assertFails(latest(otherDelegate(), "dlg_a"));
    await assertFails(getDoc(doc(hr(), "employee_consents/old_a")));
    await assertFails(getDoc(doc(sup(), "employee_consents/old_a")));
    await assertFails(getDoc(doc(orgAdmin(), "employee_consents/old_a")));
  });
});
