/**
 * TAS-727: «مجاني (السلسلة الأساسية)».
 *
 * getCompanySubscriptionTerms: the add form and the renewal screen ask the
 * server whether the company is only in free chains ({freeChainOnly}).
 * verifyFreeChainRequest: a new request with paymentMethod free_chain is
 * checked again on the server. Free: paymentStatus waived (only the server
 * may write waived after the free period, waivedWriteOk). Not free: the
 * request is rejected (statusReason not_free_chain) with a notification, so
 * it does not block a new request for the same person (Grok point 1).
 *
 * Deploy: functions:tashil-mobile-notifications:getCompanySubscriptionTerms,
 *         functions:tashil-mobile-notifications:verifyFreeChainRequest
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, Firestore, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {approverRoleFromClaims} from "./approve_delegate_documents_logic";
import {companyChains, loadFreeChains} from "./company_chain_autolink";
import {requestOrganizationIds} from "./request_org_company";
import {
  COMPANY_ADMIN_HR_ROLES,
  NOT_FREE_CHAIN_MESSAGE,
  NOT_FREE_CHAIN_REASON,
  freeChainRequestToVerify,
  isFreeChainOnly,
} from "./free_chain_logic";
import {requestTypeOf} from "./request_type";

if (getApps().length === 0) initializeApp();

type Db = Firestore;
type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** The company's chains plus [extraOrgIds] are all free chains. */
export async function companyFreeChainOnly(db: Db, companyUID: string, extraOrgIds: string[]): Promise<boolean> {
  if (!companyUID) return false;
  const [chains, free] = await Promise.all([companyChains(db, companyUID), loadFreeChains(db)]);
  return isFreeChainOnly([...chains.map((c) => c.id), ...extraOrgIds], free);
}

/** Callable body: company staff for their own company, or the super admin. */
export async function companySubscriptionTerms(
  db: Db, callerUid: string, superAdmin: boolean, companyUID: string,
): Promise<{freeChainOnly: boolean}> {
  if (!superAdmin) {
    const u = (await db.collection("users").doc(callerUid).get()).data() || {};
    const role = str(u.role);
    const own = str(u.companyUID || u.companyId);
    if (!COMPANY_ADMIN_HR_ROLES.has(role) || !own || own !== companyUID) {
      throw new functions.https.HttpsError("permission-denied", "مش مسموح.", {reason: "not_company_staff"});
    }
  }
  // The new request lands on the base chain (TAS-254): count the free chains in.
  const base = [...await loadFreeChains(db)];
  return {freeChainOnly: await companyFreeChainOnly(db, companyUID, base)};
}

export const getCompanySubscriptionTerms = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 30, memory: "256MB"})
  .https.onCall(async (data, ctx) => {
    if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.", {reason: "sign_in_required"});
    }
    const companyUID = str((data as Data | null)?.companyUID);
    if (!companyUID || companyUID.includes("/")) {
      throw new functions.https.HttpsError("invalid-argument", "الشركة غير محددة.", {reason: "bad_company"});
    }
    const superAdmin = approverRoleFromClaims(ctx.auth.token) === "super_admin";
    return companySubscriptionTerms(getFirestore(), ctx.auth.uid, superAdmin, companyUID);
  });

/** Trigger body: waived when free, else rejected. Idempotent (retries do nothing). */
export async function verifyFreeChain(db: Db, requestId: string): Promise<"waived" | "rejected" | "skipped"> {
  const ref = db.collection("delegate_requests").doc(requestId);
  const first = (await ref.get()).data() as Data | undefined;
  if (!first || !freeChainRequestToVerify(first)) return "skipped";
  const isNew = requestTypeOf(first) === "new_delegate";
  const free = isNew && await companyFreeChainOnly(db, str(first.companyUID || first.companyId),
    requestOrganizationIds(first));
  const outcome = await db.runTransaction(async (tx) => {
    const d = (await tx.get(ref)).data() as Data | undefined;
    if (!d || !freeChainRequestToVerify(d)) return "skipped" as const;
    if (free) {
      tx.update(ref, {paymentStatus: "waived", waivedReason: "free_chain", waivedAt: FieldValue.serverTimestamp()});
      return "waived" as const;
    }
    tx.update(ref, {
      status: "rejected",
      statusReason: NOT_FREE_CHAIN_REASON,
      rejectionReason: NOT_FREE_CHAIN_MESSAGE,
      reviewedBy: "النظام",
      reviewedAt: new Date().toISOString(),
    });
    return "rejected" as const;
  });
  if (outcome !== "rejected") return outcome;
  const org = str(first.organizationUID || first.organizationId);
  const co = str(first.companyUID || first.companyId);
  if (org && co) {
    const del = db.doc(`organizations/${org}/companies/${co}/delegates/${requestId}`);
    if ((await del.get()).exists) {
      await del.update({status: "rejected", statusReason: NOT_FREE_CHAIN_REASON, updatedAt: FieldValue.serverTimestamp()});
    }
  }
  const sup = str(first.supervisorUid);
  if (sup) {
    await db.collection("notifications").doc(`free_chain_rejected_${requestId}`).set({
      delegateUid: sup,
      requestId,
      title: "تم رفض طلب اشتراك المندوب",
      body: `تم رفض طلب المندوب ${str(first.fullName)}. السبب: ${NOT_FREE_CHAIN_MESSAGE}`,
      type: "subscription_rejected",
      senderName: "الإدارة العامة",
      senderRole: "superAdmin",
      isRead: false,
      createdAt: FieldValue.serverTimestamp(),
    });
  }
  return outcome;
}

export const verifyFreeChainRequest = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB"})
  .firestore.document("delegate_requests/{requestId}")
  .onCreate(async (_snap, context) => {
    const requestId = String(context.params.requestId || "");
    const outcome = await verifyFreeChain(getFirestore(), requestId);
    if (outcome !== "skipped") console.log(JSON.stringify({event: "free_chain_request", requestId, outcome}));
    return null;
  });
