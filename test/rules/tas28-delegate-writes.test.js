/**
 * TAS-541 phase 2 (TAS-28): delegate doc writes and own-id rules.
 *
 * 1. Every field delegateLoginV2 matches on (PHONE_FIELDS + NATIONAL_ID_FIELDS
 *    in functions/src/delegate_login_logic.ts) is locked for the delegate
 *    itself, other delegates and every scoped staff role, in or out of scope.
 *    Super-admin and technical support stay unrestricted (approval batches).
 *    Device binding keys are locked for every client (deviceBindingUntouched).
 * 2. The own-id helpers (ownsDelegateId / delegateOwns / isSelfId and the
 *    storage pair) no longer accept the raw Auth uid: a dlg_ uid with no
 *    delegateId claim names nothing, while old tokens (uid = doc id, with or
 *    without the claim) and staff keep their own ids through myDelegateId().
 *
 * Run: npm run test:rules:tas28-writes (scripts/emulators_exec.sh picks free ports).
 */
"use strict";
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {
  initializeTestEnvironment, assertSucceeds, assertFails, assertBudgetHeadroom,
} = require("./_rules_testing");
const {doc, getDoc, updateDoc} = require("firebase/firestore");
const {ref, uploadBytes} = require("firebase/storage");

const FS_RULES = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
const ST_RULES = readFileSync(resolve(__dirname, "../../storage.rules"), "utf8");
const LOGIN_SRC = readFileSync(resolve(__dirname, "../../functions/src/delegate_login_logic.ts"), "utf8");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

function listFrom(src, name) {
  const m = new RegExp(`const ${name} = \\[([^\\]]+)\\]`).exec(src);
  if (!m) throw new Error(`${name} not found in delegate_login_logic.ts`);
  return [...m[1].matchAll(/"([^"]+)"/g)].map((x) => x[1]);
}
const LOGIN_KEYS = [...listFrom(LOGIN_SRC, "PHONE_FIELDS"), ...listFrom(LOGIN_SRC, "NATIONAL_ID_FIELDS")];
const BINDING_KEYS = ["boundDeviceId", "boundDeviceModel", "isDeviceLocked", "deviceResetAt"];

const NESTED = "organizations/o1/companies/c1/delegates/d1";
const STAFF = {
  sa: {role: "super-admin", organizationUID: "o1"},
  ts: {role: "technical_support", organizationUID: "o1"},
  sup: {role: "supervisor", organizationUID: "o1", companyUID: "c1"},
  adm: {role: "company-admin", organizationUID: "o1", companyUID: "c1"},
  hr: {role: "hr", organizationUID: "o1", companyUID: "c1"},
  oa: {role: "organization-admin", organizationUID: "o1"},
  mkt: {role: "marketing", organizationUID: "o1"},
  mktCo: {role: "marketing", organizationUID: "o1", companyUID: "c1"},
  bmm: {role: "branches_marketing", organizationUID: "o1", companyUID: "c1"},
  sup2: {role: "supervisor", organizationUID: "o1", companyUID: "c2"},
  oaOther: {role: "organization-admin", organizationUID: "o2"},
};
const IN_SCOPE = ["sup", "adm", "hr", "oa", "mkt", "mktCo", "bmm"];
const OUT_OF_SCOPE = ["sup2", "oaOther"];
const GLOBAL = ["sa", "ts"];

const DBASE = {role: "delegate", orgId: "o1", companyId: "c1", firebase: {sign_in_provider: "custom"}};
const DELEGATES = {
  // v1.14.x store build: uid = doc id, with and without the claim.
  OLD: {uid: "d1", claims: {...DBASE}},
  TODAY: {uid: "d1", claims: {...DBASE, delegateId: "d1", delegateIds: ["d1"]}},
  // uidScheme "dlg" build.
  DLG: {uid: "dlg_x", claims: {...DBASE, delegateId: "d1", delegateIds: ["d1"]}},
  // A dlg_ uid that lost its claims: must not own anything by its uid.
  DLG_NO_CLAIM: {uid: "dlg_q", claims: {...DBASE}},
  OTHER: {uid: "dlg_y", claims: {...DBASE, delegateId: "d2", delegateIds: ["d2"]}},
};

const BASE_DOC = {
  uid: "d1", organizationUID: "o1", companyUID: "c1", status: "active",
  fullName: "مندوب تجريبي", phoneNumber: "01999001001",
  nationalId: "29901010101011", nationalityID: "29901010101011",
};

const png = Uint8Array.from(Buffer.from("tas541 fixture\n"));

