/**
 * TAS-51 (rest): what was left after the staff part (#494).
 * - A delegate notifies one person only (its company supervisors or one uid),
 *   never a broadcast.
 * - Company notifications (nested): delegates no longer edit them; company
 *   staff only flip the read flags.
 * - Shared notifications are read / hidden per user (readBy / deletedBy with
 *   the caller's own ids); isRead on a shared doc is refused.
 * Every deny must come from a rule, not the 1000-expression budget.
 * Fake data only.
 *
 * npm run test:rules:tas51-rest
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, getDoc, updateDoc, addDoc, collection, serverTimestamp, arrayUnion} = require("firebase/firestore");

const ORG = "seed-fake-tas51r-org";
const CO = "seed-fake-tas51r-co";
const CO_B = "seed-fake-tas51r-co-b";

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas51-rest",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "users/admin-a"), {role: "company-admin", organizationUID: ORG, companyUID: CO, fake: true});
    await setDoc(doc(db, "users/admin-b"), {role: "company-admin", organizationUID: ORG, companyUID: CO_B, fake: true});
    await setDoc(doc(db, "users/hr-a"), {role: "hr", organizationUID: ORG, companyUID: CO, fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}/notifications/cn1`), {
      message: "Fake", read: false, companyUID: CO, fake: true,
    });
    await setDoc(doc(db, "notifications/shared-all"), {
      delegateUid: "all", title: "Fake", isRead: false, readBy: ["someone-else"], deletedBy: [], fake: true,
    });
    await setDoc(doc(db, "notifications/own-del"), {
      delegateUid: "del-a", title: "Fake", isRead: false, companyUID: CO, fake: true,
    });
  });
});

after(async () => env && env.cleanup());

const as = (uid) => env.authenticatedContext(uid).firestore();
const delegate = (uid = "del-a") => env.authenticatedContext(uid, {
  role: "delegate", orgId: ORG, companyId: CO, delegateId: uid,
}).firestore();

const delegateNotif = (over) => ({
  title: "Fake", body: "b", type: "attendance_check_in", isRead: false, read: false,
  deletedBy: [], companyId: CO, companyUID: CO, organizationId: ORG, organizationUID: ORG,
  createdBy: "del-a", createdAt: serverTimestamp(), ...over,
});

describe("delegate creates", () => {
  test("delegate notifies its company supervisors (attendance / tracking)", async () => {
    await assertSucceeds(addDoc(collection(delegate(), "notifications"),
      delegateNotif({delegateUid: `supervisor_${CO}`})));
  });
  test("delegate notifies its own supervisor by uid (leave request)", async () => {
    await assertSucceeds(addDoc(collection(delegate(), "notifications"),
      delegateNotif({delegateUid: "SupervisorUid0000000000000001"})));
  });
  for (const target of ["all", "delegates", `delegates_${CO}`, `company_${CO}`, `supervisor_${CO_B}`,
    "all_company_supervisors", "organizationAdmin", "super-admin", "marketing", "role_super_admin"]) {
    test(`delegate cannot broadcast to ${target}`, async () => {
      await assertDeniedByRule(addDoc(collection(delegate(), "notifications"), delegateNotif({delegateUid: target})));
    });
  }
});

describe("company notifications (nested)", () => {
  const ref = (db) => doc(db, `organizations/${ORG}/companies/${CO}/notifications/cn1`);
  test("company admin marks one read (web markAsRead$)", async () => {
    await assertSucceeds(updateDoc(ref(as("admin-a")), {read: true}));
  });
  test("company admin cannot rewrite its content", async () => {
    await assertDeniedByRule(updateDoc(ref(as("admin-a")), {message: "changed"}));
  });
  test("another company's admin cannot touch it", async () => {
    await assertDeniedByRule(updateDoc(ref(as("admin-b")), {read: true}));
  });
  test("a delegate of the company can no longer edit it", async () => {
    await assertDeniedByRule(updateDoc(ref(delegate()), {read: true}));
    await assertDeniedByRule(updateDoc(ref(delegate()), {message: "changed"}));
  });
});

describe("shared notifications are per user", () => {
  test("staff marks a shared notification read for itself (readBy)", async () => {
    await assertSucceeds(updateDoc(doc(as("hr-a"), "notifications/shared-all"), {readBy: arrayUnion("hr-a")}));
  });
  test("staff cannot mark a shared notification read for everyone", async () => {
    await assertDeniedByRule(updateDoc(doc(as("hr-a"), "notifications/shared-all"), {isRead: true}));
  });
  test("cannot add someone else to readBy / deletedBy, or remove them", async () => {
    await assertDeniedByRule(updateDoc(doc(as("hr-a"), "notifications/shared-all"), {readBy: arrayUnion("victim")}));
    await assertDeniedByRule(updateDoc(doc(as("hr-a"), "notifications/shared-all"), {readBy: []}));
    await assertDeniedByRule(updateDoc(doc(as("hr-a"), "notifications/shared-all"), {deletedBy: arrayUnion("01000000000")}));
  });
  test("staff hides a shared notification for itself (deletedBy, merge)", async () => {
    await assertSucceeds(setDoc(doc(as("hr-a"), "notifications/shared-all"), {deletedBy: arrayUnion("hr-a")}, {merge: true}));
  });
  test("delegate still marks its own notification read and hides it", async () => {
    await assertSucceeds(updateDoc(doc(delegate(), "notifications/own-del"), {readBy: arrayUnion("del-a")}));
    await assertSucceeds(updateDoc(doc(delegate(), "notifications/own-del"), {isRead: true, readAt: serverTimestamp()}));
    await assertSucceeds(setDoc(doc(delegate(), "notifications/own-del"), {deletedBy: arrayUnion("del-a")}, {merge: true}));
  });
  test("delegate cannot rewrite its own notification's content", async () => {
    await assertDeniedByRule(updateDoc(doc(delegate(), "notifications/own-del"), {title: "changed"}));
  });
});

// TAS-661: the app's delete is `set({deletedBy: arrayUnion(ids)}, merge)`
// with ids = {delegate.uid, DelegateIdentity.current()}. The rules take it
// only when every id is the caller's own (auth uid or delegateId claim); a
// different uid refuses the whole write, which the app now reports.
describe("TAS-661: deletedBy delete (the app's exact write)", () => {
  const seedOwn = async (id, delegateUid) => env.withSecurityRulesDisabled(async (ctx) => {
    await setDoc(doc(ctx.firestore(), `notifications/${id}`), {
      delegateUid, title: "Fake", isRead: false, companyUID: CO, fake: true,
    });
  });
  const claimDelegate = (authUid, delegateId) => env.authenticatedContext(authUid, {
    role: "delegate", orgId: ORG, companyId: CO, delegateId,
  }).firestore();

  test("deletedBy with the caller's own uid is allowed", async () => {
    await seedOwn("tas661-own", "del-a");
    await assertSucceeds(setDoc(doc(delegate(), "notifications/tas661-own"),
      {deletedBy: arrayUnion("del-a")}, {merge: true}));
  });
  test("auth uid + delegateId claim together (TAS-28) is allowed", async () => {
    await seedOwn("tas661-claim", "seed-fake-tas661-del");
    await assertSucceeds(setDoc(doc(claimDelegate("auth-tas661", "seed-fake-tas661-del"), "notifications/tas661-claim"),
      {deletedBy: arrayUnion("seed-fake-tas661-del", "auth-tas661")}, {merge: true}));
  });
  test("deletedBy with a different uid is denied", async () => {
    await seedOwn("tas661-other", "del-a");
    await assertDeniedByRule(setDoc(doc(delegate(), "notifications/tas661-other"),
      {deletedBy: arrayUnion("del-other-chain")}, {merge: true}));
  });
  test("own uid + a different uid (stale delegate.uid) is denied as a whole", async () => {
    await seedOwn("tas661-mixed", "del-a");
    await assertDeniedByRule(setDoc(doc(delegate(), "notifications/tas661-mixed"),
      {deletedBy: arrayUnion("del-a", "del-other-chain")}, {merge: true}));
  });
  test("staff: own uid allowed, someone else's denied", async () => {
    await assertSucceeds(setDoc(doc(as("hr-a"), "notifications/shared-all"),
      {deletedBy: arrayUnion("hr-a")}, {merge: true}));
    await assertDeniedByRule(setDoc(doc(as("hr-a"), "notifications/shared-all"),
      {deletedBy: arrayUnion("admin-a")}, {merge: true}));
  });
});

// TAS-825: «تعليم الكل كمقروء» writes readBy alone on every notification the
// user sees, and isRead only on its own (the delegateUid query). readBy-only
// must pass on a shared doc, a phone_ doc and a privileged staff alert, where
// isRead is refused, so the separate readBy writes never fail on them.
describe("TAS-825: mark all read (the app's exact writes)", () => {
  before(async () => env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "notifications/tas825-shared"), {
      delegateUid: "all", title: "Fake", isRead: false, readBy: ["someone-else"], fake: true,
    });
    await setDoc(doc(db, "notifications/tas825-phone"), {
      delegateUid: "phone_01000000000", title: "Fake", isRead: false, fake: true,
    });
    await setDoc(doc(db, "notifications/tas825-priv"), {
      delegateUid: "del-a", type: "delegate_profile_edit", title: "Fake", isRead: false, fake: true,
    });
  }));

  test("readBy alone on a shared notification is allowed", async () => {
    await assertSucceeds(updateDoc(doc(as("hr-a"), "notifications/tas825-shared"), {readBy: arrayUnion("hr-a")}));
  });
  test("isRead on the same shared notification is refused", async () => {
    await assertDeniedByRule(updateDoc(doc(as("hr-a"), "notifications/tas825-shared"),
      {isRead: true, readAt: serverTimestamp()}));
  });
  test("readBy alone on a phone_ notification is allowed for the delegate", async () => {
    await assertSucceeds(updateDoc(doc(delegate(), "notifications/tas825-phone"), {readBy: arrayUnion("del-a")}));
  });
  // The app skips a doc whose readBy update and re-read are both refused:
  // that is what the rules answer for a doc deleted after the list loaded.
  test("a deleted notification: the readBy update and the read are both refused", async () => {
    await assertDeniedByRule(updateDoc(doc(as("hr-a"), "notifications/tas825-deleted"), {readBy: arrayUnion("hr-a")}));
    await assertDeniedByRule(getDoc(doc(as("hr-a"), "notifications/tas825-deleted")));
  });
  test("readBy alone on a privileged staff alert is allowed; isRead is refused", async () => {
    await assertSucceeds(updateDoc(doc(delegate(), "notifications/tas825-priv"), {readBy: arrayUnion("del-a")}));
    await assertDeniedByRule(updateDoc(doc(delegate(), "notifications/tas825-priv"),
      {isRead: true, readAt: serverTimestamp()}));
  });
});
