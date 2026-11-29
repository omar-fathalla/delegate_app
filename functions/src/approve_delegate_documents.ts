/**
 * Callable approveDelegateDocuments (TAS-336).
 *
 * Technical support (and super-admin) approve a new_delegate /
 * add_organization request whose bound delegate docs already exist as
 * 'pending': one transaction moves the request to 'approved' and activates
 * every listed delegate doc with a status-only write (pending document
 * entries -> approved). The same write from the app was denied by the
 * rules' 1000-expression limit at 5+ document flips on one doc.
 *
 * Checks mirror firestore.rules exactly (approve_delegate_documents_logic.ts),
 * the role comes from token claims, time is server time. A retry after a
 * successful call returns {alreadyApproved: true} and writes nothing.
 *
 * TAS-492: in the same transaction it makes the request's supervisor an
 * admin (companies/{co}/admins/{supUid}) in every chain of the request where
 * it is not one yet. The rules let only the super-admin / the chain's admin
 * write admins, so technical support could not do it from the app. The
 * company record in each request chain must already exist (the app writes it
 * before the pending placeholders, firestore.rules nested delegates create).
 *
 * App Check: monitoring only (TAS-16 step 1: nothing is enforced until the
 * user approves enforcement). A call without a token is logged.
 *
 * Deploy: functions:tashil-mobile-notifications:approveDelegateDocuments
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {FieldValue} from "firebase-admin/firestore";
import {
  alreadyApplied,
  approverRoleFromClaims,
  boundDelegateId,
  boundProfileFields,
  checkRequest,
  liveNationalId,
  orgAllowed,
  parseInput,
  planActivation,
  reasonMessage,
  requestChains,
  requestUrlMap,
  subscriptionAmountFix,
  subscriptionBound,
  supervisorAdminRecord,
  supervisorAdminSkip,
} from "./approve_delegate_documents_logic";

const opts = {timeoutSeconds: 60, memory: "256MB" as const};

const CODE_FOR: Record<string, functions.https.FunctionsErrorCode> = {
  not_approver: "permission-denied",
  own_request: "permission-denied",
  org_not_in_request: "permission-denied",
  delegate_out_of_scope: "permission-denied",
  request_not_found: "not-found",
  delegate_not_found: "not-found",
};

function fail(reason: string, extra: Record<string, unknown> = {}): never {
  const code = CODE_FOR[reason] ?? "failed-precondition";
  throw new functions.https.HttpsError(code, reasonMessage(reason), {reason, ...extra});
}

export const approveDelegateDocuments = functions
  .region("us-central1")
  .runWith(opts)
  .https.onCall(async (data, ctx) => {
    if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.", {reason: "sign_in_required"});
    }
    if (!ctx.app) console.warn("approveDelegateDocuments: no App Check token (monitoring only)");
    const role = approverRoleFromClaims(ctx.auth.token);
    if (!role) fail("not_approver");
    const parsed = parseInput(data);
    if (!parsed.ok) {
      throw new functions.https.HttpsError("invalid-argument", "بيانات الطلب غير مكتملة.", {reason: parsed.reason});
    }
    const {requestId, organizationUIDs} = parsed.value;
    const callerUid = ctx.auth.uid;
    const db = admin.firestore();

    let reviewerName = parsed.value.reviewerName;
    if (!reviewerName) {
      const u = (await db.collection("users").doc(callerUid).get()).data() || {};
      reviewerName = String(u.fullName ?? u.name ?? u.displayName ?? "").trim().slice(0, 120);
    }

    return db.runTransaction(async (tx) => {
      const reqRef = db.collection("delegate_requests").doc(requestId);
      const reqSnap = await tx.get(reqRef);
      if (!reqSnap.exists) fail("request_not_found");
      const req = reqSnap.data() || {};
      const delegateId = boundDelegateId(requestId, req);
      const companyUID = typeof req.companyUID === "string" ? req.companyUID.trim() : "";
      if (!delegateId || !companyUID) fail("no_bound_delegate");

      const refs = organizationUIDs.map((org) => db
        .collection("organizations").doc(org)
        .collection("companies").doc(companyUID)
        .collection("delegates").doc(delegateId));
      const supUid = typeof req.supervisorUid === "string" ? req.supervisorUid.trim() : "";
      const isAddOrg = (typeof req.requestType === "string" ? req.requestType.trim() : "") === "add_organization";
      // TAS-492: every read happens here, before alreadyApplied and before any write.
      const chains = requestChains(req);
      const companyRef = (org: string) => db
        .collection("organizations").doc(org).collection("companies").doc(companyUID);
      const [docSnaps, supSnap, ownSnap, chainSnaps] = await Promise.all([
        Promise.all(refs.map((r) => tx.get(r))),
        supUid ? tx.get(db.collection("users").doc(supUid)) : Promise.resolve(null),
        isAddOrg
          ? tx.get(db.collectionGroup("delegates").where("uid", "==", delegateId).limit(25))
          : Promise.resolve(null),
        Promise.all(chains.map(async (org) => {
          const [company, adminDoc] = await Promise.all([
            tx.get(companyRef(org)),
            supUid ? tx.get(companyRef(org).collection("admins").doc(supUid)) : Promise.resolve(null),
          ]);
          return {org, companyExists: company.exists, adminExists: adminDoc?.exists === true};
        })),
      ]);
      const docs = docSnaps.map((s) => (s.exists ? (s.data() || {}) : null));

      if (alreadyApplied(requestId, req, docs)) {
        return {ok: true, alreadyApproved: true, activated: 0, flipped: 0, stamped: 0, adminsCreated: 0};
      }
      const reqOk = checkRequest(role, callerUid, requestId, req);
      if (!reqOk.ok) fail(reqOk.reason);
      for (const c of chainSnaps) {
        if (!c.companyExists) fail("company_not_in_chain", {organizationUID: c.org});
      }

      const supOrg = String(supSnap?.data()?.organizationUID ?? "").trim();
      const urls = requestUrlMap(req);
      const reviewedAt = new Date().toISOString();
      const targetPaths = new Set(refs.map((r) => r.path));
      const requestNid = typeof req.nationalId === "string" ? req.nationalId.trim() : "";
      const nationalId = isAddOrg
        ? liveNationalId(
          (ownSnap?.docs ?? []).filter((d) => !targetPaths.has(d.ref.path)).map((d) => d.data() || {}),
          requestNid)
        : requestNid;
      const updates: Array<[admin.firestore.DocumentReference, admin.firestore.UpdateData<admin.firestore.DocumentData>]> = [];
      let flipped = 0;
      let stamped = 0;
      for (let i = 0; i < refs.length; i++) {
        const org = organizationUIDs[i];
        if (!orgAllowed(org, req, supOrg)) fail("org_not_in_request", {organizationUID: org});
        const d = docs[i];
        if (!d) fail("delegate_not_found", {organizationUID: org});
        const plan = planActivation(org, companyUID, requestId, d, urls, reviewerName, reviewedAt,
          {addOrganization: isAddOrg});
        if (!plan.ok) fail(plan.reason, {organizationUID: org, documentKey: plan.documentKey ?? null});
        if ("skip" in plan) continue;
        if ("stamp" in plan) {
          updates.push([refs[i], {...plan.stamp, updatedAt: FieldValue.serverTimestamp()}]);
          stamped++;
          continue;
        }
        if (!subscriptionBound(requestId, req, d)) fail("subscription_mismatch", {organizationUID: org});
        flipped += plan.flipped;
        const bound = boundProfileFields(req, nationalId, d, urls);
        const u: admin.firestore.UpdateData<admin.firestore.DocumentData> = {
          ...bound.set,
          ...plan.update,
          updatedAt: FieldValue.serverTimestamp(),
        };
        for (const f of bound.del) u[f] = FieldValue.delete();
        const amount = subscriptionAmountFix(req, d);
        if (amount !== null) u["subscription.amountDue"] = amount;
        updates.push([refs[i], u]);
      }
      // TAS-492: the supervisor becomes an admin where it is not one (never overwritten).
      const missingAdmins = chainSnaps.filter((c) => !c.adminExists).map((c) => c.org);
      const adminSkipped = missingAdmins.length > 0
        ? supervisorAdminSkip(supUid, supSnap?.exists ? (supSnap.data() || {}) : null, companyUID)
        : "";
      const adminsCreated = adminSkipped ? 0 : missingAdmins.length;
      for (const [ref, u] of updates) tx.update(ref, u);
      if (!adminSkipped) {
        for (const org of missingAdmins) {
          tx.set(companyRef(org).collection("admins").doc(supUid), {
            ...supervisorAdminRecord(req, org, supUid, companyUID),
            updatedAt: FieldValue.serverTimestamp(),
          });
        }
      }
      tx.update(reqRef, {
        status: "approved",
        reviewedBy: reviewerName,
        reviewedAt,
        // N-9: the live national ID the add_organization approval used.
        ...(isAddOrg && nationalId ? {nationalId, nationalityID: nationalId} : {}),
        updatedAt: FieldValue.serverTimestamp(),
      });
      // TAS-491: autoLinked targets only get the binding stamped (not activated).
      const activated = updates.length - stamped;
      console.log("approveDelegateDocuments", {requestId, role, activated, flipped, stamped, adminsCreated, adminSkipped});
      return {ok: true, alreadyApproved: false, activated, flipped, stamped, adminsCreated,
        ...(adminSkipped ? {adminSkipped} : {})};
    });
  });
