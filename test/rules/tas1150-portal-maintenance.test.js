/**
 * TAS-1150: maintenance mode of the companies' web portal
 * (system_config/web_portal) and the company request writes it closes.
 * Fake data only.
 *
 * npm run test:rules:tas1150-portal-maintenance
 */
const {describe, test, before, beforeEach, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {collection, deleteDoc, doc, getDoc, getDocs, serverTimestamp, setDoc, updateDoc, writeBatch} =
  require("firebase/firestore");

const PATH = "system_config/web_portal";
const CO = "organizations/other/companies/c1";
let env;

const notice = (over = {}) =>
  ({maintenance: true, reopenDate: "2027-01-10", message: "", updatedAt: serverTimestamp(), ...over});
const db = (uid, token = {}) => env.authenticatedContext(uid, token).firestore();
const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
const close = (maintenance) =>
  seed((d) => setDoc(doc(d, PATH), {maintenance, reopenDate: "", message: "", updatedAt: new Date()}));

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas1150",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
});
beforeEach(async () => {
  await env.clearFirestore();
  await seed(async (d) => {
    await setDoc(doc(d, "config/subscriptions"), {freeChainOrgUids: ["base", "other"], portalAdminOrgUids: ["base"]});
    await setDoc(doc(d, "users/sa"), {role: "super-admin"});
    await setDoc(doc(d, "users/baseAdmin"), {role: "organization-admin", organizationUID: "base"});
    await setDoc(doc(d, "users/otherAdmin"), {role: "organization-admin", organizationUID: "other"});
    await setDoc(doc(d, "users/ca"), {role: "company-admin", organizationUID: "other", companyUID: "c1"});
    await setDoc(doc(d, "users/hr"), {role: "hr", organizationUID: "other", companyUID: "c1"});
    await setDoc(doc(d, CO), {name: "c1", status: "Active"});
    await setDoc(doc(d, `${CO}/requests/r1`), {status: "pending", actionType: "create"});
  });
});
after(async () => env && env.cleanup());

describe("system_config/web_portal", () => {
  test("anyone gets the notice, signed out included; nobody lists the collection", async () => {
    await close(true);
    const out = env.unauthenticatedContext().firestore();
    await assertSucceeds(getDoc(doc(out, PATH)));
    await assertSucceeds(getDoc(doc(db("ca"), PATH)));
    await assertFails(getDocs(collection(out, "system_config")));
    await assertFails(getDoc(doc(out, "system_config/session_control")));
  });
  test("a super admin and a listed chain's admin turn it on and off", async () => {
    for (const uid of ["sa", "baseAdmin"]) {
      await assertSucceeds(setDoc(doc(db(uid), PATH), notice()));
      await assertSucceeds(setDoc(doc(db(uid), PATH), notice({maintenance: false, reopenDate: ""})));
    }
  });
  test("TAS-1156: a free chain that is not listed cannot, and with no list only a super admin can", async () => {
    await assertFails(setDoc(doc(db("otherAdmin"), PATH), notice()));
    await seed((d) => setDoc(doc(d, "config/subscriptions"), {freeChainOrgUids: ["base", "other"]}));
    await assertFails(setDoc(doc(db("baseAdmin"), PATH), notice()));
    await assertSucceeds(setDoc(doc(db("sa"), PATH), notice()));
    await seed((d) => deleteDoc(doc(d, "config/subscriptions")));
    await assertFails(setDoc(doc(db("baseAdmin"), PATH), notice()));
    await assertSucceeds(setDoc(doc(db("sa"), PATH), notice()));
  });
  test("nobody else does, and nobody deletes it", async () => {
    await assertFails(setDoc(doc(env.unauthenticatedContext().firestore(), PATH), notice()));
    for (const uid of ["otherAdmin", "ca", "hr", "stranger"]) {
      await assertFails(setDoc(doc(db(uid), PATH), notice()));
    }
    await assertFails(setDoc(doc(db("d1", {role: "delegate", delegateId: "d1"}), PATH), notice()));
    await close(true);
    await assertFails(deleteDoc(doc(db("sa"), PATH)));
  });
  test("a badly shaped notice is refused", async () => {
    for (const bad of [{maintenance: "yes"}, {reopenDate: "10/1"}, {message: "x".repeat(501)}, {extra: 1},
      {updatedAt: new Date(0)}]) {
      await assertFails(setDoc(doc(db("sa"), PATH), notice(bad)));
    }
  });
});

describe("company requests", () => {
  const create = (uid, id) => {
    const d = db(uid);
    const batch = writeBatch(d);
    batch.set(doc(d, `${CO}/requests/${id}`), {status: "pending", actionType: "update"});
    return batch.commit();
  };
  test("open when there is no notice document, or maintenance is off", async () => {
    await assertSucceeds(create("ca", "n1"));
    await close(false);
    await assertSucceeds(create("ca", "n2"));
    await assertSucceeds(updateDoc(doc(db("ca"), `${CO}/requests/r1`), {status: "cancelled"}));
  });
  test("closed to company staff in maintenance, reads stay open", async () => {
    await close(true);
    for (const uid of ["ca", "hr"]) {
      await assertFails(create(uid, `n-${uid}`));
      await assertFails(updateDoc(doc(db(uid), `${CO}/requests/r1`), {status: "cancelled"}));
      await assertFails(deleteDoc(doc(db(uid), `${CO}/requests/r1`)));
      await assertSucceeds(getDoc(doc(db(uid), `${CO}/requests/r1`)));
    }
  });
  test("the chain admin and a super admin keep working in maintenance", async () => {
    await close(true);
    await assertSucceeds(updateDoc(doc(db("otherAdmin"), `${CO}/requests/r1`), {status: "action_required"}));
    await assertSucceeds(updateDoc(doc(db("sa"), `${CO}/requests/r1`), {status: "rejected"}));
    await assertSucceeds(deleteDoc(doc(db("otherAdmin"), `${CO}/requests/r1`)));
  });
  test("company staff delete as before once it is open", async () => {
    await close(false);
    await assertSucceeds(deleteDoc(doc(db("ca"), `${CO}/requests/r1`)));
  });
});
