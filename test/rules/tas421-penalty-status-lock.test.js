/**
 * TAS-421: ACKNOWLEDGED, DISPUTED and the dispute decision are written by
 * respondToPenalty (Admin SDK) only. Staff in scope can no longer set either
 * status, move a DISPUTED penalty (incl. DISPUTED -> ISSUED without
 * deductionMonth) or write the callable's fields. The approval chain, HR
 * DEDUCTED / CANCELLED and status-free edits still pass. Every deny must come
 * from a rule condition, not from the expression budget.
 * Fake data only.
 *
 * npm run test:rules:tas421-penalty-lock
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertSucceeds, assertDeniedByRule} = require("./_rules_testing");
const {doc, setDoc, updateDoc, getDoc, serverTimestamp} = require("firebase/firestore");

let env;
const base = {
  targetDelegateId: "d1", companyId: "c1", companyUID: "c1",
  organizationId: "o1", organizationUID: "o1", title: "تأخير", fineAmount: 100,
};
const docs = {
  pBm: {...base, status: "PENDING_BRANCHES_MARKETING"},
  pGm: {...base, status: "PENDING_GENERAL_MANAGER"},
  pIssued: {...base, status: "ISSUED"},
  pAck: {...base, status: "ACKNOWLEDGED", acknowledgedBy: "d1"},
  pDisputed: {...base, status: "DISPUTED", statusBeforeDispute: "ISSUED", disputeReason: "غلط", disputedBy: "d1"},
};
const users = {
  sa: {role: "super-admin"},
  oa: {role: "organization-admin", organizationUID: "o1"},
  bm: {role: "branchesMarketingManager", organizationUID: "o1"},
  hr: {role: "hr", companyUID: "c1", organizationUID: "o1"},
  ca: {role: "company-admin", companyUID: "c1", organizationUID: "o1"},
};

before(async () => {
  env = await initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT || "demo-tas421-rules",
    firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
  });
});
after(async () => env && env.cleanup());
beforeEach(async () => {
  await env.clearFirestore();
  await env.withSecurityRulesDisabled(async (ctx) => {
    const db = ctx.firestore();
    for (const [id, d] of Object.entries(users)) await setDoc(doc(db, `users/${id}`), d);
    for (const [id, d] of Object.entries(docs)) await setDoc(doc(db, `penalties/${id}`), d);
  });
});

const as = (uid) => env.authenticatedContext(uid, {firebase: {sign_in_provider: "password"}}).firestore();
const marks = () => ({updatedAt: serverTimestamp(), notifyByServerAt: serverTimestamp()});
const STAFF = ["sa", "oa", "hr", "ca"];

describe("TAS-421: staff cannot take over respondToPenalty's moves", () => {
  test("nobody sets ACKNOWLEDGED", async () => {
    for (const uid of STAFF) {
      await assertDeniedByRule(updateDoc(doc(as(uid), "penalties/pIssued"), {status: "ACKNOWLEDGED", ...marks()}));
    }
  });

  test("nobody sets DISPUTED (any case)", async () => {
    for (const uid of STAFF) {
      await assertDeniedByRule(updateDoc(doc(as(uid), "penalties/pIssued"), {status: "DISPUTED", ...marks()}));
    }
    await assertDeniedByRule(updateDoc(doc(as("sa"), "penalties/pIssued"), {status: "disputed"}));
  });

  test("DISPUTED -> ISSUED without the decision is denied (money: no deductionMonth)", async () => {
    for (const uid of STAFF) {
      await assertDeniedByRule(updateDoc(doc(as(uid), "penalties/pDisputed"), {status: "ISSUED", ...marks()}));
    }
  });

  test("DISPUTED -> CANCELLED / DEDUCTED is denied too", async () => {
    await assertDeniedByRule(updateDoc(doc(as("sa"), "penalties/pDisputed"), {status: "CANCELLED"}));
    await assertDeniedByRule(updateDoc(doc(as("hr"), "penalties/pDisputed"), {status: "DEDUCTED"}));
  });

  test("callable-owned fields cannot be written", async () => {
    const fields = {
      deductionMonth: "2026-12", statusBeforeDispute: "ISSUED", disputeReason: "x", disputedAt: serverTimestamp(),
      disputedBy: "d1", disputeResolution: "upheld", disputeResolutionReason: "x", disputeResolvedBy: "sa",
      disputeResolvedByName: "x", disputeResolvedAt: serverTimestamp(), acknowledgedAt: serverTimestamp(),
      acknowledgedBy: "d1",
    };
    for (const [k, v] of Object.entries(fields)) {
      await assertDeniedByRule(updateDoc(doc(as("sa"), "penalties/pIssued"), {[k]: v}));
    }
    // Resolving a dispute by hand with the decision fields is denied as well.
    await assertDeniedByRule(updateDoc(doc(as("oa"), "penalties/pDisputed"), {
      status: "ISSUED", deductionMonth: "2026-11", disputeResolution: "upheld",
    }));
  });

  test("a penalty cannot be created already ACKNOWLEDGED / DISPUTED or with callable fields", async () => {
    await assertDeniedByRule(setDoc(doc(as("hr"), "penalties/new1"), {...base, status: "DISPUTED"}));
    await assertDeniedByRule(setDoc(doc(as("hr"), "penalties/new2"), {...base, status: "ACKNOWLEDGED"}));
    await assertDeniedByRule(setDoc(doc(as("hr"), "penalties/new3"),
      {...base, status: "ISSUED", deductionMonth: "2027-01"}));
  });
});

// TAS-474 (user decision 2026-11-29): while DISPUTED, nobody changes who
// pays or how much; the decision deducts what the delegate disputed.
describe("TAS-474: a DISPUTED penalty keeps its amount and delegate", () => {
  for (const uid of ["sa", "oa", "hr", "ca", "bm"]) {
    test(`${uid} cannot change fineAmount`, async () => {
      await assertDeniedByRule(updateDoc(doc(as(uid), "penalties/pDisputed"), {fineAmount: 50, ...marks()}));
    });
  }
  test("the merge the edit screen sends with a new amount is denied", async () => {
    await assertDeniedByRule(setDoc(doc(as("oa"), "penalties/pDisputed"),
      {...base, status: "DISPUTED", fineAmount: 50}, {merge: true}));
  });
  test("targetDelegateId / delegateUid cannot move to another delegate", async () => {
    await assertDeniedByRule(updateDoc(doc(as("sa"), "penalties/pDisputed"), {targetDelegateId: "d2"}));
    await assertDeniedByRule(updateDoc(doc(as("sa"), "penalties/pDisputed"), {delegateUid: "d2"}));
  });
});

describe("TAS-421: what stays open", () => {
  test("org-wide branches-marketing manager approves and rejects", async () => {
    await assertSucceeds(updateDoc(doc(as("bm"), "penalties/pBm"), {
      status: "PENDING_GENERAL_MANAGER", branchesMarketingApprovedBy: "BM",
      branchesMarketingApprovedAt: serverTimestamp(), ...marks(),
    }));
    await assertSucceeds(updateDoc(doc(as("bm"), "penalties/pGm"), {
      status: "REJECTED_BRANCHES_MARKETING", rejectionReason: "r", ...marks(),
    }));
  });

  test("org admin and super admin issue / reject", async () => {
    await assertSucceeds(updateDoc(doc(as("oa"), "penalties/pGm"), {
      status: "ISSUED", generalManagerApprovedBy: "OA", generalManagerApprovedAt: serverTimestamp(), ...marks(),
    }));
    await assertSucceeds(updateDoc(doc(as("sa"), "penalties/pBm"), {
      status: "REJECTED_GENERAL_MANAGER", rejectionReason: "r", ...marks(),
    }));
  });

  test("HR marks ISSUED / ACKNOWLEDGED penalties DEDUCTED or CANCELLED", async () => {
    await assertSucceeds(updateDoc(doc(as("hr"), "penalties/pIssued"), {status: "DEDUCTED", ...marks()}));
    await assertSucceeds(updateDoc(doc(as("hr"), "penalties/pAck"), {status: "CANCELLED", ...marks()}));
  });

  test("status-free edits still pass on a DISPUTED penalty (rule confidentiality sync)", async () => {
    await assertSucceeds(updateDoc(doc(as("sa"), "penalties/pDisputed"), {
      isConfidential: true, updatedAt: serverTimestamp(),
    }));
  });

  test("a full-doc merge on a DISPUTED penalty that changes nothing still passes", async () => {
    await assertSucceeds(setDoc(doc(as("oa"), "penalties/pDisputed"),
      {...base, status: "DISPUTED", fineAmount: 100.0}, {merge: true}));
  });

  test("amount edits on a non-disputed penalty still pass", async () => {
    await assertSucceeds(updateDoc(doc(as("hr"), "penalties/pIssued"), {fineAmount: 50}));
    await assertSucceeds(updateDoc(doc(as("sa"), "penalties/pBm"), {fineAmount: 75}));
  });

  test("normal create still passes", async () => {
    await assertSucceeds(setDoc(doc(as("hr"), "penalties/new4"), {...base, status: "PENDING_BRANCHES_MARKETING"}));
  });

  test("respondToPenalty (Admin SDK) still writes the decision", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await updateDoc(doc(ctx.firestore(), "penalties/pDisputed"), {
        status: "ISSUED", deductionMonth: "2026-11", disputeResolution: "upheld",
      });
      const snap = await getDoc(doc(ctx.firestore(), "penalties/pDisputed"));
      if (snap.data().deductionMonth !== "2026-11") throw new Error("admin write lost");
    });
  });
});
