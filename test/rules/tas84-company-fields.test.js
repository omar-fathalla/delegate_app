/**
 * TAS-84: a company's own admin cannot change billing, counters, the
 * approval status or the chain link on its company doc (DevTools edits).
 * TAS-478: nor its documents and their numbers - those go on a
 * companyRequest and approveCompanyRequest applies them (TAS-312).
 * The org admin and global staff keep doing those. Fake data only.
 * TAS-524: nobody writes the private fields on the company doc any more
 * (they move to private/profile, read by super admin / tech support only).
 *
 * npm run test:rules:tas84
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, getDoc, setDoc, updateDoc, deleteDoc, serverTimestamp, increment} = require("firebase/firestore");

const ORG = "seed-fake-tas84-org";
const CO = "seed-fake-tas84-co";
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas84",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "users/admin-a"), {role: "company-admin", organizationUID: ORG, companyUID: CO, fake: true});
    await setDoc(doc(db, "users/orgadmin"), {role: "organization-admin", organizationUID: ORG, fake: true});
    await setDoc(doc(db, "users/superadmin"), {role: "super-admin", fake: true});
    await setDoc(doc(db, "users/hr-a"), {role: "hr", organizationUID: ORG, companyUID: CO, fake: true});
    await setDoc(doc(db, "users/acc-a"), {role: "accountant", organizationUID: ORG, companyUID: CO, fake: true});
    await setDoc(doc(db, "users/tech"), {role: "technical-support", fake: true});
    await setDoc(doc(db, "users/orgadmin-b"), {role: "organization-admin", organizationUID: `${ORG}-b`, fake: true});
    await setDoc(doc(db, "users/del-a"), {role: "delegate", organizationUID: ORG, companyUID: CO, fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}/private/profile`), {
      commercialRegisterNumber: "CR-0", phone: "01000000099", fake: true,
    });
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {
      name: "Fake", status: "Action Required", deferredPayment: 500, hasDeferredPayment: true,
      totalApprovedDelegates: 3, admins: 1, organizationUID: ORG, fake: true,
      commercialRegisterNumber: "CR-1", taxCardNumber: "TC-1",
      documentUrls: {commercialRegister: "old-cr", taxCard: "old-tc"},
    });
  });
});
after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const co = (db) => doc(db, `organizations/${ORG}/companies/${CO}`);
// Delegates carry role 'delegate' in their token (delegateLoginV2).
const asDelegate = (uid) => env.authenticatedContext(uid, {role: "delegate"}).firestore();

describe("company admin on its own company doc", () => {
  test("TAS-1185: a company admin cannot move the dates that decide the delegate price", async () => {
    for (const field of ["periodStartedAt", "createdAt"]) {
      await assertDeniedByRule(updateDoc(co(as("admin-a")), {[field]: new Date("2026-01-01"), updatedAt: serverTimestamp()}));
    }
  });

  test("cannot clear its debt", () => assertDeniedByRule(updateDoc(co(as("admin-a")), {deferredPayment: 0, hasDeferredPayment: false})));
  test("cannot bump counters", () => assertDeniedByRule(updateDoc(co(as("admin-a")), {totalApprovedDelegates: increment(10)})));
  test("cannot self-approve", () => assertDeniedByRule(updateDoc(co(as("admin-a")), {status: "Approved"})));
  test("cannot move chain", () => assertDeniedByRule(updateDoc(co(as("admin-a")), {organizationUID: "other-org"})));
  test("cannot create or delete company docs", async () => {
    await assertDeniedByRule(setDoc(doc(as("admin-a"), `organizations/${ORG}/companies/${CO}-new`), {name: "x"}));
    await assertDeniedByRule(deleteDoc(co(as("admin-a"))));
  });
  // TAS-478: the documents go on a companyRequest (web updateCompanyDocuments$
  // since TAS-312), never straight onto the company doc.
  test("cannot write its documentUrls (whole map or one key)", async () => {
    await assertDeniedByRule(updateDoc(co(as("admin-a")), {
      documentUrls: {commercialRegister: "x", taxCard: "y"}, updatedAt: serverTimestamp(),
    }));
    await assertDeniedByRule(updateDoc(co(as("admin-a")), {"documentUrls.taxCard": "y"}));
  });
  test("cannot write its commercial register number", () =>
    assertDeniedByRule(updateDoc(co(as("admin-a")), {commercialRegisterNumber: "123", updatedAt: serverTimestamp()})));
  test("cannot write its tax card number", () =>
    assertDeniedByRule(updateDoc(co(as("admin-a")), {taxCardNumber: "456", updatedAt: serverTimestamp()})));
  test("still renames the company", async () => {
    await assertSucceeds(updateDoc(co(as("admin-a")), {name: "Fake Renamed"}));
  });
  test("TAS-522: never changes the status (no resubmit any more)", async () => {
    // The seed is "Action Required": every one of these is a real change.
    await assertDeniedByRule(updateDoc(co(as("admin-a")), {status: "Suspended", updatedAt: serverTimestamp()}));
    await assertDeniedByRule(updateDoc(co(as("admin-a")), {status: "Pending", updatedAt: serverTimestamp()}));
    await assertDeniedByRule(updateDoc(co(as("admin-a")), {status: "Active", updatedAt: serverTimestamp()}));
  });
});

describe("other company staff cannot edit the company doc", () => {
  test("HR and accountant are denied the documents", async () => {
    await assertDeniedByRule(updateDoc(co(as("hr-a")), {"documentUrls.taxCard": "y"}));
    await assertDeniedByRule(updateDoc(co(as("acc-a")), {taxCardNumber: "456"}));
  });
});

describe("org admin keeps the billing and approval writes", () => {
  test("clears deferred payment and approves", async () => {
    await assertSucceeds(updateDoc(co(as("orgadmin")), {deferredPayment: 0, hasDeferredPayment: false, updatedAt: serverTimestamp()}));
    await assertSucceeds(updateDoc(co(as("orgadmin")), {totalApprovedDelegates: increment(1)}));
  });
  // TAS-524 (was TAS-478 "org admin and super admin still write them"):
  // the private fields never go on the company doc, not even from them.
  test("org admin and super admin no longer write the private fields (TAS-524)", async () => {
    await assertDeniedByRule(updateDoc(co(as("orgadmin")), {
      commercialRegisterNumber: "CR-2", taxCardNumber: "TC-2",
      documentUrls: {commercialRegister: "new-cr", taxCard: "new-tc"}, updatedAt: serverTimestamp(),
    }));
    await assertDeniedByRule(updateDoc(co(as("superadmin")), {"documentUrls.taxCard": "sa-tc", taxCardNumber: "TC-3"}));
    await assertDeniedByRule(updateDoc(co(as("superadmin")), {phone: "01000000098"}));
    await assertDeniedByRule(updateDoc(co(as("orgadmin")), {email: "x@tashil-dev.test"}));
  });
});

describe("TAS-524: private company fields", () => {
  const priv = (db) => doc(db, `organizations/${ORG}/companies/${CO}/private/profile`);
  const fresh = (db, id) => doc(db, `organizations/${ORG}/companies/${id}`);
  const base = {name: "Fake New Co", organizationUID: ORG, status: "Active", fake: true};

  test("super admin and tech support read private/profile", async () => {
    await assertSucceeds(getDoc(priv(as("superadmin"))));
    await assertSucceeds(getDoc(priv(as("tech"))));
  });
  test("nobody else reads it (same chain, other chain, company, delegate)", async () => {
    for (const uid of ["orgadmin", "orgadmin-b", "admin-a", "hr-a"]) {
      await assertDeniedByRule(getDoc(priv(as(uid))));
    }
    await assertDeniedByRule(getDoc(priv(asDelegate("del-a"))));
  });
  test("no client writes it, not even the super admin", async () => {
    await assertDeniedByRule(setDoc(priv(as("superadmin")), {phone: "1"}));
    await assertDeniedByRule(setDoc(priv(as("orgadmin")), {phone: "1"}, {merge: true}));
  });
  test("create with any private field is denied, even for the super admin", async () => {
    for (const [k, v] of [["documentUrls", {taxCard: "u"}], ["commercialRegisterNumber", "1"],
      ["taxCardNumber", "2"], ["phone", "01000000097"], ["email", "c@tashil-dev.test"]]) {
      await assertDeniedByRule(setDoc(fresh(as("superadmin"), `tas524-sa-${k}`), {...base, [k]: v}));
      await assertDeniedByRule(setDoc(fresh(as("orgadmin"), `tas524-oa-${k}`), {...base, [k]: v}));
    }
    await assertSucceeds(setDoc(fresh(as("orgadmin"), "tas524-clean"), base));
  });
  test("an update to another field passes on a doc that still holds old values", async () => {
    // The seed doc still has commercialRegisterNumber / taxCardNumber / documentUrls.
    await assertSucceeds(updateDoc(co(as("orgadmin")), {deferredPayment: 0, updatedAt: serverTimestamp()}));
    await assertSucceeds(updateDoc(co(as("superadmin")), {name: "Fake SA Renamed"}));
  });
  test("the company doc stays readable from another chain (.exists, template)", async () => {
    await assertSucceeds(getDoc(co(as("orgadmin-b"))));
    await assertSucceeds(getDoc(co(asDelegate("del-a"))));
  });
});

describe("TAS-522: a company is created Active", () => {
  const fresh = (db, id) => doc(db, `organizations/${ORG}/companies/${id}`);
  const base = {name: "Fake New Co", organizationUID: ORG, fake: true};
  test("the org admin creates it Active, never Pending", async () => {
    await assertSucceeds(setDoc(fresh(as("orgadmin"), "tas522-active"), {...base, status: "Active"}));
    await assertDeniedByRule(setDoc(fresh(as("orgadmin"), "tas522-pending"), {...base, status: "Pending"}));
    await assertDeniedByRule(setDoc(fresh(as("orgadmin"), "tas522-nostatus"), base));
  });
  test("the app's chain-join approval spellings pass (chainRecordStatus)", async () => {
    for (const st of ["active", "Approved", "approved", "ACTIVE", "APPROVED"]) {
      await assertSucceeds(setDoc(fresh(as("orgadmin"), `tas522-${st}`), {...base, status: st}));
    }
    for (const st of ["Action Required", "Rejected", "pending"]) {
      await assertDeniedByRule(setDoc(fresh(as("orgadmin"), `tas522-no-${st}`), {...base, status: st}));
    }
  });
  test("a company admin cannot create a company", async () => {
    await assertDeniedByRule(setDoc(fresh(as("admin-a"), "tas522-ca"), {...base, status: "Active"}));
  });
  test("the org admin can still suspend or reactivate it", async () => {
    await assertSucceeds(updateDoc(co(as("orgadmin")), {status: "Suspended", updatedAt: serverTimestamp()}));
    await assertSucceeds(updateDoc(co(as("orgadmin")), {status: "Active", updatedAt: serverTimestamp()}));
  });
});
