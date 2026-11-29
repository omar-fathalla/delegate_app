/**
 * TAS-446: step 1 of a technical-support approval. The app creates every
 * missing delegate doc as a 'pending' placeholder (pendingPlaceholderData:
 * the full doc the old batch wrote, status and entries 'pending', no
 * approvedRequestId), then approveDelegateDocuments activates it.
 * Emulator only (project demo-tas446). Fake data only.
 */
const {describe, test, before, after} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");
const {doc, setDoc, updateDoc, writeBatch, serverTimestamp, Timestamp} = require("firebase/firestore");

const PROJECT_ID = "demo-tas446";
const RID = "r446";
const P = `delegate_documents/${RID}/personalPhoto_1.jpg`;
const F = `delegate_documents/${RID}/nationalIdFront_1.jpg`;
const B = `delegate_documents/${RID}/nationalIdBack_1.jpg`;
const delPath = (org, id = RID) => `organizations/${org}/companies/c1/delegates/${id}`;

// What pendingPlaceholderData returns for a new_delegate target. Keep the
// keys in sync with _placeholderFixtureKeys in
// test/features/admin/data/approve_documents_callable_test.dart (that test
// fails when the app writes a key this fixture lacks).
const placeholder = (org, over = {}) => ({
  uid: RID,
  delegatePublicId: "D-000123",
  firstName: "Fake", secondName: "Test", thirdName: "User", fullName: "Fake Test User",
  phoneNumber: "01500000446", nationalId: "29001010100446", nationalityID: "29001010100446",
  city: "القاهرة", birthDate: Timestamp.fromDate(new Date("1990-01-01")), gender: "male",
  organizationUID: org, organizationName: `Org ${org}`, companyUID: "c1", companyName: "C1",
  profileImageUrl: "p0", nationalIdFrontUrl: "f0", nationalIdBackUrl: "b0",
  profileImagePath: P, nationalIdFrontPath: F, nationalIdBackPath: B,
  receiptImagePath: `delegate_subscription_receipts/${RID}/receipt.jpg`,
  allOrganizationNames: ["Org o1", "Org o2"],
  documents: [
    {documentKey: "personalPhoto", documentStatus: "pending", documentURL: "p0", documentPath: P, uploadedAt: "2026-11-29T01:00:00.000"},
    {documentKey: "nationalityId", documentStatus: "pending", documentURL: "f0", secondaryURL: "b0",
      documentPath: F, secondaryPath: B, uploadedAt: "2026-11-29T01:00:00.000"},
  ],
  status: "pending",
  position: "Promoter",
  role: "delegate",
  isDeductedFromCompany: false,
  receiptCode: null,
  subscription: {
    periodCode: "2026-11", periodStart: "2026-11-01", periodEnd: "2026-11-30", amountDue: 150,
    paymentStatus: "paid", paymentMethod: "branchReceipt", registrationRequestId: RID,
    renewalRequestId: null, approvedBy: "Fake TS", approvedAt: "2026-11-29T01:00:00.000",
  },
  originOrganizationName: "Org o1",
  isExternal: org !== "o1",
  registeredVia: "mobile_app",
  updatedAt: serverTimestamp(),
  createdAt: serverTimestamp(),
  ...over,
});

describe("TAS-446 tech-support pending placeholders (step 1)", () => {
  let env;
  const ts = () => env.authenticatedContext("ts", {role: "technical_support", firebase: {sign_in_provider: "password"}}).firestore();
  const seed = (p, d) => env.withSecurityRulesDisabled((c) => c.firestore().doc(p).set(d));

  before(async () => {
    env = await initializeTestEnvironment({
      projectId: PROJECT_ID,
      firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
    });
    await seed("users/ts", {role: "technical_support", fullName: "Fake TS"});
    await seed("users/sup", {role: "supervisor", organizationUID: "o7", companyUID: "c1"});
    for (let i = 1; i <= 12; i++) {
      await seed(`organizations/o${i}`, {name: `Org o${i}`});
      await seed(`organizations/o${i}/companies/c1`, {name: "C1", organizationUID: `o${i}`});
    }
    await seed(`delegate_requests/${RID}`, {
      status: "pending", requestType: "new_delegate", supervisorUid: "sup", companyUID: "c1",
      organizationUID: "o1", organizationUIDs: ["o1", "o2"], fullName: "Fake Test User", fee: 150,
      orgCompanyCheck: "ok", profileImageUrl: "p0", nationalIdFrontUrl: "f0", nationalIdBackUrl: "b0",
      profileImagePath: P, nationalIdFrontPath: F, nationalIdBackPath: B,
    });
  });
  after(async () => env.cleanup());

  test("new_delegate placeholder and the supervisor-chain copy are allowed", async () => {
    await assertSucceeds(setDoc(doc(ts(), delPath("o1")), placeholder("o1")));
    await assertSucceeds(setDoc(doc(ts(), delPath("o7")), placeholder("o7")));
  });

  test("add_organization placeholder (inherited subscription) is allowed", async () => {
    const uid = "d446";
    await assertSucceeds(setDoc(doc(ts(), delPath("o8", uid)), placeholder("o8", {
      uid,
      subscription: {periodCode: "2026-11", amountDue: 150, registrationRequestId: "older-request", paymentStatus: "paid"},
    })));
  });

  test("a chunk of 11 creates (kApprovalDocsPerBatch) commits in one batch", async () => {
    const db = ts();
    const b = writeBatch(db);
    for (let i = 1; i <= 11; i++) b.set(doc(db, delPath(`o${i}`, "r446b")), placeholder(`o${i}`, {uid: "r446b"}));
    await assertSucceeds(b.commit());
  });

  test("an existing pending doc is not rewritten (the app re-reads instead)", async () => {
    await seed(delPath("o3"), placeholder("o3", {createdAt: "x", updatedAt: "x"}));
    const again = placeholder("o3");
    again.documents = again.documents.map((e) => ({...e, uploadedAt: "2026-11-29T02:00:00.000"}));
    await assertFails(setDoc(doc(ts(), delPath("o3")), again));
  });

  test("tech support cannot create an approved entry or move a rejected doc back to pending", async () => {
    const approved = placeholder("o4");
    approved.documents = [{...approved.documents[0], documentStatus: "approved"}];
    await assertFails(setDoc(doc(ts(), delPath("o4")), approved));
    await seed(delPath("o5"), placeholder("o5", {status: "rejected", createdAt: "x", updatedAt: "x"}));
    await assertFails(updateDoc(doc(ts(), delPath("o5")), {status: "pending"}));
  });
});
