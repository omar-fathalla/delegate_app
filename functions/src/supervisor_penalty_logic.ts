/**
 * Pure helpers for createSupervisorPenalty (TAS-320, TAS-424).
 *
 * User decisions 2026-11-28 (TAS-424, replace TAS-320's 2026-11-24 model):
 * - there is no "supervisor delegate": a delegate is a delegate, whatever its
 *   `position` says, and never records a penalty;
 * - the company supervisor (= the company's HR admin, one person, one
 *   permission) records a penalty on a delegate of its own company;
 * - that penalty is issued at once (status ISSUED, no branches-marketing /
 *   general-manager approval) and is deducted from that month's payroll.
 */

import {CompanyCurrency, companyCurrencyFromCode} from "./company_currency";

// TAS-827: LATE_ARRIVAL added. Deploy this to production before the app
// version that offers it, or the supervisor gets "نوع المخالفة غير صحيح.".
export const PENALTY_CATEGORIES = [
  "UNAUTHORIZED_PHOTOGRAPHY", "DATA_MISSING", "THEFT", "PROTOCOL_BREACH", "LATE_ARRIVAL", "OTHER",
];
export const MAX_FINE = 10000;

const INACTIVE = ["deleted", "rejected", "removed"];

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

export interface PenaltyInput {
  targetDelegateId: string;
  title: string;
  category: string;
  incidentDescription: string;
  fineAmount: number;
  branchId: string;
  branchName: string;
}

/** Validates the request body. Returns an error message or the clean input. */
export function parsePenaltyInput(data: unknown): {error: string} | PenaltyInput {
  const d = (typeof data === "object" && data !== null ? data : {}) as Record<string, unknown>;
  const targetDelegateId = str(d.targetDelegateId);
  if (!targetDelegateId || targetDelegateId.includes("/")) return {error: "targetDelegateId مطلوب."};
  const title = str(d.title);
  if (title.length < 2 || title.length > 120) return {error: "عنوان الجزاء مطلوب (من 2 لـ 120 حرف)."};
  const category = str(d.category).toUpperCase() || "OTHER";
  if (!PENALTY_CATEGORIES.includes(category)) return {error: "نوع المخالفة غير صحيح."};
  const incidentDescription = str(d.incidentDescription);
  if (incidentDescription.length > 1000) return {error: "الوصف طويل جداً."};
  const fineAmount = Number(d.fineAmount);
  if (!Number.isFinite(fineAmount) || fineAmount <= 0 || fineAmount > MAX_FINE) {
    // TAS-767: no currency word, the company (and so its currency) is not read yet.
    return {error: `قيمة الجزاء لازم تكون أكبر من صفر ولا تزيد عن ${MAX_FINE}.`};
  }
  return {
    targetDelegateId, title, category, incidentDescription,
    fineAmount: Math.round(fineAmount * 100) / 100,
    branchId: str(d.branchId), branchName: str(d.branchName),
  };
}

/**
 * Stored spellings of the company supervisor (company admin) and of the
 * company HR (USER-ROLES-LOGIC.md 3.1). Lower-cased before the check.
 */
export const COMPANY_PENALTY_ROLES = [
  "company-admin", "company_admin", "companyadmin", "admin",
  "supervisor", "company_supervisor", "company-supervisor",
  "hr", "company-hr", "company_hr", "human_resources",
];

const INACTIVE_STAFF = ["deleted", "rejected", "removed", "suspended", "disabled", "inactive"];

export function isCompanyPenaltyRole(role: unknown): boolean {
  return COMPANY_PENALTY_ROLES.includes(str(role).toLowerCase());
}

export type IssuerScope = {organizationUID: string; companyUID: string};
export type IssuerDenial = {code: "unauthenticated" | "permission-denied"; reason: string; message: string};

/**
 * Who may record a penalty: a signed-in staff account (not a delegate token)
 * whose users/{uid} doc is the company supervisor or HR of the company it
 * asks for. The request may name the company; it must be the caller's own.
 */
export function issuerScope(
  data: unknown,
  token: Record<string, unknown> | undefined,
  user: Record<string, unknown> | undefined,
): IssuerScope | IssuerDenial {
  if (!token) {
    return {code: "unauthenticated", reason: "unauthenticated", message: "Sign in required."};
  }
  if (str(token.role).toLowerCase() === "delegate") {
    return {code: "permission-denied", reason: "delegate", message: "إضافة الجزاء لمشرف الشركة بس."};
  }
  if (!user || !isCompanyPenaltyRole(user.role)) {
    return {code: "permission-denied", reason: "not_company_supervisor", message: "إضافة الجزاء لمشرف الشركة بس."};
  }
  if (user.isActive === false || INACTIVE_STAFF.includes(str(user.status).toLowerCase())) {
    return {code: "permission-denied", reason: "inactive", message: "الحساب ده موقوف."};
  }
  const own = str(user.companyUID) || str(user.companyId);
  const org = str(user.organizationUID) || str(user.organizationId);
  const req = (typeof data === "object" && data !== null ? data : {}) as Record<string, unknown>;
  const askedCo = str(req.companyUID);
  if (!own || !org) {
    return {code: "permission-denied", reason: "no_company", message: "الحساب ده مش مربوط بشركة."};
  }
  if (askedCo && askedCo !== own) {
    return {code: "permission-denied", reason: "other_company", message: "المندوب مش في شركتك."};
  }
  return {organizationUID: org, companyUID: own};
}

