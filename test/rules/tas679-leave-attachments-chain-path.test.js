/**
 * TAS-679: leave attachments under the chain:
 *   organizations/{org}/companies/{co}/leave_attachments/{uid}/{file}
 *
 * A delegate whose claims were trimmed (TAS-674: only the primary
 * orgId/companyId) got 403 on tashil-dev for a leave attachment in a
 * non-primary company, because the old path's rule reads
 * delegate_memberships from Storage. The new path names the chain, so the
 * delegate doc under that chain proves the company (one get(), the
 * permission photos way). No delegate_memberships doc is seeded here: the
 * new path must not need it.
 *
 * Fake data only (seed-fake-tas679-*). Run: npm run test:rules:tas679
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc} = require("firebase/firestore");
const {ref, uploadBytes, getBytes, deleteObject} = require("firebase/storage");

const FS_RULES = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
const ST_RULES = readFileSync(resolve(__dirname, "../../storage.rules"), "utf8");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const P = "seed-fake-tas679";
const O0 = `${P}-org0`; // primary chain
const C0 = `${P}-co0`;
const O1 = `${P}-org1`; // non-primary chain (not in the claims)
const C1 = `${P}-co1`;
const O9 = `${P}-org9`; // a chain the delegate is not in
const C9 = `${P}-co9`;
const DA = `${P}-del-a`;
const DB = `${P}-del-b`;
const DH = `${P}-del-held-primary`;
const DH1 = `${P}-del-held-other`;
const DX = `${P}-del-x`;

const CUSTOM = {firebase: {sign_in_provider: "custom"}};
const compact = (id) => ({
  ...CUSTOM, role: "delegate", delegateId: id, delegateIds: [id], orgId: O0, companyId: C0,
});
const DELEGATES = {
  A: {uid: DA, claims: compact(DA)},
  B: {uid: DB, claims: compact(DB)},
  HELD_PRIMARY: {uid: DH, claims: compact(DH)},
  HELD_OTHER: {uid: DH1, claims: compact(DH1)},
  X: {uid: DX, claims: compact(DX)},
};
const STAFF = {
  "hr-c1": {role: "hr", companyUID: C1, organizationUID: O1},
  "sup-c1": {role: "supervisor", companyUID: C1, organizationUID: O1},
  "cadmin-c1": {role: "company_admin", companyUID: C1, organizationUID: O1},
  "orgadmin-o1": {role: "organization_admin", organizationUID: O1},
  "sa": {role: "super_admin"},
  "acc-c1": {role: "accountant", companyUID: C1, organizationUID: O1},
  "mkt-c1": {role: "marketing", companyUID: C1, organizationUID: O1},
  "bm-c1": {role: "branches_marketing", companyUID: C1, organizationUID: O1},
  "hr-c9": {role: "hr", companyUID: C9, organizationUID: O9},
};

const bytes = Uint8Array.from(Buffer.from("tas679 fixture\n"));
const IMG = {contentType: "image/jpeg"};
const PDF = {contentType: "application/pdf"};
const newPath = (org, co, uid, file = "1_leave.jpg") =>
  `organizations/${org}/companies/${co}/leave_attachments/${uid}/${file}`;

describe("TAS-679: leave attachments under the chain", () => {
  let env;
  const dst = (who) => env.authenticatedContext(DELEGATES[who].uid, DELEGATES[who].claims).storage();
  const sst = (uid) => env.authenticatedContext(uid).storage();

  before(async () => {
    const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
    const stHost = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");
    env = await initializeTestEnvironment({
      projectId: process.env.GCLOUD_PROJECT || "demo-tas679",
      firestore: {host: fsHost.host, port: fsHost.port, rules: FS_RULES},
      storage: {host: stHost.host, port: stHost.port, rules: ST_RULES},
    });
    await env.clearFirestore();
    await env.clearStorage();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const [o, c] of [[O0, C0], [O1, C1], [O9, C9]]) {
        await setDoc(doc(db, `organizations/${o}`), {name: o, fake: true});
        await setDoc(doc(db, `organizations/${o}/companies/${c}`), {name: c, fake: true});
      }
      const del = (o, c, id, extra = {}) => setDoc(doc(db, `organizations/${o}/companies/${c}/delegates/${id}`), {
        uid: id, role: "delegate", organizationUID: o, companyUID: c, status: "active", fake: true, ...extra,
      });
      for (const id of [DA, DB]) {
        await del(O0, C0, id);
        await del(O1, C1, id);
      }
      await del(O0, C0, DH, {status: "suspended"});
      await del(O1, C1, DH, {status: "active"});
      await del(O0, C0, DH1);
      await del(O1, C1, DH1, {holds: {subscription: true}});
      await del(O0, C0, DX);
      // TAS-719 case: the other chain holds the delegate under another id.
      await del(O1, C1, `${DX}-other-id`);
      for (const [uid, u] of Object.entries(STAFF)) {
        await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
      }
    });
    await env.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), newPath(O1, C1, DA, "seeded.jpg")), bytes, IMG);
      await uploadBytes(ref(ctx.storage(), newPath(O1, C1, DB, "seeded.jpg")), bytes, IMG);
    });
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  describe("delegate with trimmed claims (primary o0/c0)", () => {
    test("non-primary company: upload allowed (the bug), no delegate_memberships needed", () =>
      assertSucceeds(uploadBytes(ref(dst("A"), newPath(O1, C1, DA)), bytes, IMG)));
    test("non-primary company: a PDF is allowed too", () =>
      assertSucceeds(uploadBytes(ref(dst("A"), newPath(O1, C1, DA, "2_scan.pdf")), bytes, PDF)));
    test("primary company: upload allowed", () =>
      assertSucceeds(uploadBytes(ref(dst("A"), newPath(O0, C0, DA)), bytes, IMG)));
    test("a company it is not in: denied", () =>
      assertFails(uploadBytes(ref(dst("A"), newPath(O9, C9, DA)), bytes, IMG)));
    test("made-up chain with a non-primary company: denied", () =>
      assertFails(uploadBytes(ref(dst("A"), newPath(`${P}-fake-org`, C1, DA)), bytes, IMG)));
    test("made-up chain with the primary company: denied (orgId must be the token's)", () =>
      assertFails(uploadBytes(ref(dst("A"), newPath(`${P}-fake-org`, C0, DA)), bytes, IMG)));
    test("a colleague's folder: denied", () =>
      assertFails(uploadBytes(ref(dst("A"), newPath(O1, C1, DB)), bytes, IMG)));
    test("own file: read allowed (getDownloadURL / LegacyStorageUrls)", () =>
      assertSucceeds(getBytes(ref(dst("A"), newPath(O1, C1, DA, "seeded.jpg")))));
    test("a colleague's file: read denied", () =>
      assertFails(getBytes(ref(dst("A"), newPath(O1, C1, DB, "seeded.jpg")))));
    test("own file: delete allowed with the write condition", async () => {
      await assertSucceeds(uploadBytes(ref(dst("A"), newPath(O1, C1, DA, "del.jpg")), bytes, IMG));
      await assertSucceeds(deleteObject(ref(dst("A"), newPath(O1, C1, DA, "del.jpg"))));
    });
    test("old path in the non-primary company without delegate_memberships: still denied (old app versions)", () =>
      assertFails(uploadBytes(ref(dst("A"), `leave_attachments/${C1}/${DA}/old.jpg`), bytes, IMG)));
  });

  describe("held delegates and the other-id case", () => {
    test("suspended in the primary company: primary upload denied", () =>
      assertFails(uploadBytes(ref(dst("HELD_PRIMARY"), newPath(O0, C0, DH)), bytes, IMG)));
    test("holds in the non-primary company: non-primary upload denied", () =>
      assertFails(uploadBytes(ref(dst("HELD_OTHER"), newPath(O1, C1, DH1)), bytes, IMG)));
    test("doc in the other chain under another id: denied (known, TAS-719)", () =>
      assertFails(uploadBytes(ref(dst("X"), newPath(O1, C1, DX)), bytes, IMG)));
  });

  describe("staff", () => {
    for (const uid of ["acc-c1", "mkt-c1", "bm-c1"]) {
      test(`${uid}: create denied`, () =>
        assertFails(uploadBytes(ref(sst(uid), newPath(O1, C1, DA, `${uid}.jpg`)), bytes, IMG)));
      test(`${uid}: delete denied`, () =>
        assertFails(deleteObject(ref(sst(uid), newPath(O1, C1, DA, "seeded.jpg")))));
      test(`${uid}: read allowed`, () =>
        assertSucceeds(getBytes(ref(sst(uid), newPath(O1, C1, DA, "seeded.jpg")))));
    }
    for (const uid of ["hr-c1", "sup-c1", "cadmin-c1", "orgadmin-o1", "sa"]) {
      test(`${uid}: read allowed`, () =>
        assertSucceeds(getBytes(ref(sst(uid), newPath(O1, C1, DA, "seeded.jpg")))));
    }
    test("hr-c1: create allowed (same staff set as the old path)", () =>
      assertSucceeds(uploadBytes(ref(sst("hr-c1"), newPath(O1, C1, DA, "hr.jpg")), bytes, IMG)));
    test("hr of another company: read denied", () =>
      assertFails(getBytes(ref(sst("hr-c9"), newPath(O1, C1, DA, "seeded.jpg")))));
  });
});
