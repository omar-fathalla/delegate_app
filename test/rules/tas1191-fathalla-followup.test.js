/**
 * TAS-1191: what the app writes after the first request: list and read the
 * company's requests, a request of every type on a delegate that is in the
 * base chain, a second send, and cancelling. Fake data only.
 *
 *   npm run test:rules:tas1191
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {serverTimestamp, deleteField} = require("firebase/firestore");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");

const CO = "organizations/base/companies/co1";
const D = `${CO}/delegates/d1`;
const now = () => serverTimestamp();
const request = (id, by, actionType, extra = {}) => ({
  uid: id, actionType, status: "pending", targetDelegateId: "d1", targetDelegateName: "fake",
  companyUID: "co1", companyName: "co", organizationUID: "base", organizationName: "base",
  requestedBy: by, requestedByName: "fake", requestedAt: now(), createdAt: now(), updatedAt: now(), ...extra,
});
const flag = (by, id, extra) => ({latestRequestId: id, updatedAt: now(), updatedBy: by, ...extra});

const USERS = {
  // Their own chain is not the base chain: the usual app supervisor.
  sup: {role: "supervisor", organizationUID: "chainA", companyUID: "co1"},
  admin: {role: "company-admin", organizationUID: "chainA", companyUID: "co1"},
  otherSup: {role: "supervisor", organizationUID: "base", companyUID: "co2"},
};

const TYPES = {
  update: [{requestedData: {city: "القاهرة"}, originalData: {city: ""}, patch: {city: "القاهرة"}},
    {pendingAction: "update", hasPendingUpdate: true}],
  suspend: [{}, {pendingAction: "suspend"}],
  activate: [{}, {pendingAction: "activate"}],
  delete: [{reason: "سبب"}, {pendingAction: "delete"}],
  new_id: [{}, {}],
};

describe("the app's follow-up of the base-chain requests", () => {
  let env;
  const as = (uid) => env.authenticatedContext(uid, {
    firebase: {sign_in_provider: "password"}, ...USERS[uid],
  }).firestore();
  const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));
  const send = (uid, type) => {
    const db = as(uid);
    const [extra, change] = TYPES[type];
    const b = db.batch();
    b.set(db.doc(`${CO}/requests/r1`), request("r1", uid, type, extra));
    b.update(db.doc(D), flag(uid, "r1", change));
    return b.commit();
  };
  const lost = (uid) => as(uid).doc(`${CO}/requests/r1`).set(request("r1", uid, "lost_id", {
    isPrinted: false,
    requestedData: {lostIdReceiptUrl: "u", lostIdReceiptAmount: 100, lostIdReceiptCode: "9"},
  }));
  const seedRequest = (type, status, delegate = {}) => seed(async (db) => {
    await db.doc(`${CO}/requests/r1`).set(request("r1", "someone", type, {status, requestedData: {city: "x"}}));
    await db.doc(D).set({latestRequestId: "r1", ...delegate}, {merge: true});
  });
  const cancelled = () => ({status: "cancelled", updatedAt: now(), ttlAt: new Date(Date.now() + 14 * 864e5)});

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tas1191",
      firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.deploy.rules"), "utf8")},
    });
  });
  after(async () => env.cleanup());
  beforeEach(async () => {
    await env.clearFirestore();
    await seed(async (db) => {
      for (const [uid, u] of Object.entries(USERS)) await db.doc(`users/${uid}`).set(u);
      for (const org of ["base", "chainA"]) {
        await db.doc(`organizations/${org}`).set({name: org});
        await db.doc(`organizations/${org}/companies/co1`).set({name: "Co", type: "Product"});
      }
      await db.doc(D).set({
        uid: "d1", organizationUID: "base", companyUID: "co1", companyName: "co", status: "active",
        fullName: "fake", documents: [{documentKey: "personalPhoto", documentURL: "u"}],
      });
    });
  });

  for (const uid of ["sup", "admin"]) {
    test(`${uid}: the tab, the badge and the open request of a delegate`, async () => {
      const c = as(uid).collection(`${CO}/requests`);
      await assertSucceeds(c.orderBy("updatedAt", "desc").limit(200).get());
      await assertSucceeds(c.where("status", "==", "action_required").get());
      await assertSucceeds(c.where("targetDelegateId", "==", "d1").get());
      await assertSucceeds(as(uid).doc(D).get());
    });
    for (const type of Object.keys(TYPES)) {
      test(`${uid}: sends ${type}`, async () => assertSucceeds(send(uid, type)));
    }
    test(`${uid}: sends lost_id`, async () => assertSucceeds(lost(uid)));
  }

  test("a supervisor of another company reads and sends nothing", async () => {
    const db = as("otherSup");
    await assertFails(db.collection(`${CO}/requests`).orderBy("updatedAt", "desc").limit(200).get());
    await assertFails(db.collection(`${CO}/requests`).where("targetDelegateId", "==", "d1").get());
    for (const type of Object.keys(TYPES)) await assertFails(send("otherSup", type));
    await assertFails(lost("otherSup"));
    await seedRequest("suspend", "pending");
    await assertFails(db.doc(`${CO}/requests/r1`).update(cancelled()));
  });

  test("a supervisor does not decide the request", async () => {
    await seedRequest("suspend", "pending");
    await assertFails(as("sup").doc(`${CO}/requests/r1`).update({status: "approved", updatedAt: now()}));
  });

  test("a sent back update and lost card go to the admin again", async () => {
    await seedRequest("update", "action_required");
    await assertSucceeds(as("sup").doc(`${CO}/requests/r1`).update({
      requestedData: {city: "y"}, status: "pending", updatedAt: now(), review: null, rejectionReason: null,
    }));
    await seedRequest("lost_id", "action_required");
    await assertSucceeds(as("sup").doc(`${CO}/requests/r1`).update({
      "status": "pending", "rejectionReason": deleteField(), "requestedData.lostIdReceiptAmount": 100,
      "requestedData.lostIdReceiptCode": "10", "updatedAt": now(),
    }));
  });

  test("cancelling gives the delegate its next open request", async () => {
    await seedRequest("suspend", "pending", {pendingAction: "suspend"});
    const db = as("sup");
    const b = db.batch();
    b.update(db.doc(`${CO}/requests/r1`), cancelled());
    b.update(db.doc(D), {
      updatedAt: now(), updatedBy: "sup", pendingAction: null, latestRequestId: null, hasPendingUpdate: false,
    });
    await assertSucceeds(b.commit());
  });

  test("cancelling a create removes the pending delegate, never an active one", async () => {
    const cancel = () => {
      const db = as("sup");
      const b = db.batch();
      b.update(db.doc(`${CO}/requests/r1`), cancelled());
      b.delete(db.doc(D));
      return b.commit();
    };
    await seedRequest("create", "pending", {status: "active", statusReason: "create"});
    await assertFails(cancel());
    await seedRequest("create", "pending", {status: "pending", statusReason: "create"});
    await assertSucceeds(cancel());
  });

  test("in maintenance nothing is sent or cancelled", async () => {
    await seedRequest("suspend", "pending");
    await seed((db) => db.doc("system_config/web_portal").set({maintenance: true}));
    await assertFails(send("sup", "delete"));
    await assertFails(lost("sup"));
    await assertFails(as("sup").doc(`${CO}/requests/r1`).update(cancelled()));
  });
});
