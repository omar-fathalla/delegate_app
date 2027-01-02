/**
 * Pure helpers for getMySupervisorCards (TAS-55).
 *
 * User decision 2026-11-24: a delegate sees only its own delegate document.
 * From its company's supervisors it may see the name, phone, email and photo
 * (the supervisor card on the home screen), nothing else.
 *
 * TAS-434 (user decision 28 Nov 2026): there is no "supervisor delegate".
 * The company's supervisors are its staff accounts (users with a company
 * supervisor / company admin role), never a delegate whose position is
 * Supervisor.
 */

import {isPhoneLoginEmail} from "./phone_invite_logic";
import {COMPANY_SUPERVISOR_ROLES} from "./branch_location_report_notify_logic";
import {isActiveStaff} from "./staff_status";

/** Staff docs of the company that are its supervisors (role only). */
export function companySupervisorDocs(
  docs: Array<{id: string; data: Record<string, unknown>}>,
): Array<{id: string; data: Record<string, unknown>}> {
  const seen = new Set<string>();
  const out: Array<{id: string; data: Record<string, unknown>}> = [];
  for (const d of docs) {
    if (seen.has(d.id)) continue;
    seen.add(d.id);
    if (!COMPANY_SUPERVISOR_ROLES.includes(str(d.data.role))) continue;
    if (!isActiveStaff(d.data)) continue;
    out.push(d);
  }
  return out;
}

export interface Denial {
  code: "unauthenticated" | "permission-denied" | "invalid-argument";
  reason: string;
  message: string;
}

export interface Scope {
  organizationUID: string;
  companyUID: string;
}

export interface SupervisorCard {
  uid: string;
  displayName: string;
  phoneNumber: string;
  email: string;
  photoUrl: string;
}

export function isDenial(v: unknown): v is Denial {
  return typeof v === "object" && v !== null && "reason" in v && "code" in v;
}

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function strList(v: unknown): string[] {
  return Array.isArray(v) ? v.filter((x) => typeof x === "string") as string[] : [];
}

/**
 * The company is the one in the request when the token covers it (orgId /
 * orgIds and companyId / companyIds claims), otherwise the token's own
 * orgId / companyId. Only delegate tokens may call this.
 *
 * TAS-1118: `membership` is the caller's `delegate_memberships` doc. When
 * given, its orgIds / companyIds count next to the claims, the same way
 * `delegateInOrg` / `delegateInCompany` do in firestore.rules.
 */
export function parseScope(
  data: unknown,
  token: Record<string, unknown> | undefined,
  membership?: Record<string, unknown> | null,
): Scope | Denial {
  if (!token) {
    return {code: "unauthenticated", reason: "unauthenticated", message: "Sign in required."};
  }
  if (token.role !== "delegate") {
    return {code: "permission-denied", reason: "not_delegate", message: "Delegates only."};
  }
  const req = (typeof data === "object" && data !== null ? data : {}) as Record<string, unknown>;
  const orgs = [str(token.orgId), ...strList(token.orgIds), ...strList(membership?.orgIds)].filter(Boolean);
  const cos = [str(token.companyId), ...strList(token.companyIds), ...strList(membership?.companyIds)].filter(Boolean);
  const org = str(req.organizationUID) || str(token.orgId);
  const co = str(req.companyUID) || str(token.companyId);
  if (!org || !co) {
    return {code: "invalid-argument", reason: "no_company", message: "No company in the request or token."};
  }
  if (!orgs.includes(org) || !cos.includes(co)) {
    return {code: "permission-denied", reason: "other_company", message: "Not your company."};
  }
  return {organizationUID: org, companyUID: co};
}

export type MembershipCheck = "not_read" | "covered" | "not_covered" | "no_doc" | "read_failed";

/**
 * parseScope with the TAS-674 fallback: fitDelegateClaims drops orgIds /
 * companyIds from the token of a delegate in many chains, so a company the
 * claims do not cover is looked up once in `delegate_memberships`. The read
 * happens only after an `other_company` answer; a failed read keeps the
 * refusal.
 */
export async function resolveScope(
  data: unknown,
  token: Record<string, unknown> | undefined,
  readMembership: () => Promise<Record<string, unknown> | null>,
): Promise<{scope: Scope | Denial; membership: MembershipCheck}> {
  const scope = parseScope(data, token);
  if (!isDenial(scope) || scope.reason !== "other_company") return {scope, membership: "not_read"};
  let doc: Record<string, unknown> | null;
  try {
    doc = await readMembership();
  } catch {
    return {scope, membership: "read_failed"};
  }
  if (!doc) return {scope, membership: "no_doc"};
  const wider = parseScope(data, token, doc);
  return {scope: wider, membership: isDenial(wider) ? "not_covered" : "covered"};
}

/** One log line per refusal: counts and flags only, never an id or a phone. */
export function refusalLogLine(
  denial: Denial,
  data: unknown,
  token: Record<string, unknown> | undefined,
  membership: MembershipCheck,
): Record<string, unknown> {
  const req = (typeof data === "object" && data !== null ? data : {}) as Record<string, unknown>;
  const org = str(req.organizationUID);
  const co = str(req.companyUID);
  return {
    reason: denial.reason,
    delegateToken: token?.role === "delegate",
    claimOrgs: strList(token?.orgIds).length,
    claimCompanies: strList(token?.companyIds).length,
    hasOrgClaim: str(token?.orgId) !== "",
    hasCompanyClaim: str(token?.companyId) !== "",
    requestHasOrg: org !== "",
    requestHasCompany: co !== "",
    orgInClaims: org !== "" && [str(token?.orgId), ...strList(token?.orgIds)].includes(org),
    companyInClaims: co !== "" && [str(token?.companyId), ...strList(token?.companyIds)].includes(co),
    membership,
  };
}

/** Same order as the app's _extractPersonName. */
export function personName(d: Record<string, unknown>): string {
  for (const k of ["fullName", "displayName", "name"]) {
    const v = str(d[k]);
    if (v) return v;
  }
  return `${str(d.firstName)} ${str(d.lastName)}`.trim();
}

function photoOf(d: Record<string, unknown>): string {
  for (const k of ["profileImageUrl", "profileImage", "personalPhotoURL", "personalPhotoUrl", "photoURL", "photoUrl", "avatarUrl"]) {
    const v = str(d[k]);
    if (v) return v;
  }
  // TAS-331: only a Storage path stored (no legacy URL); the app resolves it.
  return str(d.profileImagePath);
}

/** Only the four allowed fields leave the server. */
export function toCard(uid: string, d: Record<string, unknown>): SupervisorCard {
  return {
    uid,
    displayName: personName(d),
    phoneNumber: str(d.phoneNumber) || str(d.phone),
    // TAS-1192: a phone-only supervisor has an internal login email; never show it.
    email: isPhoneLoginEmail(d.email) ? "" : str(d.email),
    photoUrl: photoOf(d),
  };
}

/** Active supervisors only, own uid excluded, de-duplicated by phone. */
export function cardsFrom(
  callerUid: string,
  docs: Array<{id: string; data: Record<string, unknown>}>,
): SupervisorCard[] {
  const seen = new Set<string>();
  const out: SupervisorCard[] = [];
  for (const {id, data} of docs) {
    if (id === callerUid) continue;
    // TAS-490 / TAS-485: staff accounts (users); only an explicitly stopped
    // account is dropped, same rule as the supervisor push (staff_status.ts).
    if (!isActiveStaff(data)) continue;
    const card = toCard(id, data);
    const key = card.phoneNumber || id;
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(card);
  }
  return out;
}
