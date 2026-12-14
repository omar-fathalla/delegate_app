/**
 * TAS-667: which steps of deleting a delegate from the profile screen
 * (deleteDelegateRecords + the Storage step) each role is allowed to run.
 * The app keeps the same table in code (`delegateDeleteStepsByRole` in lib/features/profile/data/delete_delegate_records.dart);
 * a deny here means the app must not try that step for that role, or a
 * "partial delete" message would show after every delete.
 *
 *   step                                       super admin   chain admin
 *   1 chain copies (get + delete)              every chain   own chain only
 *   2 collectionGroup('delegates') by uid      unscoped      organizationUID == own
 *   4 notifications by requestId (delete)      yes           no
 *   5 users/{uid} (delete)                     yes           no
 *   6 Storage delegate_documents/{uid}         yes           no (list yes, delete no: no companyUID)
 *
 * Fake data only.
 *
 * npm run test:rules:tas667
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {collection, collectionGroup, deleteDoc, doc, getDoc, getDocs, query, setDoc, where} =
  require("firebase/firestore");
const {ref, uploadBytes, deleteObject, listAll} = require("firebase/storage");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const O1 = "seed-fake-tas667-o1";
const O2 = "seed-fake-tas667-o2";
const CO = "seed-fake-tas667-co";
const D = "seed-fake-tas667-d1";

const users = {
  sa: {role: "super-admin"},
  oa1: {role: "organizationAdmin", organizationUID: O1},
};

const copy = (org, id = D) => `organizations/${org}/companies/${CO}/delegates/${id}`;

describe("TAS-667 profile delete steps by role", () => {
  let env;
  const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
  const stHost = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");

  const seed = async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const [uid, u] of Object.entries(users)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
      for (const o of [O1, O2]) {
        await setDoc(doc(db, `organizations/${o}`), {name: o, fake: true});
        await setDoc(doc(db, `organizations/${o}/companies/${CO}`), {name: "Fake 667", fake: true});
        await setDoc(doc(db, copy(o)), {uid: D, organizationUID: o, companyUID: CO, status: "active", fake: true});
      }
      await setDoc(doc(db, `users/${D}`), {role: "delegate", organizationUID: O1, companyUID: CO, fake: true});
      await setDoc(doc(db, "notifications/seed-fake-tas667-n1"), {requestId: D, title: "x", fake: true});
      await setDoc(doc(db, `storage_upload_intents/${D}`), {companyUID: CO, readOrganizationUIDs: [O1, O2]});
      await uploadBytes(ref(ctx.storage(), `delegate_documents/${D}/personalPhoto_1.jpg`),
        Uint8Array.from(Buffer.from("tas667\n")), {contentType: "image/jpeg"});
    });
  };

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: process.env.GCLOUD_PROJECT || "demo-tas667",
      firestore: {host: fsHost.host, port: fsHost.port,
        rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
      storage: {host: stHost.host, port: stHost.port,
        rules: readFileSync(resolve(__dirname, "../../storage.rules"), "utf8")},
    });
    await env.clearFirestore();
    await env.clearStorage();
    await seed();
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  const as = (uid) => env.authenticatedContext(uid);

  describe("step 1: chain copies", () => {
    test("chain admin lists organizations (findDelegateChainCopies first read)", async () => {
      await assertSucceeds(getDocs(collection(as("oa1").firestore(), "organizations")));
    });
    test("chain admin gets the copy in his own chain", async () => {
      await assertSucceeds(getDoc(doc(as("oa1").firestore(), copy(O1))));
    });
    test("chain admin cannot get the copy in another chain (existing doc)", async () => {
      await assertFails(getDoc(doc(as("oa1").firestore(), copy(O2))));
    });
    test("chain admin cannot get a missing copy in another chain either", async () => {
      await assertFails(getDoc(doc(as("oa1").firestore(), copy(O2, "seed-fake-tas667-none"))));
    });
    test("super admin gets the copies in every chain", async () => {
      await assertSucceeds(getDoc(doc(as("sa").firestore(), copy(O1))));
      await assertSucceeds(getDoc(doc(as("sa").firestore(), copy(O2))));
    });
    test("chain admin cannot delete the copy in another chain", async () => {
      await assertFails(deleteDoc(doc(as("oa1").firestore(), copy(O2))));
    });
  });

  describe("step 2: collection-group copies", () => {
    test("chain admin: unscoped query by uid is denied", async () => {
      const db = as("oa1").firestore();
      await assertFails(getDocs(query(collectionGroup(db, "delegates"), where("uid", "==", D))));
    });
    test("chain admin: query scoped to his organizationUID succeeds", async () => {
      const db = as("oa1").firestore();
      await assertSucceeds(getDocs(query(collectionGroup(db, "delegates"),
        where("uid", "==", D), where("organizationUID", "==", O1))));
    });
    test("super admin: unscoped query succeeds", async () => {
      const db = as("sa").firestore();
      await assertSucceeds(getDocs(query(collectionGroup(db, "delegates"), where("uid", "==", D))));
    });
  });

  describe("steps 4, 5, 6: cleanup", () => {
    test("chain admin cannot delete the notification (step 4)", async () => {
      await assertFails(deleteDoc(doc(as("oa1").firestore(), "notifications/seed-fake-tas667-n1")));
    });
    test("chain admin cannot delete users/{uid} (step 5)", async () => {
      await assertFails(deleteDoc(doc(as("oa1").firestore(), `users/${D}`)));
    });
    // TAS-447: readOrganizationUIDs lets the chain admin read (and list)
    // the folder, but delete needs canAccessDelegateDocuments: a company
    // staff role with users.companyUID equal to the intent's company.
    test("chain admin lists delegate_documents through readOrganizationUIDs", async () => {
      await assertSucceeds(listAll(ref(as("oa1").storage(), `delegate_documents/${D}`)));
    });
    test("chain admin without companyUID cannot delete delegate_documents (step 6)", async () => {
      await assertFails(deleteObject(ref(as("oa1").storage(), `delegate_documents/${D}/personalPhoto_1.jpg`)));
    });
    test("super admin runs steps 4, 5, 6", async () => {
      const db = as("sa").firestore();
      await assertSucceeds(getDocs(query(collection(db, "notifications"), where("requestId", "==", D))));
      await assertSucceeds(deleteDoc(doc(db, "notifications/seed-fake-tas667-n1")));
      await assertSucceeds(deleteDoc(doc(db, `users/${D}`)));
      const st = as("sa").storage();
      await assertSucceeds(listAll(ref(st, `delegate_documents/${D}`)));
      await assertSucceeds(deleteObject(ref(st, `delegate_documents/${D}/personalPhoto_1.jpg`)));
    });
  });

  describe("deletes that change data run last", () => {
    test("chain admin deletes the copy in his own chain (step 1)", async () => {
      await assertSucceeds(deleteDoc(doc(as("oa1").firestore(), copy(O1))));
    });
    test("super admin deletes the copy in another chain (step 1)", async () => {
      await assertSucceeds(deleteDoc(doc(as("sa").firestore(), copy(O2))));
    });
  });
});
