/**
 * TAS-336: pure checks for approveDelegateDocuments.
 *
 * The callable does, in one transaction, what the technical-support
 * request-approval batch did from the app: delegate_requests/{rid} goes
 * from 'pending' to 'approved' and every bound delegate doc that is still
 * 'pending' is activated with a status-only write (each 'pending' document
 * entry flips to 'approved'). The rules priced every flip at about 35
 * expressions, so 5+ flips on one doc hit the 1000-expression limit.
 *
 * Every check below mirrors firestore.rules (no new permission):
 * - request: requestTechReviewOk / techRequestReviewOk,
 *   newDelegateApprovalPaymentOk, requestApprovalOrgCheckOk;
 * - delegate doc: staffDocsApproveOk techSignup branch, techFlipOk,
 *   flipAt / reqUrlMap, techReqOk.
 * The caller's role comes from the ID-token custom claims, never from
 * users/{uid}.role (TAS-23).
 */

import {supervisorChainAllowed} from "./base_chain";
import {requestTypeOf} from "./request_type";

export type ApproverRole = "super_admin" | "tech_support";

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/**
 * TAS-722 (Grok review 3): the request type as the rules read it. Trimming
 * or defaulting '' to new_delegate let a request the rules saw as another
 * type pass here as a new_delegate. TAS-780: moved to request_type.ts so
 * every function reads it the same way; re-exported here for old callers.
 */
export {requestTypeOf};

/** Letters only, lower case ("Super_Admin " -> "superadmin"), like normRoleStr. */
function roleKey(v: unknown): string {
  return typeof v === "string" ? v.toLowerCase().replace(/[^a-z]/g, "") : "";
}

/** Approver role from token claims only. Anything else returns null. */
export function approverRoleFromClaims(token: unknown): ApproverRole | null {
  const t = (token && typeof token === "object" ? token : {}) as Record<string, unknown>;
  const k = roleKey(t.role);
  if (k === "superadmin") return "super_admin";
  if (k === "technicalsupport" || k === "techsupport") return "tech_support";
  return null;
}

/**
 * TAS-446: technical support now approves every request through this
 * callable (no client batch fallback), and the app has no chain cap any
 * more. 100 targets = 101 transaction writes, far below the 500 limit.
 */
export const MAX_TARGETS = 100;
/** techFlipOk: n.size() <= 8. */
export const MAX_DOCUMENTS = 8;

export interface ApprovalInput {
  requestId: string;
  organizationUIDs: string[];
  reviewerName: string;
}

export type InputResult = {ok: true; value: ApprovalInput} | {ok: false; reason: string};

export function parseInput(data: unknown): InputResult {
  const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
  const requestId = str(p.requestId);
  if (!requestId || requestId.includes("/")) return {ok: false, reason: "invalid_request_id"};
  const raw = p.organizationUIDs;
  if (!Array.isArray(raw) || raw.length === 0 || raw.length > MAX_TARGETS) {
    return {ok: false, reason: "invalid_targets"};
  }
  const orgs: string[] = [];
  for (const o of raw) {
    const id = str(o);
    if (!id || id.includes("/")) return {ok: false, reason: "invalid_targets"};
    if (!orgs.includes(id)) orgs.push(id);
  }
  const reviewerName = str(p.reviewerName).slice(0, 120);
  return {ok: true, value: {requestId, organizationUIDs: orgs, reviewerName}};
}

export type Decision = {ok: true} | {ok: false; reason: string};

/** Delegate doc id bound to the request (techReqOk). */
export function boundDelegateId(requestId: string, req: Record<string, unknown>): string {
  const ty = requestTypeOf(req);
  return ty === "add_organization" ? str(req.existingDelegateUid) : requestId;
}

/**
 * Request-level checks for a 'pending' request (techRequestReviewOk,
 * newDelegateApprovalPaymentOk, requestApprovalOrgCheckOk).
 */
