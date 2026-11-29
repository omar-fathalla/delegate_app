/**
 * TAS-457: who a delegate refused on a new device should call.
 *
 * User decision 28 Nov 2026: the supervisor is the company's supervisor /
 * HR (a staff account in `users`), never a delegate. Same roles as the
 * supervisor cards (TAS-434 COMPANY_SUPERVISOR_ROLES) plus HR, so the
 * delegate sees the same person on the card and in this message.
 *
 * Pure: no firebase-admin, so unit tests load it after tsc.
 */

export const SUPERVISOR_CONTACT_ROLES = [
  "company-admin", "company_admin", "companyadmin", "admin",
  "supervisor", "company_supervisor",
  "hr", "company_hr", "human_resources",
];

/**
 * Spellings stored in `users.role`, for the `in` filter of the lookup (max
 * 30). The query keeps delegates (also in `users`) out, so a big company
 * still finds its supervisor; [roleKey] still checks each doc in memory.
 */
export const SUPERVISOR_CONTACT_ROLE_SPELLINGS = [
  ...SUPERVISOR_CONTACT_ROLES,
  "companyAdmin", "CompanyAdmin", "Company Admin", "company admin", "Company_Admin",
  "Admin", "ADMIN", "Supervisor", "SUPERVISOR",
  "Company Supervisor", "company supervisor", "companySupervisor",
  "HR", "Hr", "Company HR", "Human Resources",
  // Review: spellings stored or read elsewhere in the code.
  "company-hr", "company-supervisor", "companyHR", "Company-HR",
];

/**
 * `Company Admin`, `company-admin`, `company_admin` and `companyAdmin` are
 * the same role: lowercase, without spaces, dashes or underscores.
 */
export function roleKey(role: unknown): string {
  return str(role).toLowerCase().replace(/[-_\s]+/g, "");
}

const SUPERVISOR_CONTACT_KEYS = new Set(SUPERVISOR_CONTACT_ROLES.map(roleKey));

const INACTIVE_STATUSES = new Set([
  "suspended", "inactive", "disabled", "blocked", "banned", "deleted", "rejected",
]);

export interface StaffUserDoc {
  id: string;
  data: Record<string, unknown>;
}

export interface SupervisorContact {
  name: string;
  phone: string;
}

function str(value: unknown): string {
  if (typeof value === "string") return value.trim();
  if (typeof value === "number" && Number.isFinite(value)) return String(value);
  return "";
}

function millis(value: unknown): number | null {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "string") {
    const parsed = Date.parse(value);
    return Number.isNaN(parsed) ? null : parsed;
  }
  if (value && typeof value === "object" && "toMillis" in value) {
    const fn = (value as {toMillis?: unknown}).toMillis;
    if (typeof fn === "function") {
      const ms = (fn as () => number).call(value);
      return typeof ms === "number" && Number.isFinite(ms) ? ms : null;
    }
  }
  return null;
}

function nameOf(data: Record<string, unknown>): string {
  return str(data.fullName) || str(data.name) || str(data.displayName);
}

/** An active company supervisor / HR with a phone. */
export function isSupervisorContactCandidate(data: Record<string, unknown>): boolean {
  if (!SUPERVISOR_CONTACT_KEYS.has(roleKey(data.role))) return false;
  if (data.isActive === false) return false;
  if (INACTIVE_STATUSES.has(str(data.status).toLowerCase())) return false;
  return !!(str(data.phoneNumber) || str(data.phone));
}

/**
 * One contact, the same every time: the name shown on the delegate's doc
 * first, then the oldest createdAt, then docs with no createdAt, then id.
 */
export function pickSupervisorContact(
  docs: StaffUserDoc[],
  preferredName: string,
): SupervisorContact | null {
  const seen = new Set<string>();
  const wanted = preferredName.trim();
  const candidates = docs.filter((d) => {
    if (seen.has(d.id)) return false;
    seen.add(d.id);
    return isSupervisorContactCandidate(d.data);
  });
  if (candidates.length === 0) return null;
  candidates.sort((a, b) => {
    const aName = wanted && nameOf(a.data) === wanted ? 0 : 1;
    const bName = wanted && nameOf(b.data) === wanted ? 0 : 1;
    if (aName !== bName) return aName - bName;
    const aTime = millis(a.data.createdAt) ?? Number.MAX_SAFE_INTEGER;
    const bTime = millis(b.data.createdAt) ?? Number.MAX_SAFE_INTEGER;
    if (aTime !== bTime) return aTime - bTime;
    return a.id < b.id ? -1 : a.id > b.id ? 1 : 0;
  });
  const best = candidates[0].data;
  return {name: nameOf(best), phone: str(best.phoneNumber) || str(best.phone)};
}
