/**
 * requestPhotoPermission (TAS-905): the pure checks.
 *
 * The app used to read every photo permission of the company and then write
 * the new one in a second step, so two requests at the same moment (a
 * supervisor and HR, two chains of the same company, or a double tap) both
 * passed and the company got two pending permissions. The callable does the
 * read and the write in one transaction (photo_permission_request.ts); this
 * file holds what can be tested without Firestore: the input, who may ask,
 * which permission blocks a new one, and the stored document.
 *
 * The scope mirrors `allow create` on
 * organizations/{org}/companies/{co}/photo_permissions (firestore.rules):
 * a staff token goes through users/{uid} (staffTargetOk(org, co, true)), a
 * delegate token (supervisor, HR, delegate) through its claims, then
 * delegate_memberships (TAS-674, claims cut to fit), then its delegate doc
 * under the chain and company (same proof as delegateCheckIn).
 */
import {cairoDay} from "./attendance_callables_logic";

export type Doc = Record<string, unknown> | null | undefined;

export type PhotoRequestReason =
  | "sign_in_required"
  | "bad_request"
  | "invalid_dates"
  | "no_branches"
  | "branch_not_in_chain"
  | "out_of_scope"
  | "photo_permission_exists"
  | "busy_retry";

export const PHOTO_REQUEST_MESSAGES: Record<PhotoRequestReason, string> = {
  sign_in_required: "سجّل دخول الأول.",
  bad_request: "البيانات اللي اتبعتت ناقصة. حدّث التطبيق وجرّب تاني.",
  invalid_dates: "تاريخ البداية لازم يبقى قبل تاريخ النهاية أو نفس اليوم.",
  no_branches: "مفيش فروع في الطلب.",
  branch_not_in_chain: "فيه فرع في الطلب مش تبع السلسلة دي.",
  out_of_scope: "مش مسموح لك تطلب إذن تصوير للشركة دي.",
  photo_permission_exists: "يوجد إذن تصوير نشط أو قيد المراجعة لهذه الشركة.",
  busy_retry: "فيه طلب تاني للشركة دي بيتسجل دلوقتي. جرّب تاني بعد شوية.",
};

export interface PhotoRequestRefusal {
  ok: false;
  reason: PhotoRequestReason;
  message: string;
}

export function refusePhotoRequest(reason: PhotoRequestReason): PhotoRequestRefusal {
  return {ok: false, reason, message: PHOTO_REQUEST_MESSAGES[reason]};
}

export function isPhotoRequestRefusal(x: unknown): x is PhotoRequestRefusal {
  return !!x && typeof x === "object" && (x as {ok?: unknown}).ok === false;
}