export function checkRequest(
  role: ApproverRole,
  callerUid: string,
  requestId: string,
  req: Record<string, unknown>,
): Decision {
  const ty = requestTypeOf(req);
  if (ty !== "new_delegate" && ty !== "add_organization") return {ok: false, reason: "unsupported_request_type"};
  if (str(req.actionType) === "update_national_id") return {ok: false, reason: "unsupported_request_type"};
  if (req.status !== "pending") return {ok: false, reason: "request_not_pending"};
  const caller = checkStaffCaller(role, callerUid, requestId, req);
  if (!caller.ok) return caller;
  // TAS-711 (Grok point 5): a company_deduction request is approved only by
  // the super admin's approveCompanyDeductionRequest (it bills the company).
  // This staff path never approves an unsettled one, for any role.
  if (str(req.paymentMethod) === "company_deduction"
    && !["paid", "waived"].includes(str(req.paymentStatus))) {
    return {ok: false, reason: "company_deduction_needs_decision"};
  }
  return checkRequestState(requestId, req);
}

/**
 * TAS-586: the staff-only part of checkRequest (who may approve this
 * request). The Paymob auto-approval has no caller and skips it, never
 * the request state below.
 */
export function checkStaffCaller(
  role: ApproverRole,
  callerUid: string,
  requestId: string,
  req: Record<string, unknown>,
): Decision {
  if (role === "tech_support"
    && (str(req.supervisorUid) === callerUid || str(req.createdBy) === callerUid)) {
    return {ok: false, reason: "own_request"};
  }
  // A delegate never approves itself (staffDocsApproveOk: auth.uid != delegateId).
  if (boundDelegateId(requestId, req) === callerUid) return {ok: false, reason: "own_request"};
  return {ok: true};
}

/** TAS-586: request checks that hold for every approver, staff or Paymob. */
export function checkRequestState(
  requestId: string, req: Record<string, unknown>,
  opts: {companyDeductionBilling?: boolean} = {},
): Decision {
  const ty = requestTypeOf(req);
  if (ty !== "new_delegate" && ty !== "add_organization") return {ok: false, reason: "unsupported_request_type"};
  if (str(req.actionType) === "update_national_id") return {ok: false, reason: "unsupported_request_type"};
  if (req.status !== "pending") return {ok: false, reason: "request_not_pending"};
  // TAS-749: the delegate's last copy was deleted (onDelegateLinkDeleted);
  // approving would bring a deleted delegate back.
  if (req.delegateDeletedAt != null) return {ok: false, reason: "delegate_deleted"};
  const method = str(req.paymentMethod);
  const pay = str(req.paymentStatus);
  // TAS-727 (Grok point 3): an allowlist. Any new_delegate with a payment
  // method (paymob, company_deduction, free_chain, legacy ones...) must be
  // settled; only a legacy request with no method is not checked here.
  // The one exception: approveCompanyDeductionRequest marks a company_deduction
  // request paid in the same transaction that approves it (TAS-711).
  const billedNow = opts.companyDeductionBilling === true && method === "company_deduction";
  // TAS-722: not_required is not settled for a new_delegate (the server
  // writes it only on update_national_id / doc_reupload).
  if (ty === "new_delegate" && method !== "" && !billedNow && !["paid", "waived"].includes(pay)) {
    return {ok: false, reason: method === "free_chain" ? "free_chain_unverified" : "payment_not_settled"};
  }
  if (req.orgCompanyCheck !== "ok") return {ok: false, reason: "org_company_check_not_ok"};
  if (!boundDelegateId(requestId, req)) return {ok: false, reason: "no_bound_delegate"};
  if (!str(req.companyUID)) return {ok: false, reason: "no_company"};
  return {ok: true};
}

/**
 * techReqOk org binding: the request's organizationUID, or for new_delegate
 * the supervisor's own organization or one of the request's organizationUIDs.
 * TAS-1189: the supervisor's organization does not count for a
 * baseChainExcluded request (an older staff app sends it).
 */
export function orgAllowed(orgId: string, req: Record<string, unknown>, supervisorOrg: string): boolean {
  const ty = requestTypeOf(req);
  if (orgId === str(req.organizationUID)) return true;
  if (ty !== "new_delegate") return false;
  const list = Array.isArray(req.organizationUIDs) ? req.organizationUIDs : [];
  return list.includes(orgId) || (orgId === supervisorOrg && supervisorChainAllowed(req, supervisorOrg));
}

