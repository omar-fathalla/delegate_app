/**
 * TAS-1111: guide videos are uploaded to `help_videos/` from the admin web, by
 * the general rule of storage.rules. Delegates play them by the link's token,
 * so they need no access to the path itself, and an upload is an mp4 below
 * 50 MiB (the web form checks the same limit).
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

const PATH = "help_videos/video-1-0a1b2c3d.mp4";
const LIMIT = 50 * 1024 * 1024;
const small = new Uint8Array(16);
const mp4 = {contentType: "video/mp4", cacheControl: "public, max-age=31536000"};

describe("TAS-1111 help_videos uploads", () => {
  let env;
  const rules = (f) => readFileSync(resolve(__dirname, "../..", f), "utf8");

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tas1111",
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
      await setDoc(doc(db, "users/sa"), {role: "super_admin"});
      await setDoc(doc(db, "users/ca"), {role: "admin", companyUID: "coA", organizationUID: "o1"});
      await setDoc(doc(db, "users/dlg"), {role: "delegate", companyUID: "coA", uid: "dlg"});
      await setDoc(doc(db, "organizations/o1/companies/coA/delegates/dlg"), {
        uid: "dlg", companyUID: "coA", status: "active",
      });
    });
  });

  const at = (uid, claims) => ref(env.authenticatedContext(uid, {
    firebase: {sign_in_provider: "password"},
    ...claims,
  }).storage(), PATH);
  const admin = () => at("sa");
  const delegate = () => at("dlg", {role: "delegate", delegateId: "dlg", companyId: "coA"});

  test("the super admin uploads an mp4 and reads it back", async () => {
    await assertSucceeds(uploadBytes(admin(), small, mp4));
    await assertSucceeds(getBytes(admin()));
  });

  test("a delegate, a company admin and a guest cannot upload", async () => {
    await assertFails(uploadBytes(delegate(), small, mp4));
    await assertFails(uploadBytes(at("ca"), small, mp4));
    await assertFails(uploadBytes(ref(env.unauthenticatedContext().storage(), PATH), small, mp4));
  });

  test("a delegate cannot read the path directly", async () => {
    await uploadBytes(admin(), small, mp4);
    await assertFails(getBytes(delegate()));
  });

  test("exactly 50 MiB is refused, one byte less is not", async () => {
    await assertFails(uploadBytes(admin(), new Uint8Array(LIMIT), mp4));
    await assertSucceeds(uploadBytes(admin(), new Uint8Array(LIMIT - 1), mp4));
  });

  test("a file that is not a video, image or document type is refused", async () => {
    await assertFails(uploadBytes(admin(), small, {contentType: "text/html"}));
  });
});
