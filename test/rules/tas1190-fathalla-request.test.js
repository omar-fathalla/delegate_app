/**
 * TAS-1190: the app's papers request to the base chain is the website's batch:
 * two reserved receipt codes, then the pending delegate and the request. The
 * documents are test/fixtures/fathalla_create_request.json, the same file the
 * Dart test compares the app's output with. Fake data only.
 *
 *   npm run test:rules:tas1190
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const assert = require("node:assert/strict");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {serverTimestamp} = require("firebase/firestore");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");

const fixture = require("../fixtures/fathalla_create_request.json");
const CO = "organizations/base/companies/co1";

const real = (v) => v === "<ts>" ? serverTimestamp()
  : v && typeof v === "object" ? Object.fromEntries(Object.entries(v).map(([k, x]) => [k, real(x)])) : v;
// serverTimestamp() is not allowed inside an array.
const docs = (list) => list.map((d) => d.uploadedAt ? {...d, uploadedAt: new Date()} : d);
const delegate = (by) => ({
  ...real({...fixture.delegate, documents: null, allReceiptCodes: null}),
  documents: docs(fixture.delegate.documents),
  allReceiptCodes: fixture.delegate.allReceiptCodes,
  createdBy: by, updatedBy: by,
});
const request = (by, extra = {}) => ({...real(fixture.request), requestedBy: by, ...extra});
const code = (c, extra = {}) => ({
  receiptCode: c, requestId: fixture.request.uid, delegateUID: fixture.delegate.uid,
  companyUID: "co1", organizationUID: "base", companyName: "fake co", organizationName: "fathalla fake",
  reservedBy: "sup", source: "app", status: "reserved", createdAt: serverTimestamp(), ...extra,
});

const USERS = {
  // Their own chain is not the base chain: the usual app supervisor.
  sup: {role: "supervisor", organizationUID: "chainA", companyUID: "co1"},
  admin: {role: "company-admin", organizationUID: "chainA", companyUID: "co1"},
  hr: {role: "hr", organizationUID: "chainA", companyUID: "co1"},
  otherSup: {role: "supervisor", organizationUID: "base", companyUID: "co2"},
  otherChain: {role: "organization-admin", organizationUID: "chainA", companyUID: ""},
};

describe("the app's papers request to the base chain", () => {
  let env;
  const as = (uid) => env.authenticatedContext(uid, {
    firebase: {sign_in_provider: "password"}, ...USERS[uid],
  }).firestore();
  const batch = (uid, extra) => {
    const db = as(uid);
    const b = db.batch();
    b.set(db.doc(`${CO}/delegates/${fixture.delegate.uid}`), delegate(uid));
    b.set(db.doc(`${CO}/requests/${fixture.request.uid}`), request(uid, extra));
    return b.commit();
  };
  const seed = (fn) => env.withSecurityRulesDisabled((ctx) => fn(ctx.firestore()));

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tas1190",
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
    });
  });

  for (const uid of ["sup", "admin", "hr"]) {
    test(`${uid} of another chain sends the whole batch for their company`, async () => {
      const db = as(uid);
      await assertSucceeds(db.doc(`${CO}/requests/${fixture.request.uid}`).get());
      await assertSucceeds(db.doc("system_config/web_portal").get());
      await assertSucceeds(db.runTransaction(async (tx) => {
        const refs = ["11901", "11902"].map((c) => db.doc(`used_receipt_codes/${c}`));
        for (const r of refs) await tx.get(r);
        refs.forEach((r) => tx.set(r, code(r.id, {reservedBy: uid})));
      }));
      await assertSucceeds(batch(uid));
    });
  }

  for (const uid of ["otherSup", "otherChain"]) {
    test(`${uid} cannot send for this company`, async () => {
      await assertFails(as(uid).doc("used_receipt_codes/11901").set(code("11901")));
      await assertFails(batch(uid));
    });
  }

  test("a supervisor cannot create an already approved request", async () => {
    await assertFails(batch("sup", {status: "approved"}));
  });

  test("a code another request holds is not taken over; our own is given back", async () => {
    await seed((db) => db.doc("used_receipt_codes/11901").set(code("11901", {requestId: "other"})));
    await assertFails(as("sup").doc("used_receipt_codes/11901").set(code("11901")));
    await assertSucceeds(as("sup").doc("used_receipt_codes/11902").set(code("11902")));
    await assertSucceeds(as("sup").doc("used_receipt_codes/11902").delete());
  });

  test("in maintenance the whole batch is refused, and the codes can be given back", async () => {
    await seed(async (db) => {
      await db.doc("used_receipt_codes/11901").set(code("11901"));
      await db.doc("system_config/web_portal").set({maintenance: true});
    });
    await assertFails(batch("sup"));
    await seed(async (db) => {
      const d = await db.doc(`${CO}/delegates/${fixture.delegate.uid}`).get();
      if (d.exists) throw new Error("the delegate was written without its request");
    });
    await assertSucceeds(as("sup").doc("used_receipt_codes/11901").delete());
  });

  // TAS-1193: the same uid already has a copy in another chain of the company.
  describe("a delegate who already works in the company", () => {
    const UID = fixture.delegate.uid;
    const marked = (uid) => {
      const db = as(uid);
      const b = db.batch();
      b.set(db.doc(`${CO}/delegates/${UID}`), {...delegate(uid), existingDelegate: true});
      b.set(db.doc(`${CO}/requests/${fixture.request.uid}`), request(uid));
      return b.commit();
    };
    beforeEach(() => seed((db) => db.doc(`organizations/chainA/companies/co1/delegates/${UID}`).set({
      uid: UID, companyUID: "co1", organizationUID: "chainA", status: "active", baseChainExcluded: true,
    })));

    for (const uid of ["sup", "admin", "hr"]) {
      test(`${uid} sends the papers with the same uid`, async () => {
        const db = as(uid);
        // What the app reads first.
        await assertSucceeds(db.doc(`${CO}/delegates/${UID}`).get());
        await assertSucceeds(db.collection(`${CO}/requests`).where("targetDelegateId", "==", UID).get());
        await assertSucceeds(db.doc(`organizations/chainA/companies/co1/delegates/${UID}`).get());
        await assertSucceeds(marked(uid));
      });
    }

    // TAS-1202: the app writes the copy and the request in one transaction
    // that stops when the copy is there.
    describe("two people of the company send at once", () => {
      const SENT = new Error("sent by other");
      const tx = (uid, requestId, {wait, stamp} = {}) => {
        const db = as(uid);
        const copy = db.doc(`${CO}/delegates/${UID}`);
        return db.runTransaction(async (t) => {
          if ((await t.get(copy)).exists) throw SENT;
          if (wait) await wait();
          t.set(copy, {...delegate(uid), existingDelegate: true});
          t.set(db.doc(`${CO}/requests/${requestId}`), request(uid, {uid: requestId}));
        }).then(async () => {
          if (stamp) await seed((d) => d.doc(`${CO}/delegates/${UID}`).update({delegateSource: "web"}));
        });
      };
      const left = async () => {
        let out;
        await seed(async (db) => {
          out = [(await db.collection(`${CO}/requests`).get()).docs.map((d) => d.id),
            (await db.doc(`${CO}/delegates/${UID}`).get()).data().createdBy];
        });
        return out;
      };

      for (const stamp of [false, true]) {
        test(`one request, same national ID (stamped by the server: ${stamp})`, async () => {
          // Both have read «no copy» before either writes.
          let waiting = 0;
          let open;
          const gate = new Promise((r) => { open = r; });
          const wait = () => { if (++waiting >= 2) open(); return gate; };
          const ends = await Promise.allSettled([
            tx("sup", "r-sup", {wait, stamp}), tx("admin", "r-admin", {wait, stamp}),
          ]);
          const won = ends.findIndex((e) => e.status === "fulfilled");
          assert.deepEqual(ends.map((e) => e.status).sort(), ["fulfilled", "rejected"]);
          const uid = ["sup", "admin"][won];
          assert.deepEqual(await left(), [[`r-${uid}`], uid]);
        });
      }

      test("the second one stops at the read", async () => {
        await assertSucceeds(tx("sup", "r-sup"));
        await assert.rejects(tx("hr", "r-hr"), SENT);
        assert.deepEqual(await left(), [["r-sup"], "sup"]);
      });

      test("a plain batch would have made two requests", async () => {
        await assertSucceeds(tx("sup", "r-sup"));
        await assertSucceeds(marked("admin"));
        assert.equal((await left())[0].length, 2);
      });
    });

    test("another company's supervisor cannot", async () => {
      await assertFails(marked("otherSup"));
    });

    for (const [status, statusReason] of [["active", "approved"], ["suspended", "suspend"], ["pending", "create"]]) {
      test(`a ${status} copy that is already there is not written over`, async () => {
        await seed((db) => db.doc(`${CO}/delegates/${UID}`).set({
          ...fixture.delegate, documents: [], status, statusReason, nationalityID: "29901010199999",
        }));
        await assertFails(marked("sup"));
      });
    }

    test("the company removes its own waiting copy, never an approved one", async () => {
      await assertSucceeds(marked("sup"));
      await seed((db) => db.doc(`${CO}/delegates/${UID}`).update({status: "active", statusReason: "approved"}));
      await assertFails(as("sup").doc(`${CO}/delegates/${UID}`).delete());
      await seed((db) => db.doc(`${CO}/delegates/${UID}`).update({status: "pending", statusReason: "create"}));
      await assertSucceeds(as("sup").doc(`${CO}/delegates/${UID}`).delete());
    });
  });
});
