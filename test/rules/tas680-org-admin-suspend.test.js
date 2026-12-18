/**
 * TAS-680 let the chain admin flip a delegate's status from the client
 * (orgAdminStatusFlipOk). TAS-797 (user decision 2026-12-10, «نشيلها من
 * الديف دلوقتي») removed it: the chain admin now suspends / re-activates only
 * through setDelegateAccountStatus (web) and setDelegateHold (app), both
 * Admin SDK, so a direct client write of status is denied for every chain
 * admin, in every chain (the free base chain too). Writes that leave status,
 * statusReason and isActive alone (rejecting an activate request) still pass,
 * and super admin / technical support keep their path. Fake data only.
 *
 * npm run test:rules:tas680
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc, writeBatch, increment, serverTimestamp} = require("firebase/firestore");

const ORG = "seed-fake-tas680-org";
const OTHER = "seed-fake-tas680-org-b";
const FREE = "seed-fake-tas680-free";
const CO = "seed-fake-tas680-co";
const STAFF = {firebase: {sign_in_provider: "password"}};

const users = {
  oa: {role: "organization-admin", organizationUID: ORG},
  oaUnderscore: {role: "organization_admin", organizationUID: ORG},
  oaOther: {role: "organization-admin", organizationUID: OTHER},
  ca: {role: "company-admin", organizationUID: ORG, companyUID: CO},
  hr: {role: "hr", organizationUID: ORG, companyUID: CO},
  mk: {role: "marketing", organizationUID: ORG},
  sa: {role: "super-admin"},
  ts: {role: "technical-support"},
  oaFree: {role: "organization-admin", organizationUID: FREE},
};

const base = {
  fullName: "fake tas680", phoneNumber: "01500068000", organizationUID: ORG, companyUID: CO,
  position: "Promoter", fake: true,
};
const docs = {
  susp: {...base, status: "suspended", statusReason: "suspend"},
  act: {...base, status: "active"},
  sub: {...base, status: "suspended", statusReason: "subscription_expired"},
  subHold: {...base, status: "suspended", statusReason: "suspend", holds: {subscription_expired: {at: 1}}},
  adminHold: {...base, status: "suspended", statusReason: "suspend", holds: {admin_suspend: {at: 1}}},
  pend: {...base, status: "pending"},
  bcr: {...base, status: "suspended", statusReason: "billing_cycle_reset"},
  subCase: {...base, status: "suspended", statusReason: "Subscription-Expired"},
  bcrCase: {...base, status: "suspended", statusReason: "Billing-Cycle-Reset"},
  bcrHold: {...base, status: "suspended", statusReason: "suspend", holds: {billing_cycle_reset: {at: 1}}},
};

let env;
const as = (uid) => env.authenticatedContext(uid, STAFF).firestore();
const path = (id) => `organizations/${ORG}/companies/${CO}/delegates/${id}`;
const freePath = (id) => `organizations/${FREE}/companies/${CO}/delegates/${id}`;
const activateFree = (db, id) => updateDoc(doc(db, freePath(id)), {status: "active", statusReason: "activate",
  latestRequestId: null, pendingAction: null, updatedAt: serverTimestamp(), updatedBy: "x"});

// The HR web's writes (tashil-web delegate-approval.service.ts).
const activate = (db, id) => {
  const b = writeBatch(db);
  b.update(doc(db, path(id)), {status: "active", statusReason: "activate", latestRequestId: null,
    pendingAction: null, updatedAt: serverTimestamp(), updatedBy: "x"});
  b.update(doc(db, `organizations/${ORG}/companies/${CO}`), {totalApprovedDelegates: increment(1)});
  return b.commit();
};
const suspend = (db, id) => updateDoc(doc(db, path(id)), {status: "suspended", statusReason: "suspend",
  latestRequestId: null, pendingAction: null, updatedAt: serverTimestamp(), updatedBy: "x"});

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas680",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
});
after(async () => env && env.cleanup());

beforeEach(async () => {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(users)) {
      await setDoc(doc(db, `users/${uid}`), {...u, fake: true, email: `${uid}@example.com`});
    }
    await setDoc(doc(db, `organizations/${ORG}`), {name: "org", fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {name: "co", organizationUID: ORG, fake: true});
    for (const [id, d] of Object.entries(docs)) await setDoc(doc(db, path(id)), d);
    await setDoc(doc(db, "config/subscriptions"), {freeChainOrgUids: [FREE]});
    await setDoc(doc(db, `organizations/${FREE}/companies/${CO}`), {name: "free co", organizationUID: FREE, fake: true});
    const f = {...base, organizationUID: FREE};
    await setDoc(doc(db, freePath("bcr")), {...f, status: "suspended", statusReason: "billing_cycle_reset"});
    await setDoc(doc(db, freePath("bcrHold")), {...f, status: "suspended", statusReason: "billing_cycle_reset",
      holds: {billing_cycle_reset: {at: 1}}});
    await setDoc(doc(db, freePath("sub")), {...f, status: "suspended", statusReason: "subscription_expired"});
  });
});

describe("chain admin: no direct status write (TAS-797)", () => {
  for (const uid of ["oa", "oaUnderscore"]) {
    test(`${uid} cannot activate a suspended delegate of its chain (web batch)`, async () => {
      await assertDeniedByRule(activate(as(uid), "susp"));
    });
    test(`${uid} cannot suspend an active delegate of its chain`, async () => {
      await assertDeniedByRule(suspend(as(uid), "act"));
    });
    test(`${uid} cannot activate when the only hold is admin_suspend`, async () => {
      await assertDeniedByRule(activate(as(uid), "adminHold"));
    });
  }
  test("cannot lift a subscription suspension (statusReason or holds)", async () => {
    await assertDeniedByRule(activate(as("oa"), "sub"));
    await assertDeniedByRule(activate(as("oa"), "subHold"));
  });
  test("cannot lift billing_cycle_reset or another spelling of subscription_expired", async () => {
    await assertDeniedByRule(activate(as("oa"), "bcr"));
    await assertDeniedByRule(activate(as("oa"), "subCase"));
    await assertDeniedByRule(activate(as("oa"), "bcrHold"));
  });
  test("cannot write status or statusReason alone", async () => {
    await assertDeniedByRule(updateDoc(doc(as("oa"), path("susp")), {status: "active"}));
    await assertDeniedByRule(updateDoc(doc(as("oa"), path("act")), {status: "suspended"}));
    await assertDeniedByRule(updateDoc(doc(as("oa"), path("susp")), {statusReason: "activate"}));
  });
  test("cannot move a delegate to pending, or a pending one to active", async () => {
    await assertDeniedByRule(updateDoc(doc(as("oa"), path("act")), {status: "pending"}));
    await assertDeniedByRule(updateDoc(doc(as("oa"), path("pend")), {status: "active"}));
  });
  test("cannot change isActive", async () => {
    await assertDeniedByRule(updateDoc(doc(as("oa"), path("act")), {isActive: false}));
  });
  test("cannot act on another chain's delegate", async () => {
    await assertDeniedByRule(suspend(as("oaOther"), "act"));
    await assertDeniedByRule(updateDoc(doc(as("oaOther"), path("susp")), {status: "active"}));
  });
  test("still rejects an activate request without touching status (web master)", async () => {
    await assertSucceeds(updateDoc(doc(as("oa"), path("susp")), {latestRequestId: null, pendingAction: null,
      updatedAt: serverTimestamp(), updatedBy: "x"}));
  });
});

describe("free base chain: no direct status write either (TAS-797)", () => {
  test("its chain admin cannot re-activate after a billing-cycle reset from the client", async () => {
    await assertDeniedByRule(activateFree(as("oaFree"), "bcr"));
    await assertDeniedByRule(activateFree(as("oaFree"), "bcrHold"));
  });
  test("nor a subscription_expired suspension", async () => {
    await assertDeniedByRule(activateFree(as("oaFree"), "sub"));
  });
  test("another chain's admin cannot touch the free chain", async () => {
    await assertDeniedByRule(activateFree(as("oa"), "bcr"));
  });
});

// statusReason drives the server's legacy hold seeding (seedHoldsFromLegacyStatus): on dev it is
// already locked for everyone but global staff by TAS-666 (staffDelegateAccountFieldsOk). The
// production lock waits for TAS-792 (TAS-862); this pins the dev behaviour, any spelling.
describe("statusReason stays with global staff (TAS-666 lock, TAS-862)", () => {
  for (const uid of ["oa", "ca"]) {
    test(`${uid} cannot turn a money reason into suspend (any spelling)`, async () => {
      for (const id of ["sub", "bcr", "subCase", "bcrCase"]) {
        await assertDeniedByRule(updateDoc(doc(as(uid), path(id)), {statusReason: "suspend"}));
      }
    });
  }
  test("super admin and technical support still change statusReason", async () => {
    await assertSucceeds(updateDoc(doc(as("sa"), path("sub")), {statusReason: "suspend"}));
    await assertSucceeds(updateDoc(doc(as("ts"), path("bcr")), {statusReason: "suspend"}));
  });
});

describe("others unchanged", () => {
  for (const uid of ["ca", "hr", "mk"]) {
    test(`${uid} still cannot activate or suspend`, async () => {
      await assertDeniedByRule(updateDoc(doc(as(uid), path("susp")), {status: "active"}));
      await assertDeniedByRule(suspend(as(uid), "act"));
    });
  }
  test("super-admin still lifts a subscription suspension", async () => {
    await assertSucceeds(updateDoc(doc(as("sa"), path("sub")), {status: "active"}));
  });
  test("super-admin still suspends with a reason", async () => {
    await assertSucceeds(suspend(as("sa"), "act"));
  });
  test("technical support still moves status (techStatusMoveOk)", async () => {
    await assertSucceeds(updateDoc(doc(as("ts"), path("susp")), {status: "active", statusReason: "activate"}));
    await assertSucceeds(updateDoc(doc(as("ts"), path("act")), {status: "suspended", statusReason: "suspend"}));
  });
  test("technical support still cannot activate a pending delegate (techStatusMoveOk)", async () => {
    await assertDeniedByRule(updateDoc(doc(as("ts"), path("pend")), {status: "active"}));
  });
});