/** reqUrlMap: request URL per document key ('#nidBack' = national ID back). */
export function requestUrlMap(req: Record<string, unknown>): Record<string, string> {
  const s = (k: string) => (typeof req[k] === "string" ? req[k] as string : "");
  return {
    "personalPhoto": s("profileImageUrl"),
    "nationalityId": s("nationalIdFrontUrl"),
    "#nidBack": s("nationalIdBackUrl"),
    "paymentReceipt": s("receiptImageUrl"),
    "electronicPaymentReceipt": s("receiptImageUrl"),
    "electronic_payment_receipt": s("receiptImageUrl"),
    // TAS-331: '<key>#p' = the request's Storage path for that key
    // (documentPath; '#nidBack#p' = the ID back's secondaryPath). '' on a
    // request written before TAS-331.
    "personalPhoto#p": s("profileImagePath"),
    "nationalityId#p": s("nationalIdFrontPath"),
    "#nidBack#p": s("nationalIdBackPath"),
    "paymentReceipt#p": s("receiptImagePath"),
    "electronicPaymentReceipt#p": s("receiptImagePath"),
    "electronic_payment_receipt#p": s("receiptImagePath"),
  };
}

/**
 * TAS-331 (flipAt / entryOk), strict since TAS-446: when the request has a
 * path for the key, the entry must carry that same path (a missing field
 * no longer passes). When the request has none, the entry may only have
 * no path or ''.
 */
function pathMatches(entry: Record<string, unknown>, field: string, expected: string | undefined): boolean {
  const want = expected ?? "";
  const has = Object.prototype.hasOwnProperty.call(entry, field);
  if (want === "") return !has || entry[field] === "" || entry[field] === null;
  return has && entry[field] === want;
}

function isApprovedEntry(e: Record<string, unknown>): boolean {
  return typeof e.documentStatus === "string" && e.documentStatus.toLowerCase() === "approved";
}

function hasContent(e: Record<string, unknown>): boolean {
  const nonEmpty = (k: string) => typeof e[k] === "string" && (e[k] as string) !== "";
  return nonEmpty("documentURL") || nonEmpty("secondaryURL")
    || nonEmpty("documentPath") || nonEmpty("secondaryPath");
}

/**
 * An entry bound to the request: its key is a request document key and its
 * URL and Storage path (and the ID back's) are the request's.
 */
export function entryBound(entry: Record<string, unknown>, urls: Record<string, string>): boolean {
  const key = typeof entry.documentKey === "string" ? entry.documentKey : "";
  const url = typeof entry.documentURL === "string" ? entry.documentURL : "";
  const expected = Object.prototype.hasOwnProperty.call(urls, key) && !key.includes("#") ? urls[key] : null;
  if (expected === null || expected !== url) return false;
  if (!pathMatches(entry, "documentPath", urls[key + "#p"])) return false;
  if (key === "nationalityId") {
    const back = typeof entry.secondaryURL === "string" ? entry.secondaryURL : "";
    if (back !== urls["#nidBack"]) return false;
    if (!pathMatches(entry, "secondaryPath", urls["#nidBack#p"])) return false;
  }
  return true;
}

/** Top-level photo / ID / receipt URL and path fields a delegate doc carries. */
const PATH_FIELDS: Array<[string, string]> = [
  ["profileImagePath", "personalPhoto#p"],
  ["nationalIdFrontPath", "nationalityId#p"],
  ["nationalIdBackPath", "#nidBack#p"],
  ["receiptImagePath", "paymentReceipt#p"],
];
const ALWAYS_URL_FIELDS: Array<[string, string]> = [
  ["profileImageUrl", "personalPhoto"],
  ["nationalIdFrontUrl", "nationalityId"],
  ["nationalIdBackUrl", "#nidBack"],
];
const IF_PRESENT_URL_FIELDS: Array<[string, string]> = [
  ["receiptImageUrl", "paymentReceipt"],
  ["personalPhotoURL", "personalPhoto"],
  ["photoURL", "personalPhoto"],
];

export interface BoundFields {
  set: Record<string, string>;
  /** Fields to delete (a path the request does not have). */
  del: string[];
}

/**
 * TAS-446 (Grok review 2, point 1): the step-1 placeholder a technical
 * support account creates is 'pending' and bound to nothing in the rules.
 * The approval therefore writes the identity, URL and Storage path fields
 * from the request itself (what techCreateBound compared), so the active
 * doc always matches the request whatever the placeholder held. Identity
 * fields are written only when the request has a value (an older request
 * without one keeps the doc's).
 */