describe("TAS-541 phase 2: delegate login keys and own-id helpers", () => {
  let env;
  const staff = (id) => env.authenticatedContext(id, {firebase: {sign_in_provider: "password"}}).firestore();
  const del = (who) => env.authenticatedContext(DELEGATES[who].uid, DELEGATES[who].claims);

  before(async () => {
    const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
    const stHost = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");
    env = await initializeTestEnvironment({
      projectId: "demo-tas28-writes",
      firestore: {host: fsHost.host, port: fsHost.port, rules: FS_RULES},
      storage: {host: stHost.host, port: stHost.port, rules: ST_RULES},
    });
  });
  after(async () => env.cleanup());
  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const [id, d] of Object.entries(STAFF)) await db.doc(`users/${id}`).set(d);
      await db.doc("organizations/o1/companies/c1").set({name: "C1"});
      await db.doc(NESTED).set(BASE_DOC);
    });
  });

  test("the login key list matches delegate_login_logic.ts (10 keys)", () => {
    if (LOGIN_KEYS.length !== 10) throw new Error(`expected 10 login keys, got ${LOGIN_KEYS.join(",")}`);
  });

  for (const key of LOGIN_KEYS) {
    test(`${key}: delegate itself, another delegate and scoped staff (in and out of scope) are denied`, async () => {
      const value = `x-${key}`;
      for (const who of ["TODAY", "DLG", "OLD", "OTHER"]) {
        await assertFails(updateDoc(doc(del(who).firestore(), NESTED), {[key]: value}));
      }
      for (const id of [...IN_SCOPE, ...OUT_OF_SCOPE]) {
        await assertFails(updateDoc(doc(staff(id), NESTED), {[key]: value}));
      }
    });
  }

  test("super-admin and technical support may still write a login key", async () => {
    for (const id of GLOBAL) {
      await assertSucceeds(updateDoc(doc(staff(id), NESTED), {mobile: `m-${id}`, updatedAt: id}));
    }
  });

  test("device binding keys are denied for every client, global staff included", async () => {
    for (const key of BINDING_KEYS) {
      for (const id of [...GLOBAL, ...IN_SCOPE]) {
        await assertFails(updateDoc(doc(staff(id), NESTED), {[key]: "x"}));
      }
      await assertFails(updateDoc(doc(del("DLG").firestore(), NESTED), {[key]: "x"}));
    }
  });

  test("scoped staff still update a non-login field (the lock is not a blanket deny)", async () => {
    await assertSucceeds(updateDoc(doc(staff("sup"), NESTED), {updatedAt: "t1"}));
  });

  test("own doc: old store tokens and the dlg_ build read it; a claimless dlg_ uid and another delegate do not", async () => {
    for (const who of ["OLD", "TODAY", "DLG"]) await assertSucceeds(getDoc(doc(del(who).firestore(), NESTED)));
    await assertFails(getDoc(doc(del("DLG_NO_CLAIM").firestore(), NESTED)));
    await assertFails(getDoc(doc(del("OTHER").firestore(), NESTED)));
  });

  test("delegate self-update of an allowed field: old and dlg_ tokens pass, a claimless dlg_ uid does not", async () => {
    for (const who of ["OLD", "TODAY", "DLG"]) {
      await assertSucceeds(updateDoc(doc(del(who).firestore(), NESTED), {updatedAt: who}));
    }
    await assertFails(updateDoc(doc(del("DLG_NO_CLAIM").firestore(), NESTED), {updatedAt: "q"}));
  });

  test("storage: own folder by the claim (or the old uid = doc id); a claimless dlg_ uid cannot reach the delegate folder", async () => {
    const path = (who) => `delegate_documents/d1/personalPhoto_${who}.jpg`;
    for (const who of ["OLD", "TODAY", "DLG"]) {
      await assertSucceeds(uploadBytes(ref(del(who).storage(), path(who)), png, {contentType: "image/jpeg"}));
    }
    // Without the claim the fallback is its own uid, which names no delegate
    // doc: it cannot reach d1's folder.
    await assertFails(uploadBytes(ref(del("DLG_NO_CLAIM").storage(), path("DLG_NO_CLAIM")),
      png, {contentType: "image/jpeg"}));
    await assertFails(uploadBytes(ref(del("OTHER").storage(), path("OTHER")), png, {contentType: "image/jpeg"}));
  });

  test("staff with a stale delegateId claim keeps its own uid paths; the claim names nothing (Grok 4)", async () => {
    // TAS-541 (Grok 4): mergeStaffClaims keeps old claims, so a delegate that
    // became staff may still carry delegateId. myDelegateId() reads the claim
    // on a delegate token only, like DelegateIdentity.fromClaims.
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc("users/hr9").set({role: "hr", organizationUID: "o9", companyUID: "c9"});
      await db.doc("delegate_requests/hr9").set({organizationUID: "o8", companyUID: "c8"});
      await db.doc("delegate_requests/d1").set({organizationUID: "o8", companyUID: "c8"});
    });
    const stale = env.authenticatedContext("hr9", {
      role: "hr", delegateId: "d1", delegateIds: ["d1"], firebase: {sign_in_provider: "password"},
    }).firestore();
    await assertSucceeds(getDoc(doc(stale, "delegate_requests/hr9")));
    await assertFails(getDoc(doc(stale, "delegate_requests/d1")));
    // The delegate token with the same claim still names d1.
    await assertSucceeds(getDoc(doc(del("DLG").firestore(), "delegate_requests/d1")));
  });

  test("nested delegate update keeps 40 spare pad units (company supervisor, login-key lock)", async () => {
    await assertBudgetHeadroom({
      rules: FS_RULES,
      line: "allow update: if delegateOwns(delegateId)\n            ? delegateFieldsSafe(delegateId + '|' + request.auth.uid)",
      pad: 40,
      projectId: "demo-tas28-writes-budget",
      seed: async (db) => {
        for (const [id, d] of Object.entries(STAFF)) await db.doc(`users/${id}`).set(d);
        await db.doc("organizations/o1/companies/c1").set({name: "C1"});
        await db.doc(NESTED).set(BASE_DOC);
      },
      request: (e) => e.authenticatedContext("sup", {firebase: {sign_in_provider: "password"}}).firestore()
        .doc(NESTED).update({updatedAt: "pad"}),
    });
  });
});