function str(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

function finiteMs(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? Math.trunc(value) : null;
}

const ID_RE = /^[A-Za-z0-9_-]{1,128}$/;
export const MAX_BRANCHES = 500;

export interface PhotoRequestInput {
  organizationUID: string;
  companyUID: string;
  branchIds: string[];
  /** Names the app showed, used only when the branch doc has none. */
  branchNames: string[];
  startMs: number;
  endMs: number;
  department: string;
  /** Display fallbacks when the company doc has no name / code. */
  companyName: string;
  companyCode: number | null;
  /**
   * The profile id the screen acts as in this chain. Kept only when it is one
   * of the caller's own ids (callerProfileIds), never trusted as is.
   */
  requestedByHint: string;
}

/**
 * The fields the app may send. Status, reviewer, requester and timestamps
 * are never read from the payload: the server writes them (TAS-909 review).
 */
export function parsePhotoRequest(data: unknown): PhotoRequestInput | PhotoRequestRefusal {
  const d = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
  const organizationUID = str(d.organizationUID);
  const companyUID = str(d.companyUID);
  const startMs = finiteMs(d.startDateMs);
  const endMs = finiteMs(d.endDateMs);
  if (!ID_RE.test(organizationUID) || !ID_RE.test(companyUID) || startMs == null || endMs == null) {
    return refusePhotoRequest("bad_request");
  }
  if (startMs > endMs) return refusePhotoRequest("invalid_dates");
  if (!Array.isArray(d.branchIds)) return refusePhotoRequest("bad_request");
  const rawIds = d.branchIds as unknown[];
  const rawNames = Array.isArray(d.branchNames) ? d.branchNames : [];
  const ids: string[] = [];
  const nameById = new Map<string, string>();
  for (let i = 0; i < rawIds.length; i++) {
    const id = str(rawIds[i]);
    if (!ID_RE.test(id)) return refusePhotoRequest("bad_request");
    if (nameById.has(id)) continue;
    ids.push(id);
    nameById.set(id, str(rawNames[i]).slice(0, 200));
  }
  if (ids.length === 0) return refusePhotoRequest("no_branches");
  if (ids.length > MAX_BRANCHES) return refusePhotoRequest("bad_request");
  const code = typeof d.companyCode === "number" && Number.isInteger(d.companyCode) ? d.companyCode : null;
  return {
    organizationUID,
    companyUID,
    branchIds: ids,
    branchNames: ids.map((id) => nameById.get(id) || ""),
    startMs,
    endMs,
    department: str(d.department).slice(0, 100),
    companyName: str(d.companyName).slice(0, 200),
    companyCode: code,
    requestedByHint: ID_RE.test(str(d.requestedBy)) ? str(d.requestedBy) : "",
  };
}

// Same lists as firestore.rules (staffRoleListGlobal / Org / Company).
export const STAFF_ROLES_GLOBAL = [
  "super-admin", "super_admin", "superadmin", "superAdmin", "Super-Admin", "SUPER_ADMIN",
  "technical_support", "technical-support", "technicalSupport", "technicalsupport",
  "tech_support", "techsupport",
];
export const STAFF_ROLES_ORG = [
  "organization-admin", "organization_admin", "organizationadmin", "organizationAdmin",
  "marketing", "marketing_promotion", "marketingpromotion", "marketingPromotion",
];
export const STAFF_ROLES_COMPANY = [
  "company-admin", "company_admin", "companyadmin", "admin", "supervisor", "company_supervisor",
  "hr", "company-hr", "company_hr", "human_resources",
  "accountant", "accounting", "account_admin",
  "branches_marketing", "branches-marketing", "branches_marketing_manager",
  "branches-marketing-manager", "branchesmarketingmanager", "branchesMarketingManager",
];

/** staffTargetOk(org, co, true) on the caller's users/{uid} data. */
export function staffMayRequest(user: Doc, org: string, co: string): boolean {
  if (!user) return false;
  const role = typeof user.role === "string" ? user.role : "";
  const uOrg = str(user.organizationUID);
  const uCo = str(user.companyUID);
  return STAFF_ROLES_GLOBAL.includes(role) ||
    (uOrg !== "" && uOrg === org && STAFF_ROLES_ORG.includes(role)) ||
    (uCo !== "" && uCo === co && STAFF_ROLES_COMPANY.includes(role));
}

function listHas(list: unknown, value: string): boolean {
  return Array.isArray(list) && list.some((v) => str(v) === value);
}

/** The delegate doc proves the chain and the company unless it was removed. */
export function delegateDocCounts(doc: Doc): boolean {
  if (!doc) return false;
  const status = str(doc.status).toLowerCase();
  return !["deleted", "removed", "archived"].includes(status);
}

export interface CallerInput {
  uid: string;
  token: Doc;
  /** users/{uid}, read for staff tokens only. */
  user: Doc;
  /** delegate_memberships/{delegateId}, for delegate tokens. */
  membership: Doc;
  /** organizations/{org}/companies/{co}/delegates/{delegateId}. */
  delegateDoc: Doc;
  /** callerDelegateId(uid, token). */
  delegateId: string;
}

export interface CallerAccepted {
  ok: true;
  requestedBy: string;
}

export function isDelegateRoleToken(token: Doc): boolean {
  return str((token || {}).role) === "delegate";
}

/**
 * Every delegate profile id of the caller: the Auth uid, the delegateId /
 * delegateIds claims and delegate_memberships.delegateIds (TAS-674).
 */
export function callerProfileIds(uid: string, token: Doc, membership: Doc): string[] {
  const t = token || {};
  const m = membership || {};
  const out = [str(uid), str(t.delegateId)];
  for (const list of [t.delegateIds, m.delegateIds]) {
    if (Array.isArray(list)) for (const v of list) out.push(str(v));
  }
  return [...new Set(out.filter(Boolean))];
}

/**
 * The profile a delegate token acts as in this chain: the screen's id when
 * it is one of the caller's (a supervisor in several chains has one profile
 * per chain, and onPhotoPermissionUpdated notifies requestedBy), else the
 * token's delegateId.
 */
export function actingProfileId(hint: string, ids: string[], fallback: string): string {
  return hint && ids.includes(hint) ? hint : fallback;
}

/** Who may ask, and the requestedBy the server writes. */
export function decidePhotoRequestCaller(
  x: CallerInput,
  input: Pick<PhotoRequestInput, "organizationUID" | "companyUID">,
): CallerAccepted | PhotoRequestRefusal {
  const org = input.organizationUID;
  const co = input.companyUID;
  const token = x.token || {};
  if (!isDelegateRoleToken(token)) {
    // firestore.rules staffToken(): any non-delegate token, judged by users/{uid}.
    return staffMayRequest(x.user, org, co) ? {ok: true, requestedBy: x.uid} :
      refusePhotoRequest("out_of_scope");
  }
  // delegateOtpOk()
  if (token.otp_required === true && token.otp_verified !== true) return refusePhotoRequest("out_of_scope");
  const m = x.membership || {};
  const docOk = delegateDocCounts(x.delegateDoc);
  const inOrg = docOk || str(token.orgId) === org || listHas(token.orgIds, org) || listHas(m.orgIds, org);
  const inCo = docOk || str(token.companyId) === co || listHas(token.companyIds, co) ||
    listHas(m.companyIds, co);
  if (!inOrg || !inCo) return refusePhotoRequest("out_of_scope");
  return {ok: true, requestedBy: x.delegateId || x.uid};
}

/** Milliseconds of a stored date (Timestamp-like, ISO string, or number). */
export function storedDateMs(value: unknown): number | null {
  if (value == null) return null;
  if (typeof value === "number") return Number.isFinite(value) ? value : null;
  if (typeof value === "string") {
    const ms = Date.parse(value);
    return Number.isNaN(ms) ? null : ms;
  }
  const v = value as {toMillis?: () => number};
  if (typeof v.toMillis === "function") return v.toMillis();
  return null;
}

/**
 * A permission that blocks a new request: pending, or approved and not ended
 * before today (Cairo day). Same rule the app applied before (TAS-856).
 * An approved one with an unreadable end date blocks (safe side).
 */
export function permissionBlocksNewRequest(data: Doc, nowMs: number): boolean {
  const d = data || {};
  const status = str(d.status).toLowerCase();
  if (status === "pending") return true;
  if (status !== "approved") return false;
  const endMs = storedDateMs(d.endDate);
  if (endMs == null) return true;
  return cairoDay(endMs) >= cairoDay(nowMs);
}

/** Name of a branch doc (branchName, then name). */
export function branchDocName(doc: Doc): string {
  const d = doc || {};
  return str(d.branchName) || str(d.name);
}

/**
 * A root `branches` doc belongs to the chain when its organizationUID says so;
 * a nested organizations/{org}/branches doc always does (the path is the chain).
 */
export function rootBranchInChain(doc: Doc, org: string): boolean {
  return !!doc && str(doc.organizationUID) === org;
}

export function companyDocName(doc: Doc): string {
  const d = doc || {};
  return str(d.companyName) || str(d.name);
}

export function companyDocCode(doc: Doc): number | null {
  const d = doc || {};
  for (const key of ["companyCode", "companyCodeInOrg", "code"]) {
    const v = d[key];
    if (typeof v === "number" && Number.isInteger(v)) return v;
    if (typeof v === "string" && /^\d+$/.test(v.trim())) return Number(v.trim());
  }
  return null;
}

/**
 * The stored permission, without the timestamps (the callable adds
 * Timestamp start/end and server times). Same keys the app wrote before
 * (PhotoPermissionModel.toFirestore), so every reader keeps working.
 */
export function buildPermissionFields(
  input: PhotoRequestInput,
  extra: {requestedBy: string; companyName: string; companyCode: number | null; branchNames: string[]},
): Record<string, unknown> {
  return {
    organizationUID: input.organizationUID,
    companyUID: input.companyUID,
    companyName: extra.companyName,
    companyCode: extra.companyCode,
    branchIds: input.branchIds,
    branchNames: extra.branchNames,
    status: "pending",
    requestedBy: extra.requestedBy,
    approvedBy: null,
    isSupervisorEnabled: true,
    ...(input.department ? {department: input.department} : {}),
  };
}

/**
 * TAS-1021: the transaction lost the race to another request for the same
 * company (both read photo_permission_locks/{co}; Firestore wounds one).
 * Real Firestore answers ABORTED, which the SDK retries a few times and then
 * throws; the emulator answers INVALID_ARGUMENT "Transaction is invalid or
 * closed.", which the SDK does not retry at all, so the request failed with a
 * bare gRPC code (3) instead of `already-exists`. Both are safe to run again:
 * nothing was written, and the next attempt sees the winner's permission.
 */
export function isTransactionContention(err: unknown): boolean {
  if (!err || typeof err !== "object") return false;
  const code = (err as {code?: unknown}).code;
  const message = String((err as {message?: unknown}).message || "");
  if (code === 10) return true; // ABORTED
  return code === 3 && /transaction is invalid or closed|transaction has expired/i.test(message);
}

export const TRANSACTION_ATTEMPTS = 4;

/**
 * Runs `run` again (up to `attempts` times) while it fails with a race
 * error. Any other error, including the HttpsError a refusal throws, goes
 * out at once. After the last attempt the race error goes out as is.
 */
export async function retryOnTransactionContention<T>(
  run: () => Promise<T>,
  attempts: number = TRANSACTION_ATTEMPTS,
  pause: (attempt: number) => Promise<void> = (attempt) =>
    new Promise((resolve) => setTimeout(resolve, 25 * attempt + Math.floor(Math.random() * 25))),
): Promise<T> {
  for (let attempt = 1; ; attempt++) {
    try {
      return await run();
    } catch (err) {
      if (attempt >= attempts || !isTransactionContention(err)) throw err;
      await pause(attempt);
    }
  }
}