export function boundProfileFields(
  req: Record<string, unknown>,
  nationalId: string,
  doc: Record<string, unknown>,
  urls: Record<string, string>,
): BoundFields {
  const set: Record<string, string> = {};
  const del: string[] = [];
  const fullName = str(req.fullName);
  const phone = str(req.phoneNumber);
  if (fullName) set.fullName = fullName;
  if (phone) set.phoneNumber = phone;
  if (nationalId) {
    set.nationalId = nationalId;
    set.nationalityID = nationalId;
  }
  for (const [field, key] of ALWAYS_URL_FIELDS) set[field] = urls[key] ?? "";
  for (const [field, key] of IF_PRESENT_URL_FIELDS) {
    if (Object.prototype.hasOwnProperty.call(doc, field)) set[field] = urls[key] ?? "";
  }
  for (const [field, key] of PATH_FIELDS) {
    const p = urls[key] ?? "";
    if (p) set[field] = p;
    else if (Object.prototype.hasOwnProperty.call(doc, field)) del.push(field);
  }
  return {set, del};
}

/**
 * N-9 on the server: add_organization uses the delegate's live national ID
 * (an active doc first, then any doc), never a stale copy on the request.
 * Candidates are the delegate's docs outside the approval targets.
 */
export function liveNationalId(candidates: Array<Record<string, unknown>>, fallback: string): string {
  const id = (d: Record<string, unknown>) => str(d.nationalId) || str(d.nationalityID);
  const active = candidates.find((d) => typeof d.status === "string"
    && d.status.toLowerCase() === "active" && id(d) !== "");
  if (active) return id(active);
  const any = candidates.find((d) => id(d) !== "");
  return any ? id(any) : str(fallback);
}

export interface Activation {
  status: "active";
  reviewedBy: string;
  reviewedAt: string;
  approvedRequestId: string;
  documents?: unknown[];
}

export type ActivationResult =
  | {ok: true; update: Activation; flipped: number}
  /** TAS-446: already active from this request (an interrupted batch). */
  | {ok: true; skip: true}
  /** TAS-446: active by the server's autoLink; only the binding is stamped. */
  | {ok: true; stamp: {approvedRequestId: string; reviewedBy: string; reviewedAt: string}}
  | {ok: false; reason: string; documentKey?: string};

/**
 * One bound delegate doc: status 'pending' -> 'active' and every 'pending'
 * entry -> 'approved' with only documentStatus / reviewedBy / reviewedAt
 * changed. Same as the app's buildStatusOnlyActivation, plus the rules'
 * checks (techSignup, techFlipOk, flipAt, techReqOk path binding).
 *
 * TAS-446: every entry that is not already 'approved' and carries a URL or
 * a path must be bound to the request too (not only the pending ones), and
 * a doc already active from this same request is skipped instead of
 * failing. Rejected / inactive docs stay denied: technical support cannot
 * move them back to 'pending' (firestore.rules staffDocsApproveOk), the
 * super-admin approves those.
 */
export function planActivation(
  orgId: string,
  companyUID: string,
  requestId: string,
  doc: Record<string, unknown>,
  urls: Record<string, string>,
  reviewerName: string,
  reviewedAtIso: string,
  opts: {addOrganization?: boolean} = {},
): ActivationResult {
  if (doc.statusReason === "delete") return {ok: false, reason: "delegate_marked_for_delete"};
  const st = typeof doc.status === "string" ? doc.status.toLowerCase() : "";
  if (st === "active") {
    const inScope = doc.companyUID === companyUID && doc.organizationUID === orgId;
    if (doc.approvedRequestId === requestId && inScope) {
      return {ok: true, skip: true};
    }
    // TAS-491: the server's autoLink (autoLinkOnDelegateWrite /
    // autoLinkOnCompanyJoin) copies an active delegate into every chain of
    // its company, so an add_organization target is often already active.
    // Its approvedRequestId (if any) is copied from the source chain
    // (AUTO_LINK_COPY_FIELDS) and means nothing here. Nothing to activate
    // or flip: only the request binding is stamped, so a retry is
    // idempotent. add_organization only: a new_delegate target must be
    // created and checked (subscription) by this request.
    if (opts.addOrganization === true && doc.autoLinked === true && inScope) {
      return {ok: true, stamp: {approvedRequestId: requestId, reviewedBy: reviewerName, reviewedAt: reviewedAtIso}};
    }
    return {ok: false, reason: "delegate_active_other_request"};
  }
  if (doc.status !== "pending" && doc.status !== "Pending") return {ok: false, reason: "delegate_not_pending"};
  if (doc.companyUID !== companyUID || doc.organizationUID !== orgId) {
    return {ok: false, reason: "delegate_out_of_scope"};
  }
  const update: Activation = {
    status: "active",
    reviewedBy: reviewerName,
    reviewedAt: reviewedAtIso,
    approvedRequestId: requestId,
  };
  const raw = doc.documents;
  if (raw === undefined || raw === null) return {ok: true, update, flipped: 0};
  if (!Array.isArray(raw) || raw.length > MAX_DOCUMENTS) return {ok: false, reason: "too_many_documents"};
  let flipped = 0;
  const out: unknown[] = [];
  for (const e of raw) {
    if (!e || typeof e !== "object") {
      out.push(e);
      continue;
    }
    const entry = e as Record<string, unknown>;
    const key = typeof entry.documentKey === "string" ? entry.documentKey : "";
    const pending = entry.documentStatus === "pending";
    if (!pending) {
      if (!isApprovedEntry(entry) && hasContent(entry) && !entryBound(entry, urls)) {
        return {ok: false, reason: "document_url_mismatch", documentKey: key};
      }
      out.push(e);
      continue;
    }
    if (!entryBound(entry, urls)) return {ok: false, reason: "document_url_mismatch", documentKey: key};
    out.push({...entry, documentStatus: "approved", reviewedBy: reviewerName, reviewedAt: reviewedAtIso});
    flipped++;
  }
  update.documents = out;
  return {ok: true, update, flipped};
}

