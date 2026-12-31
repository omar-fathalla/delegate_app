/**
 * delegate_requests subscription guard (PR feat/subscription-cycles).
 * Emulator only (demo-* project): npm run test:rules:subs
 */
const {describe, test, before, after, beforeEach} = require("node:test");
const {readFileSync} = require("fs");
const {resolve} = require("path");
const {initializeTestEnvironment, assertFails, assertSucceeds} = require("./_rules_testing");

describe("delegate_requests: payment is server-only", () => {
  let env;
  before(async () => {
    env = await initializeTestEnvironment({
      projectId: "demo-tashil-subs-rules",
      firestore: {rules: readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8")},
    });
  });
  after(async () => env.cleanup());
  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc("users/sup").set({role: "supervisor", organizationUID: "o1", companyUID: "c1"});
      await db.doc("users/sup2").set({role: "supervisor", organizationUID: "o2", companyUID: "c2"});
      await db.doc("users/hr1").set({role: "hr", organizationUID: "o1", companyUID: "c1"});
      await db.doc("users/hr2").set({role: "hr", organizationUID: "o2", companyUID: "c2"});
      await db.doc("users/admin1").set({role: "admin", organizationUID: "o1", companyUID: "c1"});
      await db.doc("users/oa1").set({role: "organization-admin", organizationUID: "o1", companyUID: "c1"});
      await db.doc("users/oa0").set({role: "organization-admin", organizationUID: "o1"});
      await db.doc("users/oa2").set({role: "organization-admin", organizationUID: "o2", companyUID: "c2"});
      await db.doc("users/sa").set({role: "super-admin"});
      await db.doc("users/tech").set({role: "technical_support"});
      await db.doc("users/mk").set({role: "marketing", organizationUID: "o1", companyUID: "c1"});
      await db.doc("users/d1").set({role: "delegate", organizationUID: "o1", companyUID: "c1", uid: "d1"});
      for (const o of ["o1", "o2", "o3"]) await db.doc(`organizations/${o}`).set({name: o});
      await db.doc("organizations/o1/companies/c1").set({companyUID: "c1"});
      await db.doc("organizations/o2/companies/c2").set({companyUID: "c2"});
      await db.doc("organizations/o3/companies/c1").set({companyUID: "c1"});
      await db.doc("delegate_requests/pending").set({
        requestType: "renewal", status: "pending", paymentStatus: "pending",
        coveredDelegateUids: ["a"], amountDue: 416.67, periodCode: "2027_H1",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
      });
      await db.doc("delegate_requests/paid").set({
        requestType: "renewal", status: "approved", paymentStatus: "paid",
        coveredDelegateUids: ["a"], amountDue: 416.67, periodCode: "2027_H1",
        paymob: {transactionId: "tx"},
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
      });
      await db.doc("delegate_requests/legacy").set({
        requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        paymentStatus: "pending", createdBy: "admin1",
      });
      await db.doc("delegate_requests/new-unpaid-sup").set({
        requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        paymentStatus: "pending", createdBy: "admin1",
      });
      await db.doc("delegate_requests/new-unpaid-creator").set({
        requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        paymentStatus: "pending", createdBy: "admin1",
      });
      await db.doc("delegate_requests/new-unpaid-hr-deny").set({
        requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        paymentStatus: "pending", createdBy: "admin1",
      });
      await db.doc("delegate_requests/scoped").set({
        requestType: "renewal", status: "pending", organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
      });
      await db.doc("delegate_requests/other-co").set({
        requestType: "renewal", status: "pending", organizationUID: "o2", companyUID: "c2", supervisorUid: "sup2",
      });
      await db.doc("delegate_requests/self-d").set({
        requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok", delegateUid: "d1", organizationUID: "o1", companyUID: "c1",
      });
      await db.doc("delegate_requests/nid-c1").set({
        requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok", nationalId: "29101010100011",
        phoneNumber: "01011111111", receiptCode: "12345", existingDelegateUid: "d1",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
      });
      await db.doc("delegate_requests/nid-c2").set({
        requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok", nationalId: "29101010100011",
        phoneNumber: "01011111111", receiptCode: "12345", existingDelegateUid: "d1",
        organizationUID: "o2", companyUID: "c2", supervisorUid: "sup2",
      });
      await db.doc("delegate_requests/del-c1").set({
        requestType: "delete_delegate", status: "pending", existingDelegateUid: "d1",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
      });
      await db.doc("delegate_requests/new-approved-c1").set({
        requestType: "new_delegate", status: "approved", orgCompanyCheck: "ok",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
      });
      // Same company, another organization/chain (o3 / c1).
      await db.doc("delegate_requests/nid-c1-other-chain").set({
        requestType: "new_delegate", status: "pending", orgCompanyCheck: "ok", nationalId: "29101010100011",
        phoneNumber: "01011111111", receiptCode: "12345", existingDelegateUid: "d3",
        organizationUID: "o3", companyUID: "c1", supervisorUid: "sup",
      });
      await db.doc("delegate_requests/renewal-c1-other-chain").set({
        requestType: "renewal", status: "pending",
        organizationUID: "o3", companyUID: "c1", supervisorUid: "sup",
      });
      await db.doc("delegate_requests/new-approved-c1-other-chain").set({
        requestType: "new_delegate", status: "approved", orgCompanyCheck: "ok",
        organizationUID: "o3", companyUID: "c1", supervisorUid: "sup",
      });
    });
  });
  const as = (uid) => env.authenticatedContext(uid).firestore();

  test("HR creates a pending renewal (Mohamed policy: HR or company admin)", async () => {
    await assertSucceeds(as("hr1").doc("delegate_requests/new1").set({
      requestType: "renewal", status: "pending", paymentStatus: "pending", paymentMethod: "paymob",
      supervisorUid: "hr1",
      coveredDelegateUids: ["a", "b"], items: [{uid: "a", fee: 416.67}, {uid: "b", fee: 416.67}],
      amountDue: 833.34, periodCode: "2027_H1", companyUID: "c1",
    }));
  });

  // TAS-586 (Grok review 2, point 1): the Paymob auto-approval marks are server-only.
  test("no client can create or change the Paymob auto-approval marks", async () => {
    const base = {
      requestType: "renewal", status: "pending", paymentStatus: "pending", paymentMethod: "paymob",
      supervisorUid: "hr1", coveredDelegateUids: ["a"], items: [{uid: "a", fee: 416.67}],
      amountDue: 416.67, periodCode: "2027_H1", companyUID: "c1",
    };
    const marks = [
      {autoApprovedBy: "paymob"}, {autoApproveFollowUps: "pending"}, {autoApproveBlocked: "x"},
      {autoApproveBlockedText: "سبب مزور"}, {autoApproveQueue: "pending"}, {refundSuspension: {suspended: 0}},
      // TAS-636 (Grok point 2): a forged partial-refund sum would turn a small refund into a full one.
      {partialReversals: {"999": {kind: "refund", reversalCents: 41000, cumulative: false, ofTransaction: "3005"}}},
    ];
    let i = 0;
    for (const m of marks) {
      await assertFails(as("hr1").doc(`delegate_requests/forged-${i++}`).set({...base, ...m}));
      for (const uid of ["sup", "sa", "tech"]) {
        await assertFails(as(uid).doc("delegate_requests/pending").update(m));
      }
    }
    await assertSucceeds(as("hr1").doc("delegate_requests/clean").set(base));
  });

  test("client cannot create a renewal that is already marked paid via amountPaid", async () => {
    await assertFails(as("hr1").doc("delegate_requests/paid-amt").set({
      requestType: "renewal", status: "pending", paymentStatus: "pending", paymentMethod: "paymob",
      supervisorUid: "hr1",
      coveredDelegateUids: ["a"], items: [{uid: "a", fee: 416.67}],
      amountDue: 416.67, amountPaid: 416.67, periodCode: "2027_H1", companyUID: "c1",
    }));
  });

  test("client cannot create a renewal with more than 100 covered delegates", async () => {
    const uids = Array.from({length: 101}, (_, i) => `d${i}`);
    await assertFails(as("hr1").doc("delegate_requests/too-many").set({
      requestType: "renewal", status: "pending", paymentStatus: "pending", paymentMethod: "paymob",
      supervisorUid: "hr1",
      coveredDelegateUids: uids,
      amountDue: 416.67, periodCode: "2027_H1", companyUID: "c1",
    }));
  });

  test("org-admin can create a renewal only in their own org and company", async () => {
    await assertSucceeds(as("oa1").doc("delegate_requests/oa-own").set({
      requestType: "renewal", status: "pending", paymentStatus: "pending", paymentMethod: "paymob",
      supervisorUid: "oa1",
      coveredDelegateUids: ["a"], items: [{uid: "a", fee: 416.67}],
      amountDue: 416.67, periodCode: "2027_H1", companyUID: "c1", organizationUID: "o1",
    }));
  });

  test("org-admin of o1 cannot create a renewal for a company in o2", async () => {
    await assertFails(as("oa1").doc("delegate_requests/oa-cross-org").set({
      requestType: "renewal", status: "pending", paymentStatus: "pending", paymentMethod: "paymob",
      supervisorUid: "oa1",
      coveredDelegateUids: ["a"], items: [{uid: "a", fee: 416.67}],
      amountDue: 416.67, periodCode: "2027_H1", companyUID: "c2", organizationUID: "o2",
    }));
  });

  test("org-admin with no companyUID cannot create a renewal", async () => {
    await assertFails(as("oa0").doc("delegate_requests/oa-no-company").set({
      requestType: "renewal", status: "pending", paymentStatus: "pending", paymentMethod: "paymob",
      supervisorUid: "oa0",
      coveredDelegateUids: ["a"], items: [{uid: "a", fee: 416.67}],
      amountDue: 416.67, periodCode: "2027_H1", companyUID: "c1", organizationUID: "o1",
    }));
  });

  test("nobody on a client can create or flip a request to paid", async () => {
    for (const uid of ["sup", "sa", "tech"]) {
      await assertFails(as(uid).doc(`delegate_requests/x-${uid}`).set({requestType: "renewal", paymentStatus: "paid"}));
      await assertFails(as(uid).doc("delegate_requests/pending").update({paymentStatus: "paid"}));
      await assertFails(as(uid).doc("delegate_requests/pending").update({paymob: {transactionId: "fake"}}));
    }
  });

  test("a paid request's coverage and amount are frozen", async () => {
    await assertFails(as("sup").doc("delegate_requests/paid").update({coveredDelegateUids: ["a", "b", "c"]}));
    await assertFails(as("sa").doc("delegate_requests/paid").update({amountDue: 1}));
    await assertFails(as("sa").doc("delegate_requests/paid").update({paymentStatus: "failed"}));
    await assertSucceeds(as("sa").doc("delegate_requests/paid").update({reviewedBy: "x"}));
  });

  test("unchanged flows still work: cancel unpaid, approve/reject legacy, edit pending", async () => {
    await assertSucceeds(as("sup").doc("delegate_requests/pending").update({status: "cancelled"}));
    await assertSucceeds(as("sa").doc("delegate_requests/legacy").update({status: "approved", reviewedBy: "SA"}));
    await assertSucceeds(as("tech").doc("delegate_requests/legacy").update({status: "rejected", rejectionReason: "r"}));
    await assertSucceeds(as("sa").doc("delegate_requests/legacy2").set({requestType: "delete_delegate", status: "pending"}));
  });

  test("delegate_requests reads: scoped staff, owners, global staff", async () => {
    await assertSucceeds(as("sup").doc("delegate_requests/scoped").get());
    await assertSucceeds(as("hr1").doc("delegate_requests/scoped").get());
    await assertFails(as("sup2").doc("delegate_requests/scoped").get());
    await assertFails(as("hr2").doc("delegate_requests/scoped").get());
    await assertSucceeds(as("oa1").doc("delegate_requests/scoped").get());
    await assertFails(as("oa2").doc("delegate_requests/scoped").get());
    await assertSucceeds(as("tech").doc("delegate_requests/other-co").get());
    await assertSucceeds(as("d1").doc("delegate_requests/self-d").get());
    await assertFails(as("d1").doc("delegate_requests/scoped").get());
    // Company staff can get a request in another chain of the same company.
    await assertSucceeds(as("sup").doc("delegate_requests/nid-c1-other-chain").get());
    await assertSucceeds(as("hr1").doc("delegate_requests/nid-c1-other-chain").get());
    await assertSucceeds(as("admin1").doc("delegate_requests/nid-c1-other-chain").get());
    await assertFails(as("oa1").doc("delegate_requests/nid-c1-other-chain").get());
    await assertFails(as("sup2").doc("delegate_requests/nid-c1-other-chain").get());
  });

  test("clients cannot set applyState or payment error flags", async () => {
    await assertFails(as("hr1").doc("delegate_requests/pending").update({applyState: "applied"}));
    await assertFails(as("sa").doc("delegate_requests/pending").update({needsReview: true}));
    await assertFails(as("sup").doc("delegate_requests/pending").update({paymentError: "x"}));
  });

  test("delegate self cannot mark paid; staff create with only the payment method works", async () => {
    await assertFails(as("webuid").doc("delegate_requests/webuid").set({delegateUid: "webuid", status: "pending"}));
    await assertSucceeds(as("admin1").doc("delegate_requests/legacy3").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "admin1", companyUID: "c1",
    }));
  });

  test("company staff list shapes use companyUID only and include other chains", async () => {
    const col = (uid) => as(uid).collection("delegate_requests");
    const byCo = (q, co) => q.where("companyUID", "==", co);

    // Each staff list shape (nationalId, phone, pending delete, receipt code,
    // pending queue, approved new-delegate, pending renewal) — company only.
    await assertSucceeds(byCo(col("sup").where("nationalId", "==", "29101010100011"), "c1").get());
    await assertSucceeds(byCo(col("hr1").where("phoneNumber", "==", "01011111111"), "c1").get());
    await assertSucceeds(byCo(
      col("admin1").where("existingDelegateUid", "==", "d1").where("requestType", "==", "delete_delegate").where("status", "==", "pending"),
      "c1",
    ).get());
    await assertSucceeds(byCo(col("sup").where("receiptCode", "==", "12345"), "c1").get());
    await assertSucceeds(byCo(col("hr1").where("status", "==", "pending"), "c1").get());
    await assertSucceeds(byCo(
      col("admin1").where("requestType", "==", "new_delegate").where("status", "==", "approved"),
      "c1",
    ).get());
    await assertSucceeds(byCo(
      col("sup").where("requestType", "==", "renewal").where("status", "==", "pending"),
      "c1",
    ).get());

    // Same-company, other-chain docs are visible via companyUID-only lists.
    const nid = await byCo(col("sup").where("nationalId", "==", "29101010100011"), "c1").get();
    const nidIds = nid.docs.map((d) => d.id);
    if (!nidIds.includes("nid-c1") || !nidIds.includes("nid-c1-other-chain")) {
      throw new Error("expected both chains of c1 in the nationalId list, got " + nidIds.join(","));
    }
    const pending = await byCo(col("hr1").where("status", "==", "pending"), "c1").get();
    const pendingIds = pending.docs.map((d) => d.id);
    if (!pendingIds.includes("nid-c1-other-chain") || !pendingIds.includes("renewal-c1-other-chain")) {
      throw new Error("expected other-chain pending docs, got " + pendingIds.join(","));
    }
    await assertSucceeds(byCo(
      col("admin1").where("requestType", "==", "new_delegate").where("status", "==", "approved"),
      "c1",
    ).get());

    // Unscoped lists (no companyUID) stay denied for company staff.
    await assertFails(col("sup").where("nationalId", "==", "29101010100011").get());
    await assertFails(col("sup").where("phoneNumber", "==", "01011111111").get());
    await assertFails(col("sup").where("receiptCode", "==", "12345").get());
    await assertFails(col("sup").where("organizationUID", "==", "o1").where("status", "==", "pending").get());
    await assertFails(col("sup").where("existingDelegateUid", "==", "d1").where("requestType", "==", "delete_delegate").where("status", "==", "pending").get());
  });

  test("cross-company staff list reads stay denied; org-admin and global paths still work", async () => {
    const col = (uid) => as(uid).collection("delegate_requests");
    // Company staff of c1 cannot list c2, even with the other company's filters.
    await assertFails(col("sup").where("companyUID", "==", "c2").where("nationalId", "==", "29101010100011").get());
    await assertFails(col("hr1").where("companyUID", "==", "c2").where("status", "==", "pending").get());
    await assertFails(col("admin1").where("companyUID", "==", "c2").where("receiptCode", "==", "12345").get());
    await assertFails(
      col("sup").where("organizationUID", "==", "o2").where("companyUID", "==", "c2").where("requestType", "==", "renewal").where("status", "==", "pending").get(),
    );
    // Org-admin of o1 cannot list o2 or the other chain (o3) of company c1.
    await assertFails(col("oa1").where("organizationUID", "==", "o2").get());
    await assertFails(col("oa1").where("organizationUID", "==", "o3").get());
    await assertSucceeds(col("oa1").where("organizationUID", "==", "o1").get());
    await assertSucceeds(col("oa1").where("organizationUID", "==", "o1").where("status", "==", "pending").get());
    // Global staff may list without company filters.
    await assertSucceeds(col("tech").where("status", "==", "pending").get());
    await assertSucceeds(col("sa").where("nationalId", "==", "29101010100011").get());
  });


  test("company staff can create in their company and cannot create in another company", async () => {
    await assertSucceeds(as("admin1").doc("delegate_requests/create-same-co").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "admin1",
      companyUID: "c1", organizationUID: "o3",
    }));
    await assertSucceeds(as("hr1").doc("delegate_requests/create-same-co-hr").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "hr1",
      companyUID: "c1", organizationUID: "o1",
    }));
    await assertFails(as("admin1").doc("delegate_requests/create-other-co").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "admin1",
      companyUID: "c2", organizationUID: "o2",
    }));
    await assertFails(as("hr1").doc("delegate_requests/create-other-co-hr").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "hr1",
      companyUID: "c2",
    }));
    await assertFails(as("sup").doc("delegate_requests/create-missing-co").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "sup",
      organizationUID: "o1",
    }));
  });

  test("any chain (2026-11-17): company staff may request a chain their company is not in, own company only", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("organizations/o-new").set({name: "سلسلة جديدة"});
    });
    // TAS-700: the per-delegate add_organization request is retired, even
    // for a chain the company is not in (the company requests the chain).
    await assertFails(as("hr1").doc("delegate_requests/any-chain-hr").set({
      requestType: "add_organization", status: "pending", supervisorUid: "hr1",
      companyUID: "c1", organizationUID: "o-new", organizationUIDs: ["o-new", "o2"],
      existingDelegateUid: "d1",
    }));
    await assertSucceeds(as("admin1").doc("delegate_requests/any-chain-admin").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "admin1",
      companyUID: "c1", organizationUID: "o-new", organizationUIDs: ["o-new"],
    }));
    // Still company-scoped: HR of c1 cannot request for another company.
    await assertFails(as("hr1").doc("delegate_requests/any-chain-other-co").set({
      requestType: "add_organization", status: "pending", supervisorUid: "hr1",
      companyUID: "c2", organizationUID: "o-new", organizationUIDs: ["o-new"],
    }));
    // A chain that does not exist is still refused.
    await assertFails(as("hr1").doc("delegate_requests/any-chain-missing").set({
      requestType: "add_organization", status: "pending", supervisorUid: "hr1",
      companyUID: "c1", organizationUID: "no-such-org", organizationUIDs: ["no-such-org"],
    }));
  });

  describe("TAS-700: add_organization («ربط بسلسلة إضافية») is retired", () => {
    const AREQ = {
      requestType: "add_organization", status: "pending", orgCompanyCheck: "ok",
      existingDelegateUid: "d1", organizationUID: "o1", organizationUIDs: ["o1"],
      companyUID: "c1", paymentStatus: "notRequired", paymentMethod: "notRequired",
    };
    test("DENY create by company staff, chain admin and super admin", async () => {
      await assertFails(as("hr1").doc("delegate_requests/t700-hr").set({...AREQ, supervisorUid: "hr1"}));
      await assertFails(as("sup").doc("delegate_requests/t700-sup").set({...AREQ, supervisorUid: "sup"}));
      await assertFails(as("oa1").doc("delegate_requests/t700-oa").set({...AREQ, supervisorUid: "oa1"}));
      await assertFails(as("sa").doc("delegate_requests/t700-sa").set({...AREQ, supervisorUid: "sa"}));
    });
    test("ALLOW the same staff to create a new_delegate request", async () => {
      await assertSucceeds(as("hr1").doc("delegate_requests/t700-new").set({
        requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "hr1",
        companyUID: "c1", organizationUID: "o1", organizationUIDs: ["o1"],
      }));
    });
    test("DENY turning an existing request into add_organization", async () => {
      await assertFails(as("sa").doc("delegate_requests/scoped").update({requestType: "add_organization"}));
    });
    test("ALLOW super admin to reject an old pending add_organization request", async () => {
      await env.withSecurityRulesDisabled(async (ctx) => {
        await ctx.firestore().doc("delegate_requests/t700-old").set({...AREQ, supervisorUid: "sup"});
      });
      await assertSucceeds(as("sa").doc("delegate_requests/t700-old").update({
        status: "rejected", rejectionReason: "طلب مكرر", reviewedBy: "sa", reviewedAt: "t",
      }));
    });
  });

  test("company staff cannot reassign supervisorUid or change requestType (TA-8)", async () => {
    await assertFails(as("sup").doc("delegate_requests/scoped").update({
      supervisorUid: "hr1", updatedAt: "t",
    }));
    await assertFails(as("hr1").doc("delegate_requests/scoped").update({
      requestType: "new_delegate", updatedAt: "t",
    }));
    await assertFails(as("mk").doc("delegate_requests/scoped").update({updatedAt: "t"}));
  });

  test("new_delegate unpaid cancel: supervisor or createdBy only", async () => {
    await assertSucceeds(as("sup").doc("delegate_requests/new-unpaid-sup").update({status: "cancelled"}));
    await assertSucceeds(as("admin1").doc("delegate_requests/new-unpaid-creator").update({status: "cancelled"}));
    await assertFails(as("hr1").doc("delegate_requests/new-unpaid-hr-deny").update({status: "cancelled"}));
    await assertFails(as("mk").doc("delegate_requests/new-unpaid-hr-deny").update({status: "cancelled"}));
    await assertFails(as("oa1").doc("delegate_requests/new-unpaid-hr-deny").update({status: "cancelled"}));
  });

  test("requestStaffUpdateOk is company-scoped and blocks approval fields", async () => {
    // Same-company staff may still cancel an unpaid renewal (app cancelRenewal).
    await assertSucceeds(as("sup").doc("delegate_requests/pending").update({status: "cancelled"}));
    // Name / phone / images go through editDelegateProfile only (M-1).
    await assertFails(as("hr1").doc("delegate_requests/nid-c1-other-chain").update({firstName: "N"}));
    // Non-profile metadata remains editable in their company, including
    // another chain of the same company.
    await assertSucceeds(as("hr1").doc("delegate_requests/nid-c1-other-chain").update({updatedAt: "t"}));
    // Cross-company updates are denied.
    await assertFails(as("sup2").doc("delegate_requests/scoped").update({firstName: "x"}));
    await assertFails(as("oa2").doc("delegate_requests/scoped").update({firstName: "x"}));
    // Company / org staff cannot approve, reject, or change national ID,
    // org/company ids, payment, or approval fields.
    await assertFails(as("sup").doc("delegate_requests/scoped").update({status: "approved", reviewedBy: "s"}));
    await assertFails(as("admin1").doc("delegate_requests/scoped").update({status: "rejected", rejectionReason: "r"}));
    await assertFails(as("hr1").doc("delegate_requests/scoped").update({nationalId: "000"}));
    await assertFails(as("oa1").doc("delegate_requests/scoped").update({companyUID: "c9"}));
    await assertFails(as("oa1").doc("delegate_requests/scoped").update({status: "approved"}));
    // Org-admin cannot change profile fields either; they may still cancel.
    await assertFails(as("oa1").doc("delegate_requests/scoped").update({firstName: "OrgEdit"}));
    await assertSucceeds(as("oa1").doc("delegate_requests/scoped").update({updatedAt: "t"}));
    await assertSucceeds(as("oa1").doc("delegate_requests/del-c1").update({status: "cancelled"}));
    // Only super-admin / technical support may approve or reject.
    await assertSucceeds(as("sa").doc("delegate_requests/legacy").update({status: "approved", reviewedBy: "SA"}));
    await assertSucceeds(as("tech").doc("delegate_requests/nid-c1").update({status: "rejected", rejectionReason: "r"}));
  });

  test("company staff cannot cancel a paid renewal or write quotedAt", async () => {
    await assertFails(as("sup").doc("delegate_requests/paid").update({status: "cancelled"}));
    await assertFails(as("hr1").doc("delegate_requests/paid").update({status: "cancelled"}));
    await assertFails(as("oa1").doc("delegate_requests/paid").update({status: "cancelled"}));
    await assertFails(as("sa").doc("delegate_requests/paid").update({status: "cancelled"}));
    await assertFails(as("sup").doc("delegate_requests/pending").update({quotedAt: "2027-04-01T00:00:00Z"}));
    await assertFails(as("sa").doc("delegate_requests/pending").update({quotedAt: "2027-04-01T00:00:00Z"}));
  });

  // #375 (17 Nov 2026) removed the 10-chain cap on purpose ("بلا حد أقصى");
  // rules, functions (requestOrganizationIds) and the app
  // (kChainListSanityLimit) all use 100 as a sanity bound only. #374 changed
  // the primary-chain check from "belongs to the company" to "exists" (any
  // company may request any chain; approval registers it). Company isolation
  // still holds: company staff cannot touch organizationUIDs after create.
  test("organizationUIDs has a 100 sanity bound after create and the primary chain must exist", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      await ctx.firestore().doc("delegate_requests/multi").set({
        requestType: "new_delegate", status: "pending",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        organizationUIDs: ["o1", "o3"],
      });
    });
    const list = (n) => Array.from({length: n}, (_, i) => i === 0 ? "o1" : `ox${i}`);
    // Company staff may only edit updatedAt / notes, whatever the list size.
    await assertFails(as("sup").doc("delegate_requests/multi").update({organizationUIDs: ["o1", "o3", "o2"]}));
    await assertFails(as("sup").doc("delegate_requests/multi").update({organizationUIDs: list(12)}));
    // No 10-chain cap any more; 101 is past the sanity bound.
    await assertSucceeds(as("sa").doc("delegate_requests/multi").update({organizationUIDs: list(12)}));
    await assertFails(as("sa").doc("delegate_requests/multi").update({organizationUIDs: list(101)}));
    // The list must still include the primary chain.
    await assertFails(as("sa").doc("delegate_requests/multi").update({organizationUIDs: ["o3"]}));
    await assertSucceeds(as("sa").doc("delegate_requests/multi").update({organizationUIDs: ["o1"]}));
    // Moving the primary to a chain that does not exist is refused.
    await assertFails(as("sa").doc("delegate_requests/multi").update({
      organizationUID: "missing-org", organizationUIDs: ["missing-org"],
    }));
    await assertFails(as("sa").doc("delegate_requests/no-such-chain").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "sa",
      organizationUID: "missing-org", companyUID: "c1",
      organizationUIDs: ["missing-org"],
    }));
  });


  test("staff can get a paid receipt and list paid renewals; other companies cannot", async () => {
    // Get-by-id after payment (receipt page).
    await assertSucceeds(as("hr1").doc("delegate_requests/paid").get());
    await assertSucceeds(as("sup").doc("delegate_requests/paid").get());
    await assertSucceeds(as("admin1").doc("delegate_requests/paid").get());
    await assertSucceeds(as("oa1").doc("delegate_requests/paid").get());
    await assertFails(as("sup2").doc("delegate_requests/paid").get());
    await assertFails(as("hr2").doc("delegate_requests/paid").get());
    await assertFails(as("d1").doc("delegate_requests/paid").get());

    const col = (uid) => as(uid).collection("delegate_requests");
    // App query: companyUID + requestType=renewal + paymentStatus=paid.
    const companyPaid = (uid, co) => col(uid)
      .where("companyUID", "==", co)
      .where("requestType", "==", "renewal")
      .where("paymentStatus", "==", "paid");
    await assertSucceeds(companyPaid("hr1", "c1").get());
    await assertSucceeds(companyPaid("sup", "c1").get());
    await assertSucceeds(companyPaid("admin1", "c1").get());
    // Org-admin also scopes by organizationUID.
    await assertSucceeds(
      companyPaid("oa1", "c1").where("organizationUID", "==", "o1").get(),
    );
    await assertSucceeds(col("oa1")
      .where("organizationUID", "==", "o1")
      .where("requestType", "==", "renewal")
      .where("paymentStatus", "==", "paid")
      .get());
    const paid = await companyPaid("hr1", "c1").get();
    const ids = paid.docs.map((d) => d.id);
    if (!ids.includes("paid")) {
      throw new Error("expected paid receipt in the company list, got " + ids.join(","));
    }
    // Cross-company and unscoped lists stay denied.
    await assertFails(companyPaid("hr1", "c2").get());
    await assertFails(companyPaid("sup2", "c1").get());
    await assertFails(col("hr1").where("requestType", "==", "renewal").where("paymentStatus", "==", "paid").get());
  });

  test("clients cannot flip orgCompanyCheck and cannot approve without ok", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc("delegate_requests/mark-failed").set({
        requestType: "new_delegate", status: "pending",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        orgCompanyCheck: "failed", orgCompanyCheckReason: "org_not_in_company",
        organizationUIDs: ["o1", "oX"],
      });
      await db.doc("delegate_requests/mark-ok").set({
        requestType: "new_delegate", status: "pending",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        orgCompanyCheck: "ok",
        paymentStatus: "waived",
      });
      await db.doc("delegate_requests/paymob-unpaid").set({
        requestType: "new_delegate", status: "pending",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        orgCompanyCheck: "ok",
        paymentStatus: "pending", paymentMethod: "paymob",
        fee: 500,
      });
    });
    await assertFails(as("hr1").doc("delegate_requests/mark-failed").update({orgCompanyCheck: "ok"}));
    await assertFails(as("oa1").doc("delegate_requests/mark-failed").update({orgCompanyCheck: "ok"}));
    await assertFails(as("sa").doc("delegate_requests/mark-failed").update({orgCompanyCheck: "ok"}));
    await assertFails(as("sa").doc("delegate_requests/mark-failed").update({status: "approved", reviewedBy: "SA"}));
    await assertFails(as("hr1").doc("delegate_requests/new-with-mark").set({
      requestType: "new_delegate", status: "pending", paymentMethod: "paymob", supervisorUid: "hr1",
      companyUID: "c1", organizationUID: "o1", orgCompanyCheck: "ok",
    }));
    await assertSucceeds(as("sa").doc("delegate_requests/mark-ok").update({status: "approved", reviewedBy: "SA"}));
    await assertFails(as("sa").doc("delegate_requests/paymob-unpaid").update({status: "approved", reviewedBy: "SA"}));
  });

  test("clients cannot create a waived request once the free period is over (2027-01-01 Cairo)", async () => {
    await assertFails(as("hr1").doc("delegate_requests/waived-after").set({
      requestType: "new_delegate", status: "pending", supervisorUid: "hr1",
      companyUID: "c1", organizationUID: "o1",
      paymentStatus: "waived", paymentMethod: "free_promotion", fee: 0,
    }));
  });

  test("staff cannot approve an unpaid Paymob renewal (F14)", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc("delegate_requests/ren-unpaid").set({
        requestType: "renewal", status: "pending",
        organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        orgCompanyCheck: "ok",
        paymentStatus: "pending", paymentMethod: "paymob",
        fee: 500, periodCode: "2027_H1",
      });
    });
    await assertFails(as("sa").doc("delegate_requests/ren-unpaid").update({status: "approved", reviewedBy: "SA"}));
    await assertFails(as("tech").doc("delegate_requests/ren-unpaid").update({status: "approved", reviewedBy: "TECH"}));
    // Reject stays available. A paid renewal's status is frozen on the
    // client (webhook approves); this test only covers the unpaid deny.
    await assertSucceeds(as("sa").doc("delegate_requests/ren-unpaid").update({status: "rejected", reviewedBy: "SA", rejectionReason: "r"}));
  });

  test("TAS-711: «يخصم من الشركة» is approved by the server only, its method is fixed", async () => {
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const [id, ty] of [["cd-new", "new_delegate"], ["cd-ren", "renewal"]]) {
        await db.doc(`delegate_requests/${id}`).set({
          requestType: ty, status: "pending", organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
          orgCompanyCheck: "ok", paymentStatus: "pending", paymentMethod: "company_deduction",
          fee: 500, periodCode: "2027_H1",
        });
      }
      await db.doc("delegate_requests/pm-ren").set({
        requestType: "renewal", status: "pending", organizationUID: "o1", companyUID: "c1", supervisorUid: "sup",
        orgCompanyCheck: "ok", paymentStatus: "pending", paymentMethod: "paymob", fee: 500, periodCode: "2027_H1",
      });
      await db.doc("company_billing/c1").set({companyUID: "c1", balanceCents: 41667, cycle: 1});
      await db.doc("company_billing/c1/entries/r1_u1").set({companyUID: "c1", amountCents: 41667, cycle: 1});
    });
    for (const id of ["cd-new", "cd-ren"]) {
      await assertFails(as("sa").doc(`delegate_requests/${id}`).update({status: "approved", reviewedBy: "SA"}));
      await assertFails(as("tech").doc(`delegate_requests/${id}`).update({status: "approved", reviewedBy: "TECH"}));
      await assertFails(as("sa").doc(`delegate_requests/${id}`).update({paymentStatus: "paid"}));
    }
    // Reject stays a client action.
    await assertSucceeds(as("sa").doc("delegate_requests/cd-ren").update({
      status: "rejected", reviewedBy: "SA", rejectionReason: "r"}));
    // Technical support may reject (not approve) a pending company deduction;
    // the supervisor and company staff may not reject it.
    await assertFails(as("sup").doc("delegate_requests/cd-new").update({
      status: "rejected", reviewedBy: "SUP", rejectionReason: "r"}));
    await assertFails(as("admin1").doc("delegate_requests/cd-new").update({
      status: "rejected", reviewedBy: "ADM", rejectionReason: "r"}));
    await assertSucceeds(as("tech").doc("delegate_requests/cd-new").update({
      status: "rejected", reviewedBy: "TECH", rejectionReason: "r"}));
    // A rejected one is never approved afterwards.
    await assertFails(as("sa").doc("delegate_requests/cd-new").update({status: "approved", reviewedBy: "SA"}));
    // Nobody switches the method after create (Paymob <-> company_deduction).
    await assertFails(as("sa").doc("delegate_requests/pm-ren").update({paymentMethod: "company_deduction"}));
    await assertFails(as("sup").doc("delegate_requests/pm-ren").update({paymentMethod: "company_deduction"}));
    await assertFails(as("sa").doc("delegate_requests/cd-new").update({paymentMethod: "paymob"}));
    // The supervisor may create one (pending, unpaid).
    await assertSucceeds(as("sup").doc("delegate_requests/cd-created").set({
      requestType: "renewal", status: "pending", supervisorUid: "sup", createdBy: "sup",
      companyUID: "c1", organizationUID: "o1", paymentStatus: "pending", paymentMethod: "company_deduction",
      coveredDelegateUids: ["a"], periodCode: "2027_H1",
    }));
    // The company balance: super admin reads, nobody writes.
    await assertSucceeds(as("sa").doc("company_billing/c1").get());
    await assertSucceeds(as("sa").doc("company_billing/c1/entries/r1_u1").get());
    for (const u of ["tech", "sup", "hr1", "admin1", "oa1"]) {
      await assertFails(as(u).doc("company_billing/c1").get());
      await assertFails(as(u).doc("company_billing/c1/entries/r1_u1").get());
    }
    await assertFails(as("sa").doc("company_billing/c1").update({balanceCents: 0}));
    await assertFails(as("sa").doc("company_billing/c1/settlements/s1").set({amountCents: 1}));
  });


  test("TAS-727: known payment methods only, and any method must be settled before approval", async () => {
    const base = {requestType: "new_delegate", status: "pending", supervisorUid: "sup", createdBy: "sup",
      companyUID: "c1", organizationUID: "o1", paymentStatus: "pending"};
    // Create: unknown method refused, and none since the free period ended (TAS-722); the known ones pass.
    await assertFails(as("sup").doc("delegate_requests/m-bad").set({...base, paymentMethod: "cash_on_hand"}));
    await assertFails(as("sup").doc("delegate_requests/m-bad2").set({...base, paymentMethod: "not_required"}));
    for (const m of ["paymob", "company_deduction", "free_chain", "free_promotion", "branch_receipt", "instapay"]) {
      await assertSucceeds(as("sup").doc(`delegate_requests/m-${m}`).set({...base, paymentMethod: m}));
    }
    await assertFails(as("sup").doc("delegate_requests/m-none").set(base));
    // Approval: a free_chain (or legacy) request not yet waived/paid is refused for every role.
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const m of ["free_chain", "branch_receipt", "free_promotion"]) {
        await db.doc(`delegate_requests/ap-${m}`).set({...base, orgCompanyCheck: "ok", paymentMethod: m});
      }
      await db.doc("delegate_requests/ap-waived").set({...base, orgCompanyCheck: "ok",
        paymentMethod: "free_chain", paymentStatus: "waived", waivedReason: "free_chain"});
    });
    for (const id of ["ap-free_chain", "ap-branch_receipt", "ap-free_promotion"]) {
      for (const u of ["sa", "tech"]) {
        await assertFails(as(u).doc(`delegate_requests/${id}`).update({status: "approved", reviewedBy: u}));
      }
    }
    // Nobody flips a free_chain request to waived or to another method from a client after create.
    await assertFails(as("sup").doc("delegate_requests/ap-free_chain").update({paymentMethod: "paymob"}));
    // Waived by the server: approvable.
    await assertSucceeds(as("sa").doc("delegate_requests/ap-waived").update({status: "approved", reviewedBy: "SA"}));
  });

  test("TAS-727 (Grok review 2): a client creates a request unpaid only; free_chain starts pending", async () => {
    const base = {requestType: "new_delegate", status: "pending", supervisorUid: "sup", createdBy: "sup",
      companyUID: "c1", organizationUID: "o1"};
    // The bypass: free_chain (or paymob) with not_required would skip the trigger and pass approval.
    for (const [m, ps] of [["free_chain", "not_required"], ["paymob", "not_required"], ["free_chain", "failed"],
      ["company_deduction", "expired"]]) {
      await assertFails(as("sup").doc(`delegate_requests/ps-${m}-${ps}`).set({...base, paymentMethod: m, paymentStatus: ps}));
    }
    // free_chain must say pending (with no status it would stay open forever).
    await assertFails(as("sup").doc("delegate_requests/ps-fc-none").set({...base, paymentMethod: "free_chain"}));
    await assertSucceeds(as("sup").doc("delegate_requests/ps-fc-pending").set({...base, paymentMethod: "free_chain", paymentStatus: "pending"}));
    await assertSucceeds(as("sup").doc("delegate_requests/ps-paymob-none").set({...base, paymentMethod: "paymob"}));
  });

  // TAS-722 (Grok review 3): a client request starts pending, for every role that creates.
  test("TAS-722: no role creates a request that is already approved / rejected", async () => {
    let i = 0;
    for (const uid of ["sa", "oa1", "admin1", "hr1", "sup"]) {
      const doc = {requestType: "new_delegate", paymentMethod: "paymob", paymentStatus: "pending",
        supervisorUid: uid, createdBy: uid, companyUID: "c1", organizationUID: "o1"};
      for (const st of ["approved", "rejected", "cancelled", ""]) {
        await assertFails(as(uid).doc(`delegate_requests/st-${i++}`).set({...doc, status: st}), `${uid} ${st}`);
      }
      await assertSucceeds(as(uid).doc(`delegate_requests/st-${i++}`).set({...doc, status: "pending"}));
      // No status field at all (rules default it to pending).
      await assertSucceeds(as(uid).doc(`delegate_requests/st-${i++}`).set(doc));
    }
  });

  test("TAS-722: nobody turns a request into not_required, and not_required never approves a new_delegate/renewal", async () => {
    // orgCompanyCheck is a server mark: only the seeded docs below carry it.
    const base = {status: "pending", supervisorUid: "sup", createdBy: "sup",
      companyUID: "c1", organizationUID: "o1", paymentStatus: "pending"};
    const seeded = {...base, orgCompanyCheck: "ok"};
    // Create with not_required: refused for every role (the server writes it with the Admin SDK).
    for (const u of ["sup", "hr1", "admin1", "oa1", "sa"]) {
      for (const ty of ["new_delegate", "renewal"]) {
        await assertFails(as(u).doc(`delegate_requests/nr-${u}-${ty}`).set({...base, requestType: ty,
          paymentMethod: "paymob", paymentStatus: "not_required", coveredDelegateUids: ["a"]}));
      }
    }
    // Legitimate creates still pass: pending and the app's delete_delegate. Waived ended with the free period.
    await assertSucceeds(as("sup").doc("delegate_requests/ok-pending").set({...base, requestType: "new_delegate",
      paymentMethod: "paymob"}));
    await assertFails(as("hr1").doc("delegate_requests/waived-late").set({...base, requestType: "new_delegate",
      supervisorUid: "hr1", createdBy: "hr1", paymentMethod: "free_promotion", paymentStatus: "waived", fee: 0}));
    await assertSucceeds(as("sup").doc("delegate_requests/ok-delete").set({requestType: "delete_delegate",
      status: "pending", supervisorUid: "sup", createdBy: "sup", companyUID: "c1", organizationUID: "o1",
      paymentMethod: "free_promotion", fee: 0}));

    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      for (const m of ["paymob", "company_deduction"]) {
        for (const ty of ["new_delegate", "renewal"]) {
          await db.doc(`delegate_requests/up-${m}-${ty}`).set({...seeded, requestType: ty, paymentMethod: m,
            coveredDelegateUids: ["a"]});
          // A forged one already on not_required (written before this fix).
          await db.doc(`delegate_requests/forged-${m}-${ty}`).set({...seeded, requestType: ty, paymentMethod: m,
            paymentStatus: "not_required", coveredDelegateUids: ["a"]});
        }
      }
      // An old add_organization request from a pre-TAS-700 app.
      await db.doc("delegate_requests/old-addorg-1").set({...seeded, requestType: "add_organization",
        paymentMethod: "free_promotion", paymentStatus: "not_required", existingDelegateUid: "d1"});
      await db.doc("delegate_requests/old-addorg-2").set({...seeded, requestType: "add_organization",
        paymentMethod: "free_promotion", paymentStatus: "not_required", existingDelegateUid: "d1"});
    });
    for (const m of ["paymob", "company_deduction"]) {
      for (const ty of ["new_delegate", "renewal"]) {
        for (const u of ["sa", "tech"]) {
          // pending -> not_required, alone or with approval in one write.
          await assertFails(as(u).doc(`delegate_requests/up-${m}-${ty}`).update({paymentStatus: "not_required"}));
          await assertFails(as(u).doc(`delegate_requests/up-${m}-${ty}`).update({
            paymentStatus: "not_required", status: "approved", reviewedBy: u}));
          // A forged not_required is not settled.
          await assertFails(as(u).doc(`delegate_requests/forged-${m}-${ty}`).update({status: "approved", reviewedBy: u}));
        }
        await assertFails(as("sup").doc(`delegate_requests/up-${m}-${ty}`).update({paymentStatus: "not_required"}));
        await assertFails(as("admin1").doc(`delegate_requests/up-${m}-${ty}`).update({paymentStatus: "not_required"}));
      }
    }
    // Grok review 2 point 1: no type swap in the approving write, and a doc with no
    // requestType is a new_delegate for the payment check.
    await env.withSecurityRulesDisabled(async (ctx) => {
      const {requestType, ...noType} = {...seeded, requestType: "x", paymentMethod: "paymob"};
      await ctx.firestore().doc("delegate_requests/no-type").set(noType);
    });
    for (const m of ["paymob", "company_deduction"]) {
      for (const ty of ["new_delegate", "renewal"]) {
        for (const to of ["delete_delegate", "renewal", "new_delegate", "company_join_chain"]) {
          if (to === ty) continue;
          await assertFails(as("sa").doc(`delegate_requests/up-${m}-${ty}`).update({
            requestType: to, status: "approved", reviewedBy: "SA"}));
          await assertFails(as("sa").doc(`delegate_requests/up-${m}-${ty}`).update({requestType: to}));
        }
      }
    }
    for (const u of ["sa", "tech"]) {
      await assertFails(as(u).doc("delegate_requests/no-type").update({status: "approved", reviewedBy: u}));
      await assertFails(as(u).doc("delegate_requests/no-type").update({
        requestType: "delete_delegate", status: "approved", reviewedBy: u}));
    }
    // Writing the same type (or new_delegate on a type-less doc) is not a change.
    await assertSucceeds(as("sa").doc("delegate_requests/no-type").update({requestType: "new_delegate", reviewedBy: "SA"}));
    // The forged one can still be rejected.
    await assertSucceeds(as("sa").doc("delegate_requests/forged-paymob-renewal").update({
      status: "rejected", reviewedBy: "SA", rejectionReason: "r"}));
    // Old add_organization with not_required: super admin still rejects it; the not_required mark
    // does not block approval of a non new_delegate/renewal type in the payment check.
    await assertSucceeds(as("sa").doc("delegate_requests/old-addorg-1").update({
      status: "rejected", reviewedBy: "SA", rejectionReason: "r"}));
    await assertSucceeds(as("sa").doc("delegate_requests/old-addorg-2").update({reviewedBy: "SA"}));
  });

});

