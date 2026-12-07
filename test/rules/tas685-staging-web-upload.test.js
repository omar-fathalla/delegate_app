/**
 * TAS-685 (2026-12-02): the live HR web uploads a new / updated delegate
 * request's files to staging/requests/{requestId} without a storage upload
 * intent. Company staff may use a folder with no intent; a folder whose
 * intent names another company stays closed; delegate_documents keeps the
 * intent check. Fake data only.
 */
"use strict";
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {doc, setDoc} = require("firebase/firestore");
const {ref, uploadBytes, getBytes} = require("firebase/storage");

function splitHost(envName, fallback) {
  const [host, port] = (process.env[envName] || fallback).split(":");
  return {host, port: Number(port)};
}
const bytes = Uint8Array.from(Buffer.from("tas685 fixture\n"));
const meta = {contentType: "image/jpeg"};

describe("staging uploads from the live HR web (TAS-685)", () => {
  let env;
  const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");
  const stHost = splitHost("FIREBASE_STORAGE_EMULATOR_HOST", "127.0.0.1:9199");
  const st = (uid) => env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}}).storage();
  const p = (s, path) => ref(s, path);

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tas685",
      firestore: {host: fsHost.host, port: fsHost.port,
        rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
      storage: {host: stHost.host, port: stHost.port,
        rules: readFileSync(resolve(__dirname, "../../storage.rules"), "utf8")},
    });
  });
  after(async () => env && env.cleanup());
  beforeEach(async () => {
    await env.clearFirestore();
    await env.clearStorage();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await setDoc(doc(db, "users/supA"), {role: "company_supervisor", companyUID: "coA", organizationUID: "o1"});
      await setDoc(doc(db, "users/hrB"), {role: "hr", companyUID: "coB", organizationUID: "o2"});
      await setDoc(doc(db, "users/oa"), {role: "organization-admin", organizationUID: "o1"});
      await setDoc(doc(db, "users/dlg"), {role: "delegate", companyUID: "coA"});
      await setDoc(doc(db, "storage_upload_intents/reqOfA"), {companyUID: "coA", createdBy: "callable"});
    });
  });

  test("company supervisor uploads and reads a new request folder with no intent", async () => {
    await assertSucceeds(uploadBytes(p(st("supA"), "staging/requests/newReqId123/paymentReceipt/pay_r.jpg"), bytes, meta));
    await assertSucceeds(getBytes(p(st("supA"), "staging/requests/newReqId123/paymentReceipt/pay_r.jpg")));
  });
  test("chain admin uploads too", async () => {
    await assertSucceeds(uploadBytes(p(st("oa"), "staging/requests/newReqId456/idFront/a.jpg"), bytes, meta));
  });
  test("a folder whose intent names another company stays closed", async () => {
    await assertFails(uploadBytes(p(st("hrB"), "staging/requests/reqOfA/x.jpg"), bytes, meta));
    await assertSucceeds(uploadBytes(p(st("supA"), "staging/requests/reqOfA/x.jpg"), bytes, meta));
  });
  test("delegates and other paths unchanged", async () => {
    await assertFails(uploadBytes(p(st("dlg"), "staging/requests/someoneElse/x.jpg"), bytes, meta));
    await assertFails(uploadBytes(p(st("hrB"), "delegate_documents/brand_new_id/x.jpg"), bytes, meta));
  });
});