/**
 * TAS-446: a new_delegate placeholder's subscription mirror, when present,
 * must be this request's (registrationRequestId). The amount is not a
 * reason to refuse: the fee can change after registration (a Paymob
 * re-quote, persistRecomputedQuote), so the activation writes the
 * request's fee instead (subscriptionAmountFix). Coverage is decided from
 * delegate_requests either way.
 */
export function subscriptionBound(
  requestId: string,
  req: Record<string, unknown>,
  doc: Record<string, unknown>,
): boolean {
  const ty = requestTypeOf(req);
  if (ty !== "new_delegate") return true;
  const sub = doc.subscription;
  if (!sub || typeof sub !== "object") return true;
  return (sub as Record<string, unknown>).registrationRequestId === requestId;
}

const cents = (v: number) => Math.round(v * 100);

/**
 * TAS-446 (Grok review 4, point 1): the new_delegate mirror's amountDue
 * set to the request's fee when they differ (compared in cents). Null =
 * nothing to write.
 */
export function subscriptionAmountFix(
  req: Record<string, unknown>,
  doc: Record<string, unknown>,
): number | null {
  const ty = requestTypeOf(req);
  if (ty !== "new_delegate") return null;
  const sub = doc.subscription;
  if (!sub || typeof sub !== "object") return null;
  const fee = typeof req.fee === "number" ? req.fee : 0;
  const due = (sub as Record<string, unknown>).amountDue;
  return typeof due === "number" && cents(due) === cents(fee) ? null : fee;
}

/** Replay: the request is approved and every target already carries the binding. */
export function alreadyApplied(
  requestId: string,
  req: Record<string, unknown>,
  docs: Array<Record<string, unknown> | null>,
): boolean {
  if (req.status !== "approved") return false;
  return docs.every((d) => d !== null
    && d.approvedRequestId === requestId
    && typeof d.status === "string" && d.status.toLowerCase() === "active");
}

/**
 * TAS-492: the chains of the request itself (never the client's list, never
 * the supervisor-copy chain): organizationUID, plus organizationUIDs for
 * new_delegate (orgAllowed accepts nothing else for add_organization).
 */
export function requestChains(req: Record<string, unknown>): string[] {
  const ty = requestTypeOf(req);
  const out: string[] = [];
  const add = (v: unknown) => {
    const id = str(v);
    if (id && !id.includes("/") && !out.includes(id)) out.push(id);
  };
  add(req.organizationUID);
  if (ty === "new_delegate" && Array.isArray(req.organizationUIDs)) {
    for (const v of req.organizationUIDs) add(v);
  }
  return out;
}

