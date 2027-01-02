/**
 * TAS-455 / TAS-460: on the paths that used `allow read, write ... && uploadOk`,
 * the uploader (folder owner, company admin, super admin) can read the file
 * back (get, metadata, list) and delete it, and another company cannot.
 *
 * The emulator never reproduced the bug (it passes request.resource = null on
 * reads); test/rules/storage-upload-ok-scope.test.js is the static guard for
 * that. This suite pins the access matrix after splitting read and write.
 */
"use strict";
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {doc, setDoc} = require("firebase/firestore");
const {ref, uploadBytes, getBytes, getMetadata, listAll, deleteObject} = require("firebase/storage");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const png = Uint8Array.from(Buffer.from("89504e470d0a1a0a0000000d49484452", "hex"));
const meta = {contentType: "image/png"};

describe("TAS-455 storage read after upload", () => {
  let env;
  const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
  const stHost = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tas455",
      firestore: {
        host: fsHost.host,
        port: fsHost.port,
        rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8"),
      },
      storage: {
        host: stHost.host,
        port: stHost.port,
        rules: readFileSync(resolve(__dirname, "../../storage.rules"), "utf8"),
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
      await setDoc(doc(db, "users/sa"), {role: "super_admin"});
      await setDoc(doc(db, "users/caA"), {role: "admin", companyUID: "coA", organizationUID: "o1"});
      await setDoc(doc(db, "users/caB"), {role: "admin", companyUID: "coB", organizationUID: "o2"});
      await setDoc(doc(db, "users/dlgA"), {role: "delegate", companyUID: "coA", uid: "dlgA"});
      await setDoc(doc(db, "storage_upload_intents/dlgA"), {companyUID: "coA", createdBy: "callable"});
      await setDoc(doc(db, "organizations/o1/companies/coA/delegates/dlgA"), {
        uid: "dlgA", companyUID: "coA", status: "active",
      });
    });
  });

  function storage(uid, claims) {
    return env.authenticatedContext(uid, {
      firebase: {sign_in_provider: "password"},
      ...(claims || {}),
    }).storage();
  }
  const owner = () => storage("dlgA", {role: "delegate", delegateId: "dlgA", companyId: "coA"});
  const sa = () => storage("sa");
  const caA = () => storage("caA");
  const caB = () => storage("caB");

  async function roundTrip(store, folder) {
    const file = `${folder}/probe.png`;
    await assertSucceeds(uploadBytes(ref(store, file), png, meta));
    await assertSucceeds(getMetadata(ref(store, file)));
    await assertSucceeds(getBytes(ref(store, file)));
    await assertSucceeds(listAll(ref(store, folder)));
    await assertSucceeds(deleteObject(ref(store, file)));
  }
  async function seed(file) {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await uploadBytes(ref(ctx.storage(), file), png, meta);
    });
  }

  const STAFF_WRITTEN = "organizations/o1/companies/coA/delegates/dlgA";
  const delegateFolders = [
    "delegate_documents/dlgA",
    STAFF_WRITTEN,
    "delegate_subscription_receipts/dlgA",
    "staging/requests/dlgA",
  ];

  for (const folder of delegateFolders) {
    test(`${folder}: owner, company admin and super admin upload, read, list, delete`, async () => {
      if (folder === STAFF_WRITTEN) {
        // TAS-1201: the delegate only reads its papers in the company folder.
        await seed(`${folder}/paper.png`);
        await assertSucceeds(getMetadata(ref(owner(), `${folder}/paper.png`)));
        await assertSucceeds(getBytes(ref(owner(), `${folder}/paper.png`)));
        await assertSucceeds(listAll(ref(owner(), folder)));
      } else {
        await roundTrip(owner(), folder);
      }
      await roundTrip(caA(), folder);
      await roundTrip(sa(), folder);
    });
    test(`${folder}: other company admin cannot read, list, write or delete`, async () => {
      await seed(`${folder}/kept.png`);
      await assertFails(getMetadata(ref(caB(), `${folder}/kept.png`)));
      await assertFails(getBytes(ref(caB(), `${folder}/kept.png`)));
      await assertFails(listAll(ref(caB(), folder)));
      await assertFails(uploadBytes(ref(caB(), `${folder}/x.png`), png, meta));
      await assertFails(deleteObject(ref(caB(), `${folder}/kept.png`)));
    });
  }

  // TAS-522: company documents/ is read-only for clients now (no commercial
  // register / tax card any more; the old files are kept): a seeded file
  // still reads for the company admin and super admin, nobody writes or deletes.
  test("organizations/o1/companies/coA/documents: read-only (TAS-522); other company denied", async () => {
    const folder = "organizations/o1/companies/coA/documents";
    await seed(`${folder}/kept.png`);
    for (const store of [caA(), sa()]) {
      await assertSucceeds(getMetadata(ref(store, `${folder}/kept.png`)));
      await assertSucceeds(getBytes(ref(store, `${folder}/kept.png`)));
      await assertSucceeds(listAll(ref(store, folder)));
      await assertFails(uploadBytes(ref(store, `${folder}/x.png`), png, meta));
      await assertFails(deleteObject(ref(store, `${folder}/kept.png`)));
    }
    await assertFails(getMetadata(ref(caB(), `${folder}/kept.png`)));
    await assertFails(listAll(ref(caB(), folder)));
    await assertFails(deleteObject(ref(caB(), `${folder}/kept.png`)));
  });

  for (const folder of ["companies/coA"]) {
    test(`${folder}: company admin and super admin round trip; other company denied`, async () => {
      await roundTrip(caA(), folder);
      await roundTrip(sa(), folder);
      await seed(`${folder}/kept.png`);
      await assertFails(getMetadata(ref(caB(), `${folder}/kept.png`)));
      await assertFails(listAll(ref(caB(), folder)));
      await assertFails(deleteObject(ref(caB(), `${folder}/kept.png`)));
    });
  }

  test("upload caps still apply after the split (SVG and > 20MB rejected)", async () => {
    await assertFails(uploadBytes(ref(owner(), "delegate_documents/dlgA/x.svg"), png,
      {contentType: "image/svg+xml"}));
    await assertFails(uploadBytes(ref(caA(), "companies/coA/x.html"), png,
      {contentType: "text/html"}));
    const big = new Uint8Array(21 * 1024 * 1024);
    await assertFails(uploadBytes(ref(owner(), "delegate_documents/dlgA/big.png"), big, meta));
  });
});
