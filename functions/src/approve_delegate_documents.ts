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
 * TAS-586: the transaction is approveRequestTx (delegate_approval_tx.ts),
 * shared with the Paymob auto-approval.
 *
 * Deploy: functions:tashil-mobile-notifications:approveDelegateDocuments
 */
import {getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {approverRoleFromClaims, parseInput, reasonMessage} from "./approve_delegate_documents_logic";
import {ApprovalError, approveRequestTx} from "./delegate_approval_tx";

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
    const db = getFirestore();

    let reviewerName = parsed.value.reviewerName;
    if (!reviewerName) {
      const u = (await db.collection("users").doc(callerUid).get()).data() || {};
      reviewerName = String(u.fullName ?? u.name ?? u.displayName ?? "").trim().slice(0, 120);
    }

    try {
      // TAS-586: the transaction body is shared with the Paymob auto-approval.
      const result = await db.runTransaction((tx) => approveRequestTx(db, tx, {
        requestId, organizationUIDs, reviewerName, actor: {kind: "staff", role, uid: callerUid},
      }));
      if (!result.alreadyApproved) {
        console.log("approveDelegateDocuments", {requestId, role, activated: result.activated,
          flipped: result.flipped, stamped: result.stamped, adminsCreated: result.adminsCreated,
          adminSkipped: result.adminSkipped ?? ""});
      }
      return result;
    } catch (e) {
      if (e instanceof ApprovalError) fail(e.reason, e.extra);
      throw e;
    }
  });
