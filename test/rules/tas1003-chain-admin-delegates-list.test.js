/**
 * TAS-1000 / TAS-1003: the backend side of the chain admin's «المناديب»
 * list (AdminDelegatesScreen → getCompanyDelegates) and of the routes a typed
 * web address could open. The app only narrows what it asks for; these rules
 * decide what a chain admin can really read or write.
 *
 *   read                                                   chain admin
 *   organizations/{own}/companies (list)                   yes
 *   organizations/{own}/companies/{co}/delegates (list)    yes
 *   organizations/{other}/companies/{co}/delegates (list)  no
 *   create / delete a delegate copy in another chain       no
 *   feedbacks, unscoped list (/admin/feedbacks)            no (super admin yes)
 *
 * Fake data only. npm run test:rules:tas1003
 */
"use strict";
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {collection, deleteDoc, doc, getDocs, setDoc} = require("firebase/firestore");

function splitHost(envName, fallback) {
  const raw = process.env[envName] || fallback;
  const [host, port] = raw.split(":");
  return {host, port: Number(port)};
}

const O1 = "seed-fake-tas1003-o1";
const O2 = "seed-fake-tas1003-o2";
const CO = "seed-fake-tas1003-co";
const D = "seed-fake-tas1003-d1";

const users = {
  sa: {role: "super-admin"},
  oa1: {role: "organizationAdmin", organizationUID: O1},
  oa1co: {role: "organizationAdmin", organizationUID: O1, companyUID: CO},
};

const delegates = (org) => `organizations/${org}/companies/${CO}/delegates`;

describe("TAS-1003 chain admin delegates list", () => {
  let env;
  const fsHost = splitHost("FIRESTORE_EMULATOR_HOST", "127.0.0.1:8080");

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: process.env.GCLOUD_PROJECT || "demo-tas1003",
      firestore: {host: fsHost.host, port: fsHost.port,
        rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
    });
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const [uid, u] of Object.entries(users)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
      for (const o of [O1, O2]) {
        await setDoc(doc(db, `organizations/${o}`), {name: o, fake: true});
        await setDoc(doc(db, `organizations/${o}/companies/${CO}`), {name: "Fake 1003", fake: true});
        await setDoc(doc(db, `${delegates(o)}/${D}`),
          {uid: D, organizationUID: o, companyUID: CO, status: "active", fake: true});
      }
      await setDoc(doc(db, "feedbacks/seed-fake-tas1003-f1"),
        {userId: "seed-fake-tas1003-other", organizationUID: O2, fake: true});
    });
  });

  after(async () => {
    if (env) await env.cleanup();
  });

  const as = (uid) => env.authenticatedContext(uid).firestore();

  describe("chain admin without a company (whole chain)", () => {
    test("lists the companies of his chain", async () => {
      await assertSucceeds(getDocs(collection(as("oa1"), `organizations/${O1}/companies`)));
    });
    test("lists the delegates of his chain", async () => {
      await assertSucceeds(getDocs(collection(as("oa1"), delegates(O1))));
    });
    test("cannot list the delegates of another chain", async () => {
      await assertFails(getDocs(collection(as("oa1"), delegates(O2))));
    });
    test("cannot create a delegate copy in another chain", async () => {
      await assertFails(setDoc(doc(as("oa1"), `${delegates(O2)}/seed-fake-tas1003-new`),
        {uid: "seed-fake-tas1003-new", organizationUID: O2, companyUID: CO, status: "active"}));
    });
    test("cannot delete the delegate copy in another chain", async () => {
      await assertFails(deleteDoc(doc(as("oa1"), `${delegates(O2)}/${D}`)));
    });
  });

  describe("chain admin with a company (that company of his chain)", () => {
    test("lists that company's delegates in his chain", async () => {
      await assertSucceeds(getDocs(collection(as("oa1co"), delegates(O1))));
    });
    test("cannot list the same company in another chain", async () => {
      await assertFails(getDocs(collection(as("oa1co"), delegates(O2))));
    });
  });

  describe("/admin/feedbacks (TAS-1000)", () => {
    test("chain admin: unscoped list is denied", async () => {
      await assertFails(getDocs(collection(as("oa1"), "feedbacks")));
    });
    test("super admin: unscoped list succeeds", async () => {
      await assertSucceeds(getDocs(collection(as("sa"), "feedbacks")));
    });
  });
});
