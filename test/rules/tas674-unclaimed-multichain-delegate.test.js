/**
 * TAS-674: on prod 897 delegate Auth users had NO custom claims, because
 * delegateLoginV2's setCustomUserClaims failed over Firebase's 1000-byte
 * limit for delegates in many chains (39 on prod). The new rules then
 * treated their v1.14.2 check-in as a staff write and refused it.
 *
 * Fake data only. Delegate dA has a delegate doc in 39 chains
 * (organizations/oN/companies/cN/delegates/dA) and the server-only
 * delegate_memberships/dA list. Tokens:
 *   NOCLAIMS    uid dA, no claims at all (the broken prod state)
 *   COMPACT     uid dA, the compact claims delegateLoginV2 now stores
 *               (role, delegateId, delegateIds, primary orgId/companyId only)
 *   COMPACT_DLG uid dlg_a, same compact claims (dlg_ uid scheme, TAS-541)
 *   STRANGER    uid dZ, no claims, no delegate doc anywhere
 *   OTHER       uid dB, no claims, a delegate in o1/c1 only
 *   OTP_PENDING compact claims with otp_required and otp_verified=false
 *
 * Payloads are the v1.14.2 app's (git show v1.14.2:lib/features/attendance/
 * data/datasources/attendance_remote_data_source.dart).
 *
 * TAS-361: a delegate no longer writes its own attendance from the client
 * (delegateCheckIn / delegateCheckOut, Admin SDK). The v1.14.2 check-in and
 * check-out below are all refused now, whatever the token; the read and
 * storage cases keep their TAS-674 meaning.
 *
 * Run: npm run test:rules:tas674
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {
  doc, setDoc, getDoc, updateDoc, writeBatch, collection, query, where, getDocs, serverTimestamp,
} = require("firebase/firestore");
const {ref, uploadBytes} = require("firebase/storage");

const FS_RULES = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
const ST_RULES = readFileSync(resolve(__dirname, "../../storage.rules"), "utf8");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const CHAINS = 39;
const org = (i) => `o${i}`;
const co = (i) => `c${i}`;
const CUSTOM = {firebase: {sign_in_provider: "custom"}};
const COMPACT = {...CUSTOM, role: "delegate", delegateId: "dA", delegateIds: ["dA"], orgId: "o0", companyId: "c0"};
const TOKENS = {
  NOCLAIMS: {uid: "dA", claims: {...CUSTOM}},
  COMPACT: {uid: "dA", claims: COMPACT},
  COMPACT_DLG: {uid: "dlg_a", claims: COMPACT},
  STRANGER: {uid: "dZ", claims: {...CUSTOM}},
  OTHER: {uid: "dB", claims: {...CUSTOM}},
  OTP_PENDING: {uid: "dA", claims: {...COMPACT, otp_required: true, otp_verified: false}},
  // Compact claims of a held delegate (primary doc suspended).
  HELD: {uid: "dH", claims: {...COMPACT, delegateId: "dH", delegateIds: ["dH"]}},
};

// v1.14.2 checkIn payload (attendance_remote_data_source.dart:151-178).
function oldCheckIn(i, over = {}) {
  return {
    delegateId: "dA", userId: "dA", companyId: co(i), organizationId: org(i),
    timestamp: serverTimestamp(), type: "check_in",
    location: {latitude: 30.1, longitude: 31.2}, deviceInfo: "fake-tas674",
    branchName: "Fake Branch TAS-674", delegateName: "Fake Delegate TAS-674",
    phoneNumber: "01500000674", companyName: "Fake Company", personalPhotoURL: "https://example.invalid/p.jpg",
    ...over,
  };
}

const png = Uint8Array.from(Buffer.from("tas674 fixture\n"));
const IMG = {contentType: "image/jpeg"};

describe("TAS-674: delegates with no claims / compact claims in 39 chains", () => {
  let env;
  const fs = (who) => env.authenticatedContext(TOKENS[who].uid, TOKENS[who].claims).firestore();
  const st = (who) => env.authenticatedContext(TOKENS[who].uid, TOKENS[who].claims).storage();

  before(async () => {
    const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
    const stHost = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");
    env = await initializeTestEnvironment({
      projectId: process.env.GCLOUD_PROJECT || "demo-tas674",
      firestore: {host: fsHost.host, port: fsHost.port, rules: FS_RULES},
      storage: {host: stHost.host, port: stHost.port, rules: ST_RULES},
    });
    await env.clearFirestore();
    await env.clearStorage();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const orgIds = [];
      const companyIds = [];
      for (let i = 0; i < CHAINS; i++) {
        orgIds.push(org(i));
        companyIds.push(co(i));
        await setDoc(doc(db, `organizations/${org(i)}`), {name: `Fake Chain ${i}`});
        await setDoc(doc(db, `organizations/${org(i)}/companies/${co(i)}`), {name: `Fake Co ${i}`});
        await setDoc(doc(db, `organizations/${org(i)}/companies/${co(i)}/delegates/dA`), {
          uid: "dA", role: "delegate", organizationUID: org(i), companyUID: co(i), status: "active",
        });
      }
      await setDoc(doc(db, "delegate_memberships/dA"), {delegateIds: ["dA"], orgIds, companyIds});
      await setDoc(doc(db, "delegate_memberships/dH"), {delegateIds: ["dH"], orgIds, companyIds});
      await setDoc(doc(db, "organizations/o0/companies/c0/delegates/dH"), {
        uid: "dH", role: "delegate", organizationUID: "o0", companyUID: "c0", status: "suspended",
      });
      await setDoc(doc(db, "organizations/o1/companies/c1/delegates/dB"), {
        uid: "dB", role: "delegate", organizationUID: "o1", companyUID: "c1", status: "active",
      });
      await setDoc(doc(db, "attendance_logs/seed-in"), {
        delegateId: "dA", userId: "dA", companyId: co(5), organizationId: org(5),
        timestamp: new Date(Date.now() - 3600 * 1000), type: "check_in", branchName: "Fake Branch TAS-674",
      });
      await setDoc(doc(db, "attendance_logs/seed-in-2"), {
        delegateId: "dA", userId: "dA", companyId: co(6), organizationId: org(6),
        timestamp: new Date(Date.now() - 3600 * 1000), type: "check_in", branchName: "Fake Branch TAS-674",
      });
    });
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  describe("firestore: v1.14.2 check-in", () => {
    for (const who of ["NOCLAIMS", "COMPACT"]) {
      test(`${who}: TAS-361: check-in in a non-primary chain (o5) is denied`, () =>
        assertFails(setDoc(doc(fs(who), `attendance_logs/in-${who}-5`), oldCheckIn(5))));
      test(`${who}: TAS-361: check-in in the last chain (o38) is denied`, () =>
        assertFails(setDoc(doc(fs(who), `attendance_logs/in-${who}-38`), oldCheckIn(38))));
      test(`${who}: a chain outside its 39 is denied`, () =>
        assertFails(setDoc(doc(fs(who), `attendance_logs/out-${who}`),
          oldCheckIn(5, {organizationId: "o-other", companyId: "c-other"}))));
      test(`${who}: a log for another delegate is denied`, () =>
        assertFails(setDoc(doc(fs(who), `attendance_logs/other-${who}`),
          oldCheckIn(1, {delegateId: "dB", userId: "dB"}))));
      test(`${who}: a client-picked time is denied`, () =>
        assertFails(setDoc(doc(fs(who), `attendance_logs/time-${who}`),
          oldCheckIn(5, {timestamp: new Date(Date.now() - 3600 * 1000)}))));
    }

    // A token with no claims is proven by the delegate doc of that chain AND
    // company. (Claimed tokens keep the pre-TAS-674 chain-only check.)
    test("NOCLAIMS: chain + company that do not match a delegate doc are denied", () =>
      assertFails(setDoc(doc(fs("NOCLAIMS"), "attendance_logs/bad-noclaims"), oldCheckIn(5, {companyId: co(6)}))));

    test("COMPACT_DLG (dlg_ uid): TAS-361: check-in in o7 is denied", () =>
      assertFails(setDoc(doc(fs("COMPACT_DLG"), "attendance_logs/in-dlg-7"), oldCheckIn(7))));

    test("TAS-361: 1.15-style branchOrganizationUID of another own chain is denied", async () => {
      for (const who of ["NOCLAIMS", "COMPACT"]) {
        await assertFails(setDoc(doc(fs(who), `attendance_logs/br-${who}`),
          oldCheckIn(5, {branchId: "br-9", branchOrganizationUID: org(9)})));
      }
    });

    test("branchOrganizationUID of a foreign chain is denied", async () => {
      for (const who of ["NOCLAIMS", "COMPACT"]) {
        await assertFails(setDoc(doc(fs(who), `attendance_logs/brx-${who}`),
          oldCheckIn(5, {branchId: "br-x", branchOrganizationUID: "o-other"})));
      }
    });

    test("STRANGER (no claims, no delegate doc) cannot check in as itself", () =>
      assertFails(setDoc(doc(fs("STRANGER"), "attendance_logs/stranger"),
        oldCheckIn(5, {delegateId: "dZ", userId: "dZ"}))));

    test("OTHER (no claims, delegate of o1/c1 only) cannot check in under o5", () =>
      assertFails(setDoc(doc(fs("OTHER"), "attendance_logs/other-o5"),
        oldCheckIn(5, {delegateId: "dB", userId: "dB"}))));

    test("OTHER (no claims): TAS-361: its own o1/c1 check-in is denied", () =>
      assertFails(setDoc(doc(fs("OTHER"), "attendance_logs/other-o1"),
        oldCheckIn(1, {delegateId: "dB", userId: "dB"}))));

    test("OTP pending token stays refused (the doc fallback does not skip OTP)", () =>
      assertFails(setDoc(doc(fs("OTP_PENDING"), "attendance_logs/otp"), oldCheckIn(5))));
  });

  describe("firestore: v1.14.2 check-out (batch: out log + close the check-in)", () => {
    for (const [who, inId, i] of [["NOCLAIMS", "seed-in", 5], ["COMPACT", "seed-in-2", 6]]) {
      test(`${who}: TAS-361: check-out batch is denied`, async () => {
        const db = fs(who);
        const batch = writeBatch(db);
        const outRef = doc(collection(db, "attendance_logs"));
        batch.set(outRef, {
          delegateId: "dA", userId: "dA", companyId: co(i), organizationId: org(i),
          timestamp: serverTimestamp(), type: "check_out",
          location: {latitude: 30.1, longitude: 31.2}, relatedCheckInId: inId,
          branchName: "Fake Branch TAS-674",
        });
        batch.update(doc(db, `attendance_logs/${inId}`), {
          checkOutTime: serverTimestamp(),
          checkOutLocation: {latitude: 30.1, longitude: 31.2},
          checkOutDocId: outRef.id,
        });
        await assertFails(batch.commit());
      });
    }

    test("STRANGER cannot close dA's check-in", () =>
      assertFails(updateDoc(doc(fs("STRANGER"), "attendance_logs/seed-in"), {
        checkOutTime: serverTimestamp(),
      })));
  });

  describe("firestore: own reads", () => {
    test("own attendance log by id", async () => {
      for (const who of ["NOCLAIMS", "COMPACT", "COMPACT_DLG"]) {
        await assertSucceeds(getDoc(doc(fs(who), "attendance_logs/seed-in")));
      }
    });

    test("own attendance history query (delegateId == own id)", async () => {
      for (const who of ["NOCLAIMS", "COMPACT"]) {
        await assertSucceeds(getDocs(query(collection(fs(who), "attendance_logs"),
          where("organizationId", "==", org(5)), where("delegateId", "in", ["dA"]))));
      }
    });

    test("STRANGER cannot read dA's log", () =>
      assertFails(getDoc(doc(fs("STRANGER"), "attendance_logs/seed-in"))));

    test("delegate_memberships: the delegate gets its own doc only, nobody writes", async () => {
      // storage.rules reads it with firestore.get() as the caller.
      await assertSucceeds(getDoc(doc(fs("COMPACT"), "delegate_memberships/dA")));
      await assertSucceeds(getDoc(doc(fs("COMPACT_DLG"), "delegate_memberships/dA")));
      await assertFails(getDoc(doc(fs("COMPACT"), "delegate_memberships/dH")));
      await assertFails(getDocs(collection(fs("COMPACT"), "delegate_memberships")));
      await assertFails(getDoc(doc(fs("OTP_PENDING"), "delegate_memberships/dA")));
      // Legacy uid == doc id: its own list (no other doc).
      await assertSucceeds(getDoc(doc(fs("NOCLAIMS"), "delegate_memberships/dA")));
      await assertFails(getDoc(doc(fs("STRANGER"), "delegate_memberships/dA")));
      await assertFails(getDoc(doc(fs("OTHER"), "delegate_memberships/dA")));
      for (const who of ["NOCLAIMS", "COMPACT", "STRANGER"]) {
        await assertFails(setDoc(doc(fs(who), "delegate_memberships/dA"), {orgIds: ["o-other"]}));
      }
    });
  });

  describe("storage: photo upload", () => {
    for (const who of ["NOCLAIMS", "COMPACT"]) {
      test(`${who}: permission photo in a non-primary company (o12/c12) uploads`, () =>
        assertSucceeds(uploadBytes(ref(st(who),
          `organizations/${org(12)}/companies/${co(12)}/permissions/perm-${who}/photo_${Date.now()}.jpg`), png, IMG)));
      test(`${who}: a company the delegate is not in is denied`, () =>
        assertFails(uploadBytes(ref(st(who),
          `organizations/o-other/companies/c-other/permissions/perm-${who}/photo_1.jpg`), png, IMG)));
    }

    test("COMPACT: own leave attachment in a non-primary company (membership list)", () =>
      assertSucceeds(uploadBytes(ref(st("COMPACT"), `leave_attachments/${co(20)}/dA/leave.jpg`), png, IMG)));

    test("HELD (compact claims, primary doc suspended): leave write via membership denied", () =>
      assertFails(uploadBytes(ref(st("HELD"), `leave_attachments/${co(12)}/dH/leave.jpg`), png, IMG)));

    test("COMPACT: permission photo in o12/c12 is refused when that chain's copy is suspended", async () => {
      await env.withSecurityRulesDisabled((ctx) => setDoc(doc(ctx.firestore(),
        `organizations/${org(13)}/companies/${co(13)}/delegates/dA`),
      {uid: "dA", role: "delegate", organizationUID: org(13), companyUID: co(13), status: "suspended"}));
      await assertFails(uploadBytes(ref(st("COMPACT"),
        `organizations/${org(13)}/companies/${co(13)}/permissions/perm-s13/photo_dA_1.jpg`), png, IMG));
    });

    test("HELD: leave attachment in a non-primary company denied", () =>
      assertFails(uploadBytes(ref(st("HELD"), `leave_attachments/${co(20)}/dH/leave.jpg`), png, IMG)));

    test("STRANGER: permission photo denied", () =>
      assertFails(uploadBytes(ref(st("STRANGER"),
        `organizations/${org(12)}/companies/${co(12)}/permissions/perm-s/photo_1.jpg`), png, IMG)));

    test("NOCLAIMS cannot overwrite a colleague-named photo", () =>
      assertFails(uploadBytes(ref(st("NOCLAIMS"),
        `organizations/${org(12)}/companies/${co(12)}/permissions/perm-x/photo_dB_1.jpg`), png, IMG)));
  });
});
