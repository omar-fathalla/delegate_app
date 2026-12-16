/**
 * TAS-666: pure checks for delete_delegate requests (user decision
 * 2026-12-10): a company supervisor asks to delete a delegate of its company
 * in any chain; the delete itself runs only after the super admin, technical
 * support, or the admin of a chain that holds the delegate approves it.
 *
 * - Approver chains and delete targets come from the delegate's copies in the
 *   request's company only (organizations/{org}/companies/{co}/delegates/{uid}),
 *   never from client-written fields (organizationUIDs, other companies).
 * - TAS-858 (user decision 2026-12-12, 1-b): the base (free) chain counts
 *   like any chain. Every delegate is linked to it (TAS-254), so its admin
 *   reviews almost every company's delete requests; TAS-666 had left it out.
 * - The caller's role and chain come from the ID-token claims (TAS-23).
 */

import {requestTypeOf} from "./request_type";

export const DELETE_REQUEST_TYPE = "delete_delegate";

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** Letters only, lower case ("Organization-Admin" -> "organizationadmin"). */
function roleKey(v: unknown): string {
  return typeof v === "string" ? v.toLowerCase().replace(/[^a-z]/g, "") : "";
}

const ORG_ADMIN_KEYS = new Set(["organizationadmin", "orgadmin"]);

export type DeleteApprover =
  | {kind: "super_admin"; org: ""}
  | {kind: "tech_support"; org: ""}
  | {kind: "org_admin"; org: string};

/** Approver from token claims only. Anything else returns null. */
export function deleteApproverFromClaims(token: unknown): DeleteApprover | null {
  const t = (token && typeof token === "object" ? token : {}) as Record<string, unknown>;
  const k = roleKey(t.role);
  if (k === "superadmin") return {kind: "super_admin", org: ""};
  if (k === "technicalsupport" || k === "techsupport") return {kind: "tech_support", org: ""};
  if (ORG_ADMIN_KEYS.has(k)) {
    const org = str(t.orgId) || str(t.organizationId);
    return org ? {kind: "org_admin", org} : null;
  }
  return null;
}

/** True for an org-admin role spelling on a users doc. */
export function isOrgAdminRole(role: unknown): boolean {
  return ORG_ADMIN_KEYS.has(roleKey(role));
}

export interface DeleteDecisionInput {
  requestId: string;
  approve: boolean;
  reason: string;
  reviewerName: string;
}

export type DecisionParse = {ok: true; value: DeleteDecisionInput} | {ok: false; reason: string};

export function parseDecisionInput(data: unknown): DecisionParse {
  const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
  const requestId = str(p.requestId);
  if (!requestId || requestId.includes("/")) return {ok: false, reason: "invalid_request_id"};
  if (typeof p.approve !== "boolean") return {ok: false, reason: "invalid_decision"};
  const reason = str(p.reason).slice(0, 500);
  if (!p.approve && !reason) return {ok: false, reason: "reason_required"};
  return {
    ok: true,
    value: {requestId, approve: p.approve, reason, reviewerName: str(p.reviewerName).slice(0, 120)},
  };
}

export function isDeleteRequest(req: Record<string, unknown>): boolean {
  return requestTypeOf(req) === DELETE_REQUEST_TYPE;
}

/** The delegate to delete: existingDelegateUid, else the request id. */
export function deleteTargetUid(req: Record<string, unknown>, requestId: string): string {
  const uid = str(req.existingDelegateUid);
  return uid && !uid.includes("/") ? uid : requestId;
}

export function requestCompanyUid(req: Record<string, unknown>): string {
  return str(req.companyUID) || str(req.companyId);
}

/**
 * A delegate copy belongs to the request's company when its path is
 * organizations/{org}/companies/{co}/delegates/{uid}, or (an older copy
 * outside that path) its companyUID field is the company.
 */
export function copyInCompany(path: string, data: Record<string, unknown>, companyUid: string): boolean {
  if (!companyUid) return false;
  const seg = path.split("/");
  if (seg.length === 6 && seg[0] === "organizations" && seg[2] === "companies" && seg[4] === "delegates") {
    return seg[3] === companyUid;
  }
  return (str(data.companyUID) || str(data.companyId)) === companyUid;
}

/**
 * Chains of the nested copies, sorted. TAS-858 (user decision 2026-12-12):
 * the base (free) chain counts too, so its admin sees and decides a delete
 * request for a delegate it holds in the request's company.
 */
export function approverOrgsFromCopies(paths: string[]): string[] {
  const out = new Set<string>();
  for (const p of paths) {
    const seg = p.split("/");
    if (seg.length === 6 && seg[0] === "organizations" && seg[2] === "companies" && seg[1]) {
      out.add(seg[1]);
    }
  }
  return [...out].sort();
}

/**
 * Who may decide. Super admin always; technical support and a chain admin
 * never on a request they created or supervise (as techRequestReviewOk); a
 * chain admin only for a chain in approverOrgs.
 */
