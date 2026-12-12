/**
 * TAS-681: after sign-in the app reads the delegate's copies in every chain
 * again (refreshDelegateProfiles: collectionGroup('delegates') where
 * phoneNumber in the phone's variants). TAS-674 compacts the claims of a
 * delegate in many chains: orgIds, companyIds, delegateIds go first, phones
 * last. This pins which compact claims still let that query through.
 * Project demo only.
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require("./_rules_testing");
const {collectionGroup, getDocs, query, where} = require("firebase/firestore");

const PROJECT_ID = "demo-tas681";
const PHONE = "01011111111";
// egyptianPhoneVariants(PHONE) in the app (delegate_login_validator.dart).
const VARIANTS = [
  PHONE,
  "1011111111",
  "201011111111",
  "+201011111111",
  "00201011111111",
  "+201011111111",
  "00201011111111",
].filter((v, i, all) => all.indexOf(v) === i);

const base = {
  role: "delegate",
  delegateId: "del-a",
  orgId: "o1",
  companyId: "c1",
  firebase: {sign_in_provider: "custom"},
};

describe("TAS-681 chain list refresh with compact claims", () => {
  let env;
  const as = (claims) => env.authenticatedContext("del-a", claims).firestore();
  const refresh = (claims) => getDocs(query(
    collectionGroup(as(claims), "delegates"),
    where("phoneNumber", "in", VARIANTS),
  ));

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
    });
  });
  after(async () => env.cleanup());
  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const [org, id] of [["o1", "del-a"], ["o2", "del-b"], ["o3", "del-c"]]) {
        await db.doc(`organizations/${org}/companies/c1/delegates/${id}`).set({
          uid: id, organizationUID: org, companyUID: "c1", status: "active", phoneNumber: PHONE,
        });
      }
    });
  });

  test("full claims: the phone query reads every chain", () =>
    assertSucceeds(refresh({
      ...base,
      orgIds: ["o1", "o2", "o3"],
      companyIds: ["c1"],
      delegateIds: ["del-a", "del-b", "del-c"],
      phones: VARIANTS,
    })));

  test("compact claims (no orgIds / companyIds / delegateIds), phones kept: still reads", () =>
    assertSucceeds(refresh({...base, phones: VARIANTS})));

  // Known limit: when even phones is dropped (claims still over 900 bytes),
  // the server refuses this query on every refresh. The app then keeps the
  // saved list (TAS-681 merge), but it is not refreshed from the server
  // until the next sign-in.
  test("phones dropped too: the server refuses (the saved list stays)", () =>
    assertFails(refresh({...base})));
});
