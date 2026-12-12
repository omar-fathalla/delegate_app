/**
 * TAS-807: pure helpers for the person-wide forced sign-out
 * (forceLogoutDelegatePerson) and for clearing requireReLogin in
 * delegateLoginV2. No Firestore here; the IO is in force_logout_person.ts.
 */
import {DelegateCandidate} from "./delegate_login_logic";
import {isDeletedDelegateStatus} from "./delegate_identity";

/** Same default text the app wrote before (forceLogoutDelegate). */
export const DEFAULT_FORCE_LOGOUT_REASON =
  "تم إنهاء الجلسة من الإدارة لتحديث بيانات الشركة. يُرجى تسجيل الدخول برقم الهاتف والرقم القومي.";

/** security_audit_logs actionType, same as the app's single-delegate entry. */
export const FORCE_LOGOUT_AUDIT_ACTION = "إنهاء جلسة مندوب (فردي)";

const MAX_REASON_LENGTH = 300;

/** Letters only, lower case ("Super-Admin" -> "superadmin"). */
function roleKey(v: unknown): string {
  return typeof v === "string" ? v.toLowerCase().replace(/[^a-z]/g, "") : "";
}

/**
 * User decision 2026-12-12 (TAS-807, 4-a): the super admin only. Technical
 * support, chain / company admins, HR, accountants, marketing and delegates
 * are refused, because the sign-out now covers every chain of the person.
 * The role comes from users/{callerUid} on the server, never from the client.
 */
export function canForceLogoutPerson(caller: {role?: unknown; isActive?: unknown} | null): boolean {
  if (!caller) return false;
  if (caller.isActive === false) return false;
  return roleKey(caller.role) === "superadmin";
}

function idPart(v: unknown): string {
  if (typeof v !== "string") return "";
  const s = v.trim();
  // One path segment: no slash, not "." / "..", Firestore's 1500-byte cap.
  if (!s || s.includes("/") || s === "." || s === ".." || s.length > 1500) return "";
  return s;
}

export type ForceLogoutInput =
  | {ok: true; orgId: string; compId: string; delegateId: string; reason: string}
  | {ok: false; reason: "invalid_target"};

export function parseForceLogoutInput(data: unknown): ForceLogoutInput {
  const d = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
  const orgId = idPart(d.orgId ?? d.organizationUID);
  const compId = idPart(d.compId ?? d.companyUID);
  const delegateId = idPart(d.delegateId ?? d.delegateUid);
  if (!orgId || !compId || !delegateId) return {ok: false, reason: "invalid_target"};
  const raw = typeof d.reason === "string" ? d.reason.trim() : "";
  const reason = raw ? raw.slice(0, MAX_REASON_LENGTH) : DEFAULT_FORCE_LOGOUT_REASON;
  return {ok: true, orgId, compId, delegateId, reason};
}

export function delegateDocPath(orgId: string, compId: string, delegateId: string): string {
  return `organizations/${orgId}/companies/${compId}/delegates/${delegateId}`;
}

/**
 * The docs to stamp. When the person match ran and returned the admin's doc,
 * every doc of the person (matched true). Otherwise (no national ID, a wrong
 * one, a refused or staff / collision match) the admin's doc only (matched
 * false), so the screen can say so (Grok note 3).
 */
export function forceLogoutTargets(
  targetPath: string,
  profiles: DelegateCandidate[] | null,
): {paths: string[]; matched: boolean} {
  const paths = (profiles ?? [])
    .map((p) => p.path)
    .filter((p): p is string => !!p);
  if (paths.indexOf(targetPath) === -1) return {paths: [targetPath], matched: false};
  return {paths: Array.from(new Set(paths)).sort(), matched: true};
}

/**
 * TAS-807 / TAS-857: the person's own copies by matching only (any status):
 * national ID matches, on the login phone (not a copy found by national ID
 * on another phone), has an identity (no ghost doc), not deleted. Used for
 * the forced sign-out stamp (matchDelegatePersonDocs) and for clearing it
 * after a sign-in, so both reach the same copies (Grok review 15:42).
 */
export function personCopies(candidates: DelegateCandidate[]): DelegateCandidate[] {
  return candidates.filter((candidate) =>
    candidate.nationalIdMatches &&
    candidate.phoneMatchesLogin !== false &&
    candidate.hasIdentity !== false &&
    !isDeletedDelegateStatus(candidate.status));
}

/**
 * TAS-807 (Grok note 1): the docs delegateLoginV2 clears after a successful
 * token: only the person's docs that carry requireReLogin == true. A normal
 * sign-in without the flag writes nothing.
 */
export function reLoginClearPaths(profiles: DelegateCandidate[]): string[] {
  const out = new Set<string>();
  for (const p of profiles) {
    if (p.requireReLogin === true && p.path) out.add(p.path);
  }
  return Array.from(out).sort();
}

export function isNotFoundError(error: unknown): boolean {
  const code = (error as {code?: unknown})?.code;
  return code === 5 || code === "not-found";
}

/**
 * Runs [write] on every path. A doc deleted meanwhile (not-found) is skipped,
 * never re-created (the writer uses update()). Other failures are counted.
 */
export async function writeEachIgnoringMissing(
  paths: string[],
  write: (path: string) => Promise<unknown>,
): Promise<{updated: string[]; skipped: string[]; failed: string[]}> {
  const updated: string[] = [];
  const skipped: string[] = [];
  const failed: string[] = [];
  await Promise.all(paths.map(async (path) => {
    try {
      await write(path);
      updated.push(path);
    } catch (error) {
      if (isNotFoundError(error)) skipped.push(path);
      else failed.push(path);
    }
  }));
  return {updated: updated.sort(), skipped: skipped.sort(), failed: failed.sort()};
}

/** The delegate doc id at the end of a delegates/{id} path. */
export function delegateIdOfPath(path: string): string {
  const parts = path.split("/");
  return parts[parts.length - 1] ?? "";
}