export function deleteCallerDenied(
  approver: DeleteApprover,
  req: Record<string, unknown>,
  callerUid: string,
  approverOrgs: string[],
): string | null {
  if (approver.kind === "super_admin") return null;
  if (str(req.supervisorUid) === callerUid || str(req.createdBy) === callerUid) return "own_request";
  if (approver.kind === "tech_support") return null;
  return approverOrgs.includes(approver.org) ? null : "org_not_approver";
}

export type DeleteRequestState = "pending" | "resume" | "done" | "closed";

/**
 * pending: no decision yet. resume: approved by the callable but the cleanup
 * (copies, users, tracking) did not finish. done: approved and cleaned (or
 * approved by an old client). closed: rejected / cancelled / anything else.
 */
export function deleteRequestState(req: Record<string, unknown>): DeleteRequestState {
  const status = str(req.status).toLowerCase();
  if (status === "pending") return "pending";
  if (status !== "approved") return "closed";
  const review = (req.deleteReview && typeof req.deleteReview === "object" ?
    req.deleteReview : {}) as Record<string, unknown>;
  return review.cleanupDone === false ? "resume" : "done";
}

/** Stored delete targets from deleteReview (resume path). */
export function storedReview(req: Record<string, unknown>): {targets: string[]; approverOrgUids: string[]} {
  const review = (req.deleteReview && typeof req.deleteReview === "object" ?
    req.deleteReview : {}) as Record<string, unknown>;
  const list = (v: unknown) => Array.isArray(v) ? v.map(str).filter(Boolean) : [];
  return {targets: list(review.targets), approverOrgUids: list(review.approverOrgUids)};
}

/** users/{uid} is deleted only for a field role (or none), as the app did. */
export function usersDocDeletable(role: unknown): boolean {
  const r = typeof role === "string" ? role.trim().toLowerCase() : "";
  return r === "" || r === "delegate" || r === "promoter";
}

export function deleteReasonMessage(reason: string): string {
  switch (reason) {
  case "not_approver": return "الموافقة على طلبات الحذف للسوبر أدمن والدعم الفني وأدمن السلسلة بس.";
  case "own_request": return "مينفعش تراجع طلب انت اللي عامله.";
  case "org_not_approver": return "المندوب ده مش في سلسلتك، فالطلب مش ليك.";
  case "not_in_company": return "المندوب مش موجود في شركة الطلب، فالطلب مايتنفذش.";
  case "not_delete_request": return "الطلب ده مش طلب حذف.";
  case "not_pending": return "الطلب اتراجع قبل كده.";
  case "request_not_found": return "الطلب مش موجود.";
  case "reason_required": return "اكتب سبب الرفض.";
  default: return "بيانات الطلب غير مكتملة.";
  }
}

export interface RequestNotification {
  id: string;
  doc: Record<string, unknown>;
}

/** One alert per chain admin; fixed ids so a retried trigger sends nothing new. */
export function chainAdminNotifications(
  requestId: string,
  req: Record<string, unknown>,
  admins: {uid: string; org: string}[],
): RequestNotification[] {
  const sup = str(req.supervisorName) || "المشرف";
  const name = str(req.fullName) || "مندوب";
  const company = str(req.companyName);
  return admins.map((a) => ({
    id: `delete_request_${requestId}_${a.uid}`,
    doc: {
      delegateUid: a.uid,
      title: "طلب حذف مندوب",
      body: `${sup} طالب حذف المندوب ${name}${company ? ` (${company})` : ""}. راجع الطلب من «طلبات المناديب».`,
      type: "delegate_delete_request",
      requestId,
      // The app's org-admin query filters on organizationId (TAS-851).
      organizationUID: a.org,
      organizationId: a.org,
      companyUID: requestCompanyUid(req),
      isRead: false,
    },
  }));
}

/** The supervisor's alert for the decision (fixed id: sent once). */
export function supervisorDecisionNotification(
  requestId: string,
  req: Record<string, unknown>,
  approved: boolean,
  reason: string,
  reviewerName: string,
  reviewerKind: DeleteApprover["kind"] = "super_admin",
): RequestNotification | null {
  const sup = str(req.supervisorUid);
  if (!sup) return null;
  const name = str(req.fullName) || "المندوب";
  return {
    id: `delete_request_decision_${requestId}`,
    doc: {
      delegateUid: sup,
      title: approved ? "تمت الموافقة على حذف المندوب" : "تم رفض طلب حذف المندوب",
      body: approved ?
        `تمت الموافقة على طلب حذف المندوب ${name} وحذفه نهائياً من المنظومة.` :
        `تم رفض طلب حذف المندوب ${name}. السبب: ${reason}`,
      type: approved ? "delegate_deleted" : "subscription_rejected",
      requestId,
      senderName: reviewerName,
      senderRole: SENDER_ROLE[reviewerKind],
      isRead: false,
    },
  };
}

/** Same values the app writes for other request decisions. */
const SENDER_ROLE: Record<DeleteApprover["kind"], string> = {
  super_admin: "superAdmin",
  tech_support: "technicalSupport",
  org_admin: "organizationAdmin",
};