export function isIssuerDenial(x: IssuerScope | IssuerDenial): x is IssuerDenial {
  return "reason" in x;
}

export function isActiveDelegate(data: Record<string, unknown> | undefined): boolean {
  if (!data) return false;
  return !INACTIVE.includes(str(data.status).toLowerCase());
}

/** Which delegate ids the token may act as (its uid plus the delegateIds claim). */
export function callerDelegateIds(uid: string, token: Record<string, unknown> | undefined): string[] {
  const ids = [uid];
  // TAS-28 phase 0: the delegateId claim names the caller too.
  if (typeof token?.delegateId === "string" && token.delegateId.trim()) ids.push(token.delegateId.trim());
  const claim = token?.delegateIds;
  if (Array.isArray(claim)) for (const x of claim) if (typeof x === "string" && x.trim()) ids.push(x.trim());
  return [...new Set(ids.filter(Boolean))];
}

/** The penalty document, same shape as the app's PenaltyModel.toJson. Timestamps added by the caller. */
export function buildPenaltyDoc(args: {
  input: PenaltyInput;
  organizationUID: string;
  companyUID: string;
  companyName: string;
  supervisorId: string;
  supervisorName: string;
  supervisorPhone: string;
  targetName: string;
  /** TAS-767: the company's currency (company_payroll_configs). Missing = EGP. */
  currency?: CompanyCurrency;
}): Record<string, unknown> {
  const {input} = args;
  return {
    companyId: args.companyUID,
    companyUID: args.companyUID,
    companyName: args.companyName,
    organizationId: args.organizationUID,
    organizationUID: args.organizationUID,
    ...(input.branchId ? {branchId: input.branchId} : {}),
    ...(input.branchName ? {branchName: input.branchName} : {}),
    createdById: args.supervisorId,
    createdByName: args.supervisorName,
    ...(args.supervisorPhone ? {createdByPhone: args.supervisorPhone} : {}),
    createdByRole: "company_supervisor",
    createdVia: "createSupervisorPenalty",
    title: input.title,
    category: input.category,
    incidentDescription: input.incidentDescription,
    fineAmount: input.fineAmount,
    currency: companyCurrencyFromCode(args.currency),
    status: "ISSUED",
    evidenceFiles: [],
    targetDelegateId: input.targetDelegateId,
    targetDelegateName: args.targetName,
    isRepeated: false,
    isConfidential: false,
  };
}

// TAS-580: one penalty per request. The sheet makes a `requestId` once and
// sends it with every retry; the server writes `penalties/sp_<requestId>`
// with create() in a transaction, so a retry after a slow reply never adds
// a second penalty. Same pattern as delegateCheckIn (attendance_callables).
const REQUEST_ID_RE = /^[A-Za-z0-9_-]{6,128}$/;

/**
 * The optional `requestId`. Missing = an old app: the server keeps the
 * random id. Present but not a safe id (e.g. contains `/`) = refused.
 */
export function parseRequestId(data: unknown): {requestId: string | null} | {error: string} {
  const d = (typeof data === "object" && data !== null ? data : {}) as Record<string, unknown>;
  if (d.requestId === undefined || d.requestId === null || d.requestId === "") return {requestId: null};
  const id = typeof d.requestId === "string" ? d.requestId.trim() : "";
  if (!REQUEST_ID_RE.test(id)) return {error: "رقم الطلب غير صحيح."};
  return {requestId: id};
}

export function penaltyDocIdFor(requestId: string): string {
  return `sp_${requestId}`;
}

/**
 * A penalty already stored under this request id counts as "this request"
 * only when it was written by this callable for the same supervisor and the
 * same delegate, amount, title, category and description. Anything else
 * (an edited amount, another supervisor, a doc a client wrote at that id) is
 * a conflict, never a silent success.
 * TAS-767: `currency` is not compared on purpose: a company whose currency
 * changed between two tries of the same request is still the same request.
 */
export function isSameSupervisorPenalty(
  existing: Record<string, unknown>,
  expected: Record<string, unknown>,
): boolean {
  const keys = ["createdVia", "createdById", "targetDelegateId", "title", "category", "incidentDescription",
    "branchId", "branchName"];
  for (const k of keys) {
    if (String(existing[k] ?? "") !== String(expected[k] ?? "")) return false;
  }
  return Number(existing.fineAmount) === Number(expected.fineAmount);
}

export const REQUEST_CONFLICT_MESSAGE =
  "الجزاء ده اتسجل قبل كده ببيانات تانية. راجع جزاءات المندوب قبل ما تسجل جزاء جديد.";
