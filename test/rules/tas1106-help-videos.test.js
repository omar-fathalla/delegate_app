/**
 * TAS-1106: system_config/help_videos («شرح التطبيق») and the shared «new
 * guide video» notifications. Queries match the app's
 * (notification_remote_data_source.dart). Fake data only.
 *
 * npm run test:rules:tas1106-help-videos
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {arrayUnion, collection, doc, getDoc, getDocs, limit, query, setDoc, updateDoc, where} = require("firebase/firestore");

const PATH = "system_config/help_videos";
let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas1106",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    await setDoc(doc(db, "users/sa"), {role: "super_admin", fake: true});
    await setDoc(doc(db, "users/hr"), {role: "hr", organizationUID: "o1", companyUID: "c1", fake: true});
    await setDoc(doc(db, "users/sup"), {role: "supervisor", organizationUID: "o1", companyUID: "c1", fake: true});
    await setDoc(doc(db, PATH), {videos: []});
    await setDoc(doc(db, "system_config/other"), {x: 1});
    for (const [id, delegateUid] of [["hv_d", "delegates"], ["hv_s", "supervisor"]]) {
      await setDoc(doc(db, `notifications/${id}`), {delegateUid, type: "help_video", title: "t", body: "b", isRead: false});
    }
  });
});

after(async () => env && env.cleanup());

const DELEGATE = {role: "delegate", delegateId: "d1", orgId: "o1"};
const db = (uid, token) => env.authenticatedContext(uid, token).firestore();
const list = (d, target) => getDocs(query(collection(d, "notifications"),
  where("delegateUid", "==", target), where("type", "==", "help_video"), limit(200)));

describe("system_config/help_videos", () => {
  test("a delegate, a supervisor and HR read it", async () => {
    await assertSucceeds(getDoc(doc(db("d1", DELEGATE), PATH)));
    await assertSucceeds(getDoc(doc(db("sup"), PATH)));
    await assertSucceeds(getDoc(doc(db("hr"), PATH)));
  });
  test("signed out, or signed in without a role, cannot", async () => {
    await assertFails(getDoc(doc(env.unauthenticatedContext().firestore(), PATH)));
    await assertFails(getDoc(doc(db("stranger"), PATH)));
  });
  test("only a super admin writes it", async () => {
    await assertSucceeds(setDoc(doc(db("sa"), PATH), {videos: []}));
    for (const d of [db("d1", DELEGATE), db("sup"), db("hr"), db("stranger")]) {
      await assertFails(setDoc(doc(d, PATH), {videos: []}));
    }
  });
  test("a doc that is not listed stays closed, for a super admin too", async () => {
    await assertFails(getDoc(doc(db("d1", DELEGATE), "system_config/other")));
    await assertFails(getDoc(doc(db("sa"), "system_config/other")));
    await assertFails(setDoc(doc(db("sa"), "system_config/other"), {x: 2}));
  });
});

describe("new guide video notifications", () => {
  test("a delegate lists the delegates' ones and marks one read for itself only", async () => {
    const d = db("d1", DELEGATE);
    await assertSucceeds(list(d, "delegates"));
    await assertSucceeds(updateDoc(doc(d, "notifications/hv_d"), {readBy: arrayUnion("d1")}));
    await assertFails(updateDoc(doc(d, "notifications/hv_d"), {isRead: true}));
    await assertFails(list(d, "supervisor"));
  });
  test("a company supervisor lists the supervisors' ones and marks one read", async () => {
    const d = db("sup");
    await assertSucceeds(list(d, "supervisor"));
    await assertSucceeds(updateDoc(doc(d, "notifications/hv_s"), {readBy: arrayUnion("sup")}));
    await assertFails(updateDoc(doc(d, "notifications/hv_s"), {isRead: true}));
  });
});