// TAS-722: after the free period (2027-01-01 Cairo) a new_delegate / renewal must name its
// payment method; a method-less one would pass approval as legacy. Same rules with the
// promo end moved into the past.
describe("delegate_requests after the free period (TAS-722)", () => {
  let env;
  const SRC = readFileSync(resolve(__dirname, "../../firestore.rules"), "utf8");
  const PROMO = "timestamp.date(2026, 12, 31)";
  before(async () => {
    if (SRC.split(PROMO).length !== 2) throw new Error("freePromotionEnded() date not found once");
    env = await initializeTestEnvironment({
      projectId: "demo-tashil-subs-rules",
      firestore: {rules: SRC.replace(PROMO, "timestamp.date(2020, 1, 1)")},
    });
  });
  after(async () => env.cleanup());
  beforeEach(async () => {
    await env.clearFirestore();
    await env.withSecurityRulesDisabled(async (ctx) => {
      const db = ctx.firestore();
      await db.doc("users/sup").set({role: "supervisor", organizationUID: "o1", companyUID: "c1"});
      await db.doc("organizations/o1").set({name: "o1"});
      await db.doc("organizations/o1/companies/c1").set({companyUID: "c1"});
    });
  });
  const as = (uid) => env.authenticatedContext(uid).firestore();
  const base = {status: "pending", supervisorUid: "sup", createdBy: "sup",
    companyUID: "c1", organizationUID: "o1", paymentStatus: "pending"};

  test("a new_delegate / renewal without paymentMethod is refused; with one it passes", async () => {
    await assertFails(as("sup").doc("delegate_requests/a1").set({...base, requestType: "new_delegate"}));
    await assertFails(as("sup").doc("delegate_requests/a2").set({...base}));
    await assertFails(as("sup").doc("delegate_requests/a3").set({...base, requestType: "renewal",
      coveredDelegateUids: ["a"]}));
    await assertSucceeds(as("sup").doc("delegate_requests/a4").set({...base, requestType: "new_delegate",
      paymentMethod: "paymob"}));
    await assertSucceeds(as("sup").doc("delegate_requests/a5").set({...base, requestType: "renewal",
      paymentMethod: "company_deduction", coveredDelegateUids: ["a"]}));
    // waived is refused after the free period (waivedWriteOk), unchanged.
    await assertFails(as("sup").doc("delegate_requests/a6").set({...base, requestType: "new_delegate",
      paymentMethod: "free_promotion", paymentStatus: "waived"}));
    // delete_delegate is not a payment request.
    await assertSucceeds(as("sup").doc("delegate_requests/a7").set({requestType: "delete_delegate",
      status: "pending", supervisorUid: "sup", createdBy: "sup", companyUID: "c1", organizationUID: "o1",
      paymentMethod: "free_promotion", fee: 0}));
  });

  // Grok review 3 point 1: a type the server reads as new_delegate but the rules did not
  // ('' / spaces / other case / non-string) skipped the method check; now refused on create.
  test("requestType must be one of the client types, written exactly", async () => {
    let i = 0;
    for (const t of ["", " ", " new_delegate", "New_Delegate", 1, null, "update_national_id",
      "add_organization", "company_join_chain"]) {
      await assertFails(as("sup").doc(`delegate_requests/b${i++}`).set({...base, requestType: t}));
    }
    await assertSucceeds(as("sup").doc("delegate_requests/b20").set({...base, paymentMethod: "paymob"}));
    // The allow-list keeps every client type, also with no paymentStatus at all.
    const {paymentStatus, ...noPay} = base;
    await assertSucceeds(as("sup").doc("delegate_requests/b21").set({...noPay, requestType: "new_delegate",
      paymentMethod: "paymob"}));
    await assertSucceeds(as("sup").doc("delegate_requests/b22").set({...noPay, requestType: "renewal",
      paymentMethod: "paymob", coveredDelegateUids: ["a"]}));
    await assertSucceeds(as("sup").doc("delegate_requests/b23").set({...noPay, requestType: "delete_delegate",
      paymentMethod: "free_promotion", fee: 0}));
  });
});
