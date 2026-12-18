/**
 * TAS-1020 (user decision 2026-12-15, option (a)): a chain admin's direct
 * delete removes the delegate from the company in every chain.
 *
 * The web used to delete one chain copy from the client; reconcileCompanyChainLinks
 * then rebuilt it from a copy in another chain of the same company. Pure
 * helpers for the deleteDelegateFromAllChains callable live here.
 */
import {DeleteApprover, deleteApproverFromClaims} from "./delete_delegate_request_logic";

export type Data = Record<string, unknown>;

/** Firestore batch limit. */
export const MAX_BATCH_OPS = 500;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function idOk(v: string): boolean {
  return v !== "" && !v.includes("/");
}

export interface DeleteAllChainsInput {
  organizationUID: string;
  companyUID: string;
  delegateId: string;
  reason: string;
}

export type DeleteAllChainsParse =
  | {ok: true; value: DeleteAllChainsInput}
  | {ok: false; reason: string};

export function parseDeleteAllChainsInput(data: unknown): DeleteAllChainsParse {
  const p = (data && typeof data === "object" ? data : {}) as Data;
  const organizationUID = str(p.organizationUID);
  const companyUID = str(p.companyUID);
  const delegateId = str(p.delegateId);
  if (!idOk(organizationUID) || !idOk(companyUID) || !idOk(delegateId)) {
    return {ok: false, reason: "invalid_ids"};
  }
  const reason = str(p.reason).slice(0, 500);
  if (!reason) return {ok: false, reason: "reason_required"};
  return {ok: true, value: {organizationUID, companyUID, delegateId, reason}};
}

/**
 * Super admin, technical support, or the admin of [organizationUID] (role and
 * chain from the ID-token claims, the same rule as approveDelegateDeleteRequest
 * and the web's setDelegateAccountStatus). A super admin impersonating a chain
 * admin carries that chain's org-admin claims, so it passes as that admin.
 */
export function deleteAllChainsCaller(token: unknown, organizationUID: string): DeleteApprover | null {
  const approver = deleteApproverFromClaims(token);
  if (!approver) return null;
  if (approver.kind === "org_admin" && approver.org !== organizationUID) return null;
  return approver;
}

export function deleteAllChainsMessage(reason: string): string {
  switch (reason) {
  case "not_allowed": return "حذف المندوب مباشرة للسوبر أدمن والدعم الفني وأدمن السلسلة بس.";
  case "company_not_in_chain": return "الشركة مش موجودة في السلسلة دي.";
  case "delegate_not_found": return "المندوب مش موجود في الشركة دي.";
  case "reason_required": return "اكتب سبب الحذف.";
  default: return "بيانات الحذف غير مكتملة.";
  }
}

/** The company notification text, the same as the web's old client batch. */
export function deletedDelegateMessage(fullName: string, publicId: string, reason: string): string {
  return `تم حذف المندوب ${fullName} (${publicId}) بواسطة إدارة المنظمة. سبب الحذف: ${reason}`;
}

/**
 * organizationName on the company notification: the chain's name
 * (trimmed and lower-cased like the web's normalizeName), else the caller's
 * name, else «إدارة المنظمة».
 */
export function notificationOrgName(orgName: unknown, callerName: unknown): string {
  return str(orgName).toLowerCase() || str(callerName) || "إدارة المنظمة";
}

/**
 * Requests to delete with the delegate: every request on it except an
 * approved delete request, kept for the audit trail (as onDeleteDelegate does;
 * cleanupTerminalRequests purges it after its TTL).
 */
export function requestToDelete(req: Data): boolean {
  return !(str(req.actionType) === "delete" && str(req.status) === "approved");
}

/**
 * How many request deletes fit in the one batch next to the copies and the
 * two notification docs. The rest are left to onDeleteDelegate, which deletes
 * them per chain when the copy goes.
 */
export function requestDeleteBudget(copies: number): number {
  return Math.max(0, MAX_BATCH_OPS - copies - 2);
}
