/**
 * TAS-485: one definition of an active staff account (a `users` doc), shared
 * by the supervisor cards (getMySupervisorCards), the supervisor broadcast
 * push and the branch-location report notifications.
 *
 * Deny-list on purpose: live staff statuses are "Approved" (claimStaffInvite),
 * "approved", "active" or missing, so only an explicitly stopped account, or
 * one flagged isActive: false, is dropped. Any other status counts as active.
 *
 * Roles are not part of this: each caller keeps its own role check.
 */
export const INACTIVE_STAFF_STATUSES: ReadonlySet<string> = new Set([
  "suspended", "rejected", "deleted", "inactive", "disabled",
]);

export function isActiveStaff(u: {status?: unknown; isActive?: unknown}): boolean {
  if (u.isActive === false) return false;
  const s = typeof u.status === "string" ? u.status.trim().toLowerCase() : "";
  return !INACTIVE_STAFF_STATUSES.has(s);
}
