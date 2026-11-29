/**
 * TAS-523: organizations/{org}/companies/{co}/admins/{uid} holds the
 * supervisor's name and phone. Only global staff, the chain admin, this
 * company's staff, a delegate of this company (several companies / chains
 * via companyIds / orgIds) and the admin may read it. Another company's
 * delegate or staff in the same chain, and chain-wide marketing, may not.
 * Fake data only.
 *
 * npm run test:rules:tas523
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertFails} = require("./_rules_testing");
const {doc, getDoc, setDoc, collection, getDocs} = require("firebase/firestore");

const ORG = "seed-fake-tas523-org";
const ORG2 = "seed-fake-tas523-org2";
const CO = "seed-fake-tas523-co";
const CO2 = "seed-fake-tas523-co2";
const ADMIN_PATH = `organizations/${ORG}/companies/${CO}/admins/sup`;

const staff = {
  sup: {role: "company-admin", organizationUID: ORG, companyUID: CO},
  sa: {role: "super-admin"},
  ts: {role: "technical_support"},
  orgadmin: {role: "organization-admin", organizationUID: ORG},
  orgadmin2: {role: "organization-admin", organizationUID: ORG2},
  hr: {role: "hr", organizationUID: ORG, companyUID: CO},
  acc: {role: "accountant", organizationUID: ORG, companyUID: CO},
  bmm: {role: "branches-marketing-manager", organizationUID: ORG, companyUID: CO},
  hr2: {role: "hr", organizationUID: ORG, companyUID: CO2},
  acc2: {role: "accountant", organizationUID: ORG, companyUID: CO2},
  sup2: {role: "company-admin", organizationUID: ORG, companyUID: CO2},
  mkt: {role: "marketing", organizationUID: ORG},
  bmmOrg: {role: "branches-marketing-manager", organizationUID: ORG},
};

const delegateToken = (extra) => ({
  role: "delegate", firebase: {sign_in_provider: "custom"}, ...extra,
});

let env;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas523",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [uid, u] of Object.entries(staff)) await setDoc(doc(db, `users/${uid}`), {...u, fake: true});
    await setDoc(doc(db, `organizations/${ORG}`), {name: "سلسلة"});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO}`), {name: "شركة"});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO2}`), {name: "شركة 2"});
    await setDoc(doc(db, ADMIN_PATH), {uid: "sup", name: "مشرف", phone: "01500000999",
      role: "company-admin", companyUID: CO, organizationUID: ORG, fake: true});
    await setDoc(doc(db, `organizations/${ORG}/companies/${CO2}/admins/sup2`), {uid: "sup2", fake: true});
  });
});

after(async () => env && env.cleanup());

const asStaff = (uid) => env.authenticatedContext(uid, {role: staff[uid].role}).firestore();
const asDelegate = (uid, claims) => env.authenticatedContext(uid, delegateToken(claims)).firestore();
const read = (db) => getDoc(doc(db, ADMIN_PATH));

describe("TAS-523 company admins: allowed readers", () => {
  test("the same delegate after the OTP step (otp_verified)", () =>
    assertSucceeds(read(asDelegate("d6", {delegateId: "d6", orgId: ORG, companyId: CO,
      otp_required: true, otp_verified: true}))));
  for (const uid of ["sa", "ts", "orgadmin", "hr", "acc", "bmm", "sup"]) {
    test(`${uid} can read`, () => assertSucceeds(read(asStaff(uid))));
  }
  test("a delegate of this company (primary claims)", () =>
    assertSucceeds(read(asDelegate("d1", {delegateId: "d1", orgId: ORG, companyId: CO}))));
  test("a delegate whose primary profile is another company, this one in companyIds", () =>
    assertSucceeds(read(asDelegate("d2", {delegateId: "d2", orgId: ORG, companyId: CO2,
      orgIds: [ORG], companyIds: [CO2, CO]}))));
  test("a delegate whose primary profile is another chain, this one in orgIds / companyIds", () =>
    assertSucceeds(read(asDelegate("d3", {delegateId: "d3", orgId: ORG2, companyId: "x",
      orgIds: [ORG2, ORG], companyIds: ["x", CO]}))));
});

describe("TAS-523 company admins: denied readers", () => {
  test("a delegate of this company before the OTP step (otp_required, not verified)", () =>
    assertFails(read(asDelegate("d6", {delegateId: "d6", orgId: ORG, companyId: CO,
      otp_required: true, otp_verified: false}))));
  test("a delegate of another company in the same chain", () =>
    assertFails(read(asDelegate("d4", {delegateId: "d4", orgId: ORG, companyId: CO2}))));
  test("a delegate of this company id but in another chain", () =>
    assertFails(read(asDelegate("d5", {delegateId: "d5", orgId: ORG2, companyId: CO}))));
  for (const uid of ["hr2", "acc2", "sup2", "mkt", "orgadmin2", "bmmOrg"]) {
    test(`${uid} cannot read`, () => assertFails(read(asStaff(uid))));
  }
  test("another company's staff cannot list this company's admins", () =>
    assertFails(getDocs(collection(asStaff("hr2"), `organizations/${ORG}/companies/${CO}/admins`))));
  test("another company's delegate cannot list this company's admins", () =>
    assertFails(getDocs(collection(asDelegate("d4", {delegateId: "d4", orgId: ORG, companyId: CO2}),
      `organizations/${ORG}/companies/${CO}/admins`))));
  test("this company's staff can still list its own admins", () =>
    assertSucceeds(getDocs(collection(asStaff("hr"), `organizations/${ORG}/companies/${CO}/admins`))));
});