/** The chain's name as the app writes it (Request.nameForOrganization). */
export function requestChainName(req: Record<string, unknown>, orgId: string): string {
  const ids = Array.isArray(req.organizationUIDs) ? req.organizationUIDs.map(str) : [];
  const names = Array.isArray(req.organizationNames) ? req.organizationNames : [];
  const i = ids.indexOf(orgId);
  if (i >= 0 && i < names.length && str(names[i])) return str(names[i]);
  if (orgId === str(req.organizationUID) && str(req.organizationName)) return str(req.organizationName);
  return orgId;
}

/**
 * TAS-492 (review point 3): the server writes admins/{supUid} only for the
 * request's own supervisor, a users doc of the same company. Returns the
 * reason to skip ("" = write it). A skip never blocks the approval.
 */
export function supervisorAdminSkip(
  supUid: string,
  supDoc: Record<string, unknown> | null,
  companyUID: string,
): string {
  if (!supUid) return "no_supervisor";
  if (!supDoc) return "supervisor_not_found";
  const co = str(supDoc.companyUID) || str(supDoc.companyId);
  if (!co || co !== companyUID) return "supervisor_not_in_company";
  return "";
}

/** The admins/{supUid} record (same fields ensureCompanyInChains wrote from the app). */
export function supervisorAdminRecord(
  req: Record<string, unknown>,
  orgId: string,
  supUid: string,
  companyUID: string,
): Record<string, string> {
  return {
    uid: supUid,
    name: str(req.supervisorName),
    phone: str(req.supervisorPhone),
    role: "company-admin",
    companyUID,
    companyName: str(req.companyName),
    organizationUID: orgId,
    organizationName: requestChainName(req, orgId),
  };
}

/** Arabic message per reason (shown in the app). */
export function reasonMessage(reason: string): string {
  switch (reason) {
    case "not_approver":
      return "ليس لديك صلاحية اعتماد طلبات المناديب، أو صلاحية حسابك لم تُحدَّث بعد. سجّل الخروج ثم الدخول، أو تواصل مع السوبر أدمن.";
    case "own_request": return "لا يمكنك اعتماد طلب قمت بإنشائه.";
    case "request_not_found": return "لم يتم العثور على الطلب.";
    case "request_not_pending": return "الطلب لم يعد قيد المراجعة.";
    case "unsupported_request_type": return "نوع الطلب لا يُعتمد بهذه الطريقة.";
    case "payment_not_settled": return "لا يمكن اعتماد المندوب قبل تأكيد دفع الاشتراك إلكترونياً (Paymob).";
    case "free_chain_unverified": return "الطلب المجاني لسه السيرفر ماأكدش إن الشركة على السلسلة الأساسية بس. استنى شوية وجرّب تاني.";
    case "company_deduction_needs_decision":
      return "طلب «يخصم من الشركة» يعتمده السوبر أدمن من زر «اعتماد الخصم من الشركة».";
    case "org_company_check_not_ok": return "السلسلة المطلوبة غير متاحة لهذه الشركة حالياً.";
    case "org_not_in_request": return "إحدى السلاسل ليست ضمن هذا الطلب.";
    case "delegate_not_found": return "لم يتم العثور على سجل المندوب المعلق في إحدى السلاسل.";
    case "delegate_not_pending":
      return "سجل المندوب في إحدى السلاسل مرفوض أو غير نشط، فلا يعتمده الدعم الفني. يعتمده السوبر أدمن.";
    case "subscription_mismatch":
      return "اشتراك المندوب في إحدى السلاسل مسجّل على طلب آخر. يعتمده السوبر أدمن.";
    case "delegate_active_other_request": return "المندوب نشط بالفعل في إحدى السلاسل من طلب آخر.";
    case "delegate_marked_for_delete": return "سجل المندوب عليه طلب حذف.";
    case "delegate_deleted": return "المندوب اتحذف قبل اعتماد الطلب، فمايتعتمدش. لو كان دافع، الطلب محتاج قرار استرداد.";
    case "delegate_out_of_scope": return "سجل المندوب لا يخص شركة أو سلسلة هذا الطلب.";
    case "too_many_documents": return "عدد مستندات المندوب أكبر من المسموح.";
    case "document_url_mismatch": return "أحد المستندات قيد المراجعة لا يطابق ملفات الطلب.";
    case "company_not_in_chain":
      return "الشركة غير مسجّلة في إحدى سلاسل الطلب. أعد المحاولة، وإن تكرر تواصل مع السوبر أدمن.";
    default: return "تعذر اعتماد الطلب.";
  }
}
