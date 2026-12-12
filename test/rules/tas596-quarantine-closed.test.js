/**
 * TAS-596: quarantine/ (orphan permission photos moved there by the
 * admin-SDK script) is closed to every client: company staff, chain staff,
 * marketing, accountant, and global staff (super admin, technical support)
 * are all denied get / list / write. The exclusion must not change any other
 * path: an unknown prefix keeps its catch-all access, and organizations/
 * keeps its tenant-scoped rule. Fake data only.
 *
 *   npm run test:rules:tas596
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, setDoc} = require("firebase/firestore");
const {ref, uploadBytes, getBytes, list, deleteObject} = require("firebase/storage");

function splitHost(envName, fallback) {
  const [host, port] = (process.env[envName] || fallback).split(":");
  return {host, port: Number(port)};
}

const ORG = "seed-fake-tas596-org";
const CO = "seed-fake-tas596-co";
const PERM_FILE = `organizations/${ORG}/companies/${CO}/permissions/seed-fake-tas596-perm/photo_1700000000001.jpg`;
const Q_DIR = "quarantine/tas-596/tas596-run1";
const Q_FILE = `${Q_DIR}/${PERM_FILE}`;
const OTHER_DIR = "seed-fake-tas596-misc";
const OTHER_FILE = `${OTHER_DIR}/file.jpg`;
const bytes = Uint8Array.from(Buffer.from("tas596 fixture\n"));
const jpeg = {contentType: "image/jpeg"};

const STAFF = {
  superA: {role: "super_admin"},
  techA: {role: "technical_support"},
  adminA: {role: "admin", companyUID: CO, organizationUID: ORG},
  supA: {role: "supervisor", companyUID: CO, organizationUID: ORG},
  hrA: {role: "hr", companyUID: CO, organizationUID: ORG},
  orgAdm: {role: "organization_admin", companyUID: "", organizationUID: ORG},
  mkA: {role: "marketing", companyUID: CO, organizationUID: ORG},
  mkOrg: {role: "marketing_promotion", companyUID: "", organizationUID: ORG},
  bmOrg: {role: "branches_marketing_manager", companyUID: "", organizationUID: ORG},
  accA: {role: "accountant", companyUID: CO, organizationUID: ORG},
};

let env;

before(async () => {
  const fs = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
  const st = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas596-rules",
    firestore: {host: fs.host, port: fs.port, rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
    storage: {host: st.host, port: st.port, rules: readFileSync(resolve(__dirname, "../../storage.rules"), "utf8")},
  });
  await env.clearFirestore();
  await env.clearStorage();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, data] of Object.entries(STAFF)) await setDoc(doc(db, `users/${uid}`), {...data, fake: true});
    await setDoc(doc(db, `organizations/${ORG}`), {name: ORG, fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {name: CO, fake: true});
    for (const p of [Q_FILE, OTHER_FILE, PERM_FILE]) await uploadBytes(ref(ctx.storage(), p), bytes, jpeg);
  });
});

after(async () => env && env.cleanup());

const storageOf = (uid) => env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}}).storage();

describe("quarantine/ is closed to every client (TAS-596)", () => {
  for (const uid of Object.keys(STAFF)) {
    test(`${uid}: get, list, create, update, delete denied`, async () => {
      const s = storageOf(uid);
      await assertFails(getBytes(ref(s, Q_FILE)));
      await assertFails(list(ref(s, Q_DIR)));
      await assertFails(list(ref(s, "quarantine/tas-596")));
      await assertFails(uploadBytes(ref(s, `${Q_DIR}/new-${uid}.jpg`), bytes, jpeg));
      await assertFails(uploadBytes(ref(s, Q_FILE), bytes, jpeg));
      await assertFails(deleteObject(ref(s, Q_FILE)));
    });
  }
  test("a delegate and a signed-out user are denied too", async () => {
    const dlg = env.authenticatedContext("dlgA", {
      firebase: {sign_in_provider: "custom"}, delegateId: "dlgA", companyId: CO, orgId: ORG,
    }).storage();
    await assertFails(getBytes(ref(dlg, Q_FILE)));
    await assertFails(list(ref(dlg, Q_DIR)));
    await assertFails(getBytes(ref(env.unauthenticatedContext().storage(), Q_FILE)));
  });
});

describe("the exclusion changes no other path (TAS-596)", () => {
  test("an unknown prefix keeps the catch-all: staff read, global staff write", async () => {
    await assertSucceeds(getBytes(ref(storageOf("supA"), OTHER_FILE)));
    await assertSucceeds(getBytes(ref(storageOf("superA"), OTHER_FILE)));
    await assertSucceeds(list(ref(storageOf("superA"), OTHER_DIR)));
    await assertFails(uploadBytes(ref(storageOf("supA"), `${OTHER_DIR}/sup.jpg`), bytes, jpeg));
    await assertSucceeds(uploadBytes(ref(storageOf("superA"), `${OTHER_DIR}/super.jpg`), bytes, jpeg));
  });
  test("the original permission photo path is still readable by its company staff", async () => {
    await assertSucceeds(getBytes(ref(storageOf("supA"), PERM_FILE)));
    await assertSucceeds(getBytes(ref(storageOf("superA"), PERM_FILE)));
  });
});
