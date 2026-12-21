/**
 * TAS-719: fitDelegateClaims (functions/src/delegate_login_logic.ts) drops
 * orgIds, then companyIds, then delegateIds (the whole key) until the claims
 * fit Firebase's 1000-byte cap. On prod 8 delegates (1 Dec backup) lost all
 * three lists and kept phones. TAS-674 added the delegate_memberships
 * fallback to delegateInOrg / delegateInCompany only, so own-id helpers
 * (ownsDelegateId / delegateOwns), tasks, completions, proofs,
 * photo_permissions, notifications and penalties still read the token lists
 * only and refused the delegate in a non-primary chain, where the app writes
 * the delegate doc id of that company (widget.delegate.uid / delegate.uid).
 *
 * Fake data only. Delegate dA: primary o0/c0 (doc dA), second chain o5/c5
 * where its delegate doc id is dA5. delegate_memberships/dA lists both.
 * Tokens:
 *   TRUNC       uid dA, role delegate, delegateId dA, orgId o0, companyId c0,
 *               phones; NO orgIds / companyIds / delegateIds (dropped).
 *   TRUNC_OTP   TRUNC with otp_required and otp_verified=false.
 *   FULL        uid dF, full claims (delegateIds/orgIds/companyIds present).
 *               Its delegate_memberships doc is poisoned with the colleague
 *               id: any allow on the colleague would prove a membership get.
 *   ADMIN       company admin of c9 (users doc, no claims). Its
 *               delegate_memberships/{uid} doc is poisoned the same way.
 *   SUPER       super admin (users doc, no claims).
 * Colleague dB is a delegate of o5/c5.
 *
 * Run: npm run test:rules:tas719
 * Check the tests can fail: TAS719_RULES=<old rules file> npm run test:rules:tas719
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {
  initializeTestEnvironment, assertSucceeds, assertFails, assertDeniedByRule,
} = require("./_rules_testing");
const {
  doc, setDoc, getDoc, updateDoc, deleteDoc, collection, collectionGroup, query, where,
  and, or, orderBy, getDocs, serverTimestamp, Timestamp,
} = require("firebase/firestore");

const FS_RULES = readFileSync(
  process.env.TAS719_RULES || resolve(__dirname, "../../firestore.rules"), "utf8");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const CUSTOM = {firebase: {sign_in_provider: "custom"}};
const PHONE = "01500000719";
const TRUNC = {...CUSTOM, role: "delegate", delegateId: "dA", orgId: "o0", companyId: "c0", phones: [PHONE]};
const TOKENS = {
  TRUNC: {uid: "dA", claims: TRUNC},
  TRUNC_OTP: {uid: "dA", claims: {...TRUNC, otp_required: true, otp_verified: false}},
  FULL: {uid: "dF", claims: {
    ...CUSTOM, role: "delegate", delegateId: "dF", delegateIds: ["dF"],
    orgId: "o5", companyId: "c5", orgIds: ["o5"], companyIds: ["c5"],
  }},
  // A delegate token with no orgId claim (buildCustomClaims sets it only
  // when the primary profile has one).
  NOORG: {uid: "dN", claims: {...CUSTOM, role: "delegate", delegateId: "dN", delegateIds: ["dN"], companyId: "c9"}},
  ADMIN: {uid: "admin-c9-tas719", claims: {}},
  SUPER: {uid: "super-tas719", claims: {}},
};

const now = () => Timestamp.fromMillis(Date.now());
const later = () => Timestamp.fromMillis(Date.now() + 24 * 3600 * 1000);

// App check-in payload (attendance_remote_data_source.dart), other chain id.
function checkIn(id, over = {}) {
  return {
    delegateId: id, userId: id, companyId: "c5", organizationId: "o5",
    timestamp: serverTimestamp(), type: "check_in",
    location: {latitude: 30.1, longitude: 31.2}, deviceInfo: "fake-tas719",
    branchName: "Fake Branch TAS-719", delegateName: "Fake Delegate TAS-719",
    ...over,
  };
}

// delegate_leaves_and_requests_screen.dart leave doc (other chain id).
function leave(id, over = {}) {
  return {
    delegateUid: id, delegateName: "Fake Delegate TAS-719", delegatePhone: PHONE,
    companyUID: "c5", organizationUID: "o5", type: "annual", isHourly: false,
    status: "pending", startDate: now(), endDate: later(), createdAt: serverTimestamp(),
    ...over,
  };
}

describe("TAS-719: delegate whose claim lists were dropped (non-primary chain)", () => {
  let env;
  const fs = (who) => env.authenticatedContext(TOKENS[who].uid, TOKENS[who].claims).firestore();

  before(async () => {
    const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
    env = await initializeTestEnvironment({
      projectId: process.env.GCLOUD_PROJECT || "demo-tas719",
      firestore: {host: fsHost.host, port: fsHost.port, rules: FS_RULES},
    });
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const put = (p, d) => setDoc(doc(db, p), d);
      for (const [o, c] of [["o0", "c0"], ["o5", "c5"], ["o7", "c7"], ["o9", "c9"]]) {
        await put(`organizations/${o}`, {name: `Fake Chain ${o}`});
        await put(`organizations/${o}/companies/${c}`, {name: `Fake Co ${c}`});
      }
      const del = (o, c, id, over = {}) => put(`organizations/${o}/companies/${c}/delegates/${id}`, {
        uid: id, role: "delegate", organizationUID: o, companyUID: c, status: "active", ...over,
      });
      await del("o0", "c0", "dA", {phoneNumber: PHONE});
      await del("o5", "c5", "dA5", {phoneNumber: PHONE});
      await del("o5", "c5", "dB", {phoneNumber: "01500000720"});
      await del("o5", "c5", "dF", {phoneNumber: "01500000721"});
      await del("o7", "c7", "dA7", {phoneNumber: PHONE});
      await put("delegate_memberships/dA", {delegateIds: ["dA", "dA5"], orgIds: ["o0", "o5"], companyIds: ["c0", "c5"]});
      // Poisoned: a get on these would wrongly allow the colleague dB.
      await put("delegate_memberships/dF", {delegateIds: ["dF", "dB"], orgIds: ["o5"], companyIds: ["c5"]});
      await put(`delegate_memberships/${TOKENS.ADMIN.uid}`, {delegateIds: ["dB"], orgIds: ["o5"], companyIds: ["c5"]});
      await put(`users/${TOKENS.ADMIN.uid}`, {role: "company-admin", organizationUID: "o9", companyUID: "c9", fake: true});
      await put(`users/${TOKENS.SUPER.uid}`, {role: "super-admin", fake: true});
      await put("users/dB", {role: "delegate", organizationUID: "o5", companyUID: "c5", fake: true});

      // Tasks in the second chain (home_screen.dart query shape).
      const task = (id, over) => put(`organizations/o5/tasks/${id}`, {
        title: "Fake task TAS-719", companyId: "c5", createdBy: "admin-c5-tas719",
        status: "pending", createdAt: Timestamp.fromMillis(Date.now() - 1000), ...over,
      });
      await task("t-all", {assignedTo: "all"});
      await task("t-mine", {assignedTo: "dA5"});
      await task("t-colleague", {assignedTo: "dB"});
      await put("organizations/o7/tasks/t-o7", {
        title: "Fake task TAS-719", companyId: "c7", createdBy: "x", assignedTo: "all",
        status: "pending", createdAt: Timestamp.fromMillis(Date.now() - 1000),
      });

      await put("leave_requests/lv-dA5", leave("dA5", {createdAt: now()}));
      await put("leave_requests/lv-dA5-del", leave("dA5", {createdAt: now()}));
      await put("leave_requests/lv-dB", leave("dB", {createdAt: now()}));

      await put("notifications/n-dA5", {delegateUid: "dA5", companyUID: "c5", title: "Fake", isRead: false});
      await put("notifications/n-user-dA5", {userId: "dA5", companyUID: "c5", title: "Fake", isRead: false});
      await put("notifications/n-all", {delegateUid: "all", companyUID: "c5", title: "Fake", isRead: false});
      await put("notifications/n-dB", {delegateUid: "dB", companyUID: "c5", title: "Fake", isRead: false});

      await put("penalties/p-dA5", {targetDelegateId: "dA5", companyId: "c5", companyUID: "c5",
        organizationId: "o5", status: "active", amount: 10});
      await put("penalties/p-dB", {targetDelegateId: "dB", companyId: "c5", companyUID: "c5",
        organizationId: "o5", status: "active", amount: 10});

      await put("organizations/o5/companies/c5/photo_permissions/pp-1",
        {companyUID: "c5", organizationUID: "o5", delegateUid: "dA5", status: "pending"});
      // Old doc with no organizationUID: still readable by company.
      await put("organizations/o5/companies/c5/photo_permissions/pp-2",
        {companyUID: "c5", delegateUid: "dA5", status: "pending"});

      await put("fcm_tokens/dB", {token: "fake-tas719-dB"});
    });
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  describe("own-id helpers (ownsDelegateId / delegateOwns)", () => {
    // TAS-757: nobody writes their own attendance from a client any more
    // (delegateCheckIn / delegateCheckOut only), whatever id it names.
    test("attendance: a direct check-in in o5/c5, even with the second-chain id, is a rule deny (TAS-757)", () =>
      assertDeniedByRule(setDoc(doc(fs("TRUNC"), "attendance_logs/in-dA5"), checkIn("dA5"))));
    test("attendance: a check-in as the colleague is a rule deny", () =>
      assertDeniedByRule(setDoc(doc(fs("TRUNC"), "attendance_logs/in-dB"), checkIn("dB"))));
    test("leave: create with the second-chain id", () =>
      assertSucceeds(setDoc(doc(fs("TRUNC"), "leave_requests/lv-new"), leave("dA5"))));
    test("leave: read own (get and the app's list)", async () => {
      await assertSucceeds(getDoc(doc(fs("TRUNC"), "leave_requests/lv-dA5")));
      await assertSucceeds(getDocs(query(collection(fs("TRUNC"), "leave_requests"),
        where("delegateUid", "==", "dA5"))));
    });
    test("leave: delete own pending", () =>
      assertSucceeds(deleteDoc(doc(fs("TRUNC"), "leave_requests/lv-dA5-del"))));
    test("leave: the colleague's is a rule deny (create / read / delete)", async () => {
      await assertDeniedByRule(setDoc(doc(fs("TRUNC"), "leave_requests/lv-new-dB"), leave("dB")));
      await assertDeniedByRule(getDoc(doc(fs("TRUNC"), "leave_requests/lv-dB")));
      await assertDeniedByRule(deleteDoc(doc(fs("TRUNC"), "leave_requests/lv-dB")));
    });
    test("fcm_tokens: own second-chain id, and its devices", async () => {
      await assertSucceeds(setDoc(doc(fs("TRUNC"), "fcm_tokens/dA5"), {token: "fake-tas719", updatedAt: serverTimestamp()}));
      await assertSucceeds(setDoc(doc(fs("TRUNC"), "fcm_tokens/dA5/devices/dev1"),
        {token: "fake-tas719", platform: "android", updatedAt: serverTimestamp()}));
    });
    test("fcm_tokens: the colleague's is a rule deny", () =>
      assertDeniedByRule(setDoc(doc(fs("TRUNC"), "fcm_tokens/dB"), {token: "x"})));
    test("delegate doc in the second chain: own get (phones), colleague denied", async () => {
      await assertSucceeds(getDoc(doc(fs("TRUNC"), "organizations/o5/companies/c5/delegates/dA5")));
      await assertDeniedByRule(getDoc(doc(fs("TRUNC"), "organizations/o5/companies/c5/delegates/dB")));
    });
    test("OTP pending: the fallback does not skip OTP", async () => {
      await assertFails(setDoc(doc(fs("TRUNC_OTP"), "attendance_logs/otp"), checkIn("dA5")));
      await assertFails(getDoc(doc(fs("TRUNC_OTP"), "leave_requests/lv-dA5")));
    });
  });

  describe("tasks in the second company", () => {
    test("get a shared task and an own task (second-chain id)", async () => {
      await assertSucceeds(getDoc(doc(fs("TRUNC"), "organizations/o5/tasks/t-all")));
      await assertSucceeds(getDoc(doc(fs("TRUNC"), "organizations/o5/tasks/t-mine")));
    });
    test("the app's home-screen list (companyId == + OR on assignedTo)", () =>
      assertSucceeds(getDocs(query(collection(fs("TRUNC"), "organizations/o5/tasks"),
        and(where("companyId", "==", "c5"),
          or(where("assignedTo", "==", "dA5"), where("assignedTo", "==", "all"),
            where("assignedTo", "==", "all_branch_marketing"),
            where("assignedTo", "==", "all_marketing_promotion"))),
        orderBy("createdAt", "desc")))));
    test("update status of the own task", () =>
      assertSucceeds(updateDoc(doc(fs("TRUNC"), "organizations/o5/tasks/t-mine"), {status: "inProgress"})));
    test("update the colleague's task is a rule deny", () =>
      assertDeniedByRule(updateDoc(doc(fs("TRUNC"), "organizations/o5/tasks/t-colleague"), {status: "inProgress"})));
    test("a company outside the membership list is denied", () =>
      assertFails(getDoc(doc(fs("TRUNC"), "organizations/o7/tasks/t-o7"))));
    test("completion of a shared task", () =>
      assertSucceeds(setDoc(doc(fs("TRUNC"), "organizations/o5/tasks/t-all/completions/dA"), {
        status: "completed", completedAt: serverTimestamp(), updatedAt: serverTimestamp(),
      })));
    test("proof on a shared task", () =>
      assertSucceeds(setDoc(doc(fs("TRUNC"), "organizations/o5/tasks/t-all/proofs/dA"), {
        uploadedBy: "dA", companyUID: "c5", taskId: "t-all",
        imagePaths: ["task_proof/c5/dA/proof_dA_tok1"],
      })));
  });

  describe("photo_permissions (collection group)", () => {
    test("list by companyUID (incl. a doc with no organizationUID)", async () => {
      const snap = await assertSucceeds(getDocs(query(collectionGroup(fs("TRUNC"), "photo_permissions"),
        where("companyUID", "==", "c5"))));
      if (snap.size !== 2) throw new Error(`expected 2 docs, got ${snap.size}`);
    });
    test("get the doc with no organizationUID", () =>
      assertSucceeds(getDoc(doc(fs("TRUNC"), "organizations/o5/companies/c5/photo_permissions/pp-2"))));
    test("a company outside the membership list is denied", () =>
      assertFails(getDocs(query(collectionGroup(fs("TRUNC"), "photo_permissions"),
        where("companyUID", "==", "c7")))));
    test("a token with no orgId claim cannot read another company's doc that has no organizationUID", () =>
      assertFails(getDoc(doc(fs("NOORG"), "organizations/o5/companies/c5/photo_permissions/pp-2"))));
    test("OTP pending is denied (intended: isDelegate())", () =>
      assertFails(getDocs(query(collectionGroup(fs("TRUNC_OTP"), "photo_permissions"),
        where("companyUID", "==", "c5")))));
  });

  describe("notifications", () => {
    test("read and mark read by delegateUid = second-chain id", async () => {
      await assertSucceeds(getDoc(doc(fs("TRUNC"), "notifications/n-dA5")));
      await assertSucceeds(updateDoc(doc(fs("TRUNC"), "notifications/n-dA5"), {isRead: true}));
    });
    test("read and mark read by userId = second-chain id", async () => {
      await assertSucceeds(getDoc(doc(fs("TRUNC"), "notifications/n-user-dA5")));
      await assertSucceeds(updateDoc(doc(fs("TRUNC"), "notifications/n-user-dA5"), {isRead: true}));
    });
    test("mark a shared broadcast read for itself (readBy, no notifOwnTarget)", () =>
      assertSucceeds(updateDoc(doc(fs("TRUNC"), "notifications/n-all"), {readBy: ["dA"]})));
    test("the colleague's notification is a rule deny (read / mark read)", async () => {
      await assertDeniedByRule(getDoc(doc(fs("TRUNC"), "notifications/n-dB")));
      await assertDeniedByRule(updateDoc(doc(fs("TRUNC"), "notifications/n-dB"), {isRead: true}));
    });
  });

  describe("penalties", () => {
    test("list by targetDelegateId == second-chain id, and get", async () => {
      await assertSucceeds(getDocs(query(collection(fs("TRUNC"), "penalties"),
        where("targetDelegateId", "==", "dA5"))));
      await assertSucceeds(getDoc(doc(fs("TRUNC"), "penalties/p-dA5")));
    });
    test("the colleague's penalties are a rule deny", async () => {
      await assertDeniedByRule(getDocs(query(collection(fs("TRUNC"), "penalties"),
        where("targetDelegateId", "==", "dB"))));
      await assertDeniedByRule(getDoc(doc(fs("TRUNC"), "penalties/p-dB")));
    });
  });

  describe("no membership get for full delegate tokens and staff", () => {
    // The poisoned membership docs list dB: an allow here would mean the
    // fallback read delegate_memberships for a token that should never pay it.
    test("FULL delegate: colleague's leave / fcm token / notification / penalty denied", async () => {
      await assertDeniedByRule(getDoc(doc(fs("FULL"), "leave_requests/lv-dB")));
      await assertDeniedByRule(setDoc(doc(fs("FULL"), "fcm_tokens/dB"), {token: "x"}));
      await assertDeniedByRule(getDoc(doc(fs("FULL"), "notifications/n-dB")));
      await assertDeniedByRule(getDoc(doc(fs("FULL"), "penalties/p-dB")));
      await assertDeniedByRule(setDoc(doc(fs("FULL"), "attendance_logs/full-dB"), checkIn("dB")));
    });
    test("company admin of another company: users/dB, leave, mark-read, fcm token denied", async () => {
      await assertDeniedByRule(getDoc(doc(fs("ADMIN"), "users/dB")));
      await assertDeniedByRule(getDoc(doc(fs("ADMIN"), "leave_requests/lv-dB")));
      // notifOwnTarget (now ownsDelegateId) on the mark-read path. The read
      // of another company's notification is left out: on dev it is already
      // denied by the expression budget for a company admin (old rules too).
      await assertDeniedByRule(updateDoc(doc(fs("ADMIN"), "notifications/n-dB"), {isRead: true}));
      await assertDeniedByRule(getDoc(doc(fs("ADMIN"), "fcm_tokens/dB")));
    });
    test("super admin keeps its reads (same result as before)", async () => {
      await assertSucceeds(getDoc(doc(fs("SUPER"), "users/dB")));
      await assertSucceeds(getDoc(doc(fs("SUPER"), "leave_requests/lv-dB")));
      await assertSucceeds(getDoc(doc(fs("SUPER"), "notifications/n-dB")));
    });
  });
});
