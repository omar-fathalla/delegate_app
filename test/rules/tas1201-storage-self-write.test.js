/**
 * TAS-1201: a delegate's papers in the company folder
 * (organizations/{org}/companies/{co}/delegates/{uid}/...) are written by
 * company staff and the web functions only. The delegate reads them; no app
 * version and no web page ever uploads or deletes there as the delegate.
 * The delegate's own writes stay on their own paths (delegate_documents,
 * leave attachments, permission photos), pinned here so this lock cannot
 * close them by mistake.
 *
 * Run: npm run test:rules:tas1201
 */
"use strict";
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {doc, setDoc} = require("firebase/firestore");
const {ref, uploadBytes, updateMetadata, getBytes, listAll, deleteObject} = require("firebase/storage");

function splitHost(envName, fallback) {
  const [host, port] = (process.env[envName] || fallback).split(":");
  return {host, port: Number(port)};
}

const ORG = "organizations/o1";
const FOLDER = `${ORG}/companies/coA/delegates/d1`;
const PAPER = `${FOLDER}/nationalId/front.jpg`;
const bytes = Uint8Array.from(Buffer.from("tas1201 fixture\n"));
const jpg = {contentType: "image/jpeg"};

const claims = (id, companyId = "coA", orgId = "o1") => ({
  role: "delegate", delegateId: id, delegateIds: [id], orgId, companyId,
});
// The three token shapes that name d1 (TAS-28 / TAS-541).
const OWNERS = {
  "old token (uid only)": ["d1", {role: "delegate", orgId: "o1", companyId: "coA"}],
  "today's token": ["d1", claims("d1")],
  "dlg_ uid, delegateId claim": ["dlg_x", claims("d1")],
  "token without claims": ["d1", {}],
};

describe("TAS-1201: company folder papers are read-only for the delegate", () => {
  let env;
  const rules = (f) => readFileSync(resolve(__dirname, "../..", f), "utf8");
  const as = (uid, extra = {}) => env.authenticatedContext(uid, {
    firebase: {sign_in_provider: "custom"}, ...extra,
  }).storage();
  const seed = (...paths) => env.withSecurityRulesDisabled(async (ctx) => {
    for (const p of paths) await uploadBytes(ref(ctx.storage(), p), bytes, jpg);
  });

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tas1201",
      firestore: {
        ...splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080"),
        rules: rules("firestore.rules"),
      },
      storage: {
        ...splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199"),
        rules: rules("storage.rules"),
      },
    });
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  beforeEach(async () => {
    await env.clearFirestore();
    await env.clearStorage();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      const put = (p, data) => setDoc(doc(db, p), data);
      await put("organizations/o1", {name: "o1"});
      await put("organizations/o1/companies/coA", {name: "coA"});
      await put("users/sa", {role: "super_admin"});
      await put("users/adminA", {role: "admin", companyUID: "coA", organizationUID: "o1"});
      await put("users/supA", {role: "supervisor", companyUID: "coA", organizationUID: "o1"});
      await put("users/hrA", {role: "hr", companyUID: "coA", organizationUID: "o1"});
      await put("users/oaA", {role: "organization-admin", companyUID: "", organizationUID: "o1"});
      await put("users/accA", {role: "accountant", companyUID: "coA", organizationUID: "o1"});
      await put("users/adminB", {role: "admin", companyUID: "coB", organizationUID: "o1"});
      await put("users/supB", {role: "supervisor", companyUID: "coB", organizationUID: "o1"});
      for (const id of ["d1", "d2"]) {
        await put(`${ORG}/companies/coA/delegates/${id}`, {
          uid: id, companyUID: "coA", organizationUID: "o1", status: "active",
        });
      }
    });
    await seed(PAPER);
  });

  for (const [name, [uid, extra]] of Object.entries(OWNERS)) {
    test(`owner, ${name}: reads, but never overwrites, edits, adds or deletes`, async () => {
      const own = as(uid, extra);
      await assertSucceeds(getBytes(ref(own, PAPER)));
      await assertSucceeds(listAll(ref(own, `${FOLDER}/nationalId`)));
      await assertFails(uploadBytes(ref(own, PAPER), bytes, jpg));
      await assertFails(updateMetadata(ref(own, PAPER), {customMetadata: {a: "b"}}));
      await assertFails(uploadBytes(ref(own, `${FOLDER}/nationalId/new.jpg`), bytes, jpg));
      await assertFails(uploadBytes(ref(own, `${FOLDER}/personalPhoto/p.jpg`), bytes, jpg));
      await assertFails(deleteObject(ref(own, PAPER)));
    });
  }

  test("company staff and super admin still add, replace and delete", async () => {
    for (const uid of ["adminA", "supA", "hrA", "sa"]) {
      const file = ref(as(uid), `${FOLDER}/militaryCertificate/${uid}.jpg`);
      await assertSucceeds(uploadBytes(file, bytes, jpg));
      await assertSucceeds(uploadBytes(file, bytes, jpg));
      await assertSucceeds(getBytes(file));
      await assertSucceeds(deleteObject(file));
      await assertSucceeds(uploadBytes(ref(as(uid), PAPER), bytes, jpg));
    }
  });

  test("chain admin still reads only; the accountant still gets nothing", async () => {
    await assertSucceeds(getBytes(ref(as("oaA"), PAPER)));
    await assertFails(uploadBytes(ref(as("oaA"), PAPER), bytes, jpg));
    await assertFails(deleteObject(ref(as("oaA"), PAPER)));
    await assertFails(getBytes(ref(as("accA"), PAPER)));
    await assertFails(uploadBytes(ref(as("accA"), PAPER), bytes, jpg));
  });

  test("another delegate and another company are denied everything", async () => {
    const others = {
      "colleague": as("d2", claims("d2")),
      "delegate of another company": as("d9", claims("d9", "coB")),
      "admin of another company": as("adminB"),
      "supervisor of another company": as("supB"),
    };
    for (const store of Object.values(others)) {
      await assertFails(getBytes(ref(store, PAPER)));
      await assertFails(uploadBytes(ref(store, PAPER), bytes, jpg));
      await assertFails(uploadBytes(ref(store, `${FOLDER}/nationalId/new.jpg`), bytes, jpg));
      await assertFails(deleteObject(ref(store, PAPER)));
    }
  });

  test("the delegate's own upload paths stay open", async () => {
    const own = as("d1", claims("d1"));
    for (const p of [
      // Profile photo and document re-upload, every version since v1.13.0.
      "delegate_documents/d1/personalPhoto_1.jpg",
      "delegate_documents/d1/nationalId_1.jpg",
      // Leave attachment: old path (store versions) and the chain path.
      "leave_attachments/coA/d1/a.jpg",
      `${ORG}/companies/coA/leave_attachments/d1/a.jpg`,
      `${ORG}/companies/coA/permissions/p1/photo_d1_1.jpg`,
    ]) {
      await assertSucceeds(uploadBytes(ref(own, p), bytes, jpg));
    }
  });
});
