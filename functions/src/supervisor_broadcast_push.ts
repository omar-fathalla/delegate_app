/**
 * TAS-211: attendance / fake-GPS / geofence alerts are written once as
 * notifications with delegateUid = "supervisor_<companyUID>" (TAS-71). The
 * app inbox reads that broadcast, but onNotificationCreated looked up
 * fcm_tokens/supervisor_<co>, found nothing, and no push was sent.
 *
 * This resolves the company's supervisors and company admins on the server
 * and returns their uids, so the caller can push to their own tokens.
 * Push only: no extra notification docs are written.
 *
 * TAS-434 (user decision 28 Nov 2026): there is no "supervisor delegate".
 * A delegate whose position is Supervisor is a plain delegate and is not a
 * recipient; only company staff (supervisor / company admin roles) are.
 */
import type * as admin from "firebase-admin";
import {isActiveStaff} from "./staff_status";

export const SUPERVISOR_BROADCAST_PREFIX = "supervisor_";

/** Company id of a supervisor broadcast target, or "" when it is not one. */
export function supervisorBroadcastCompany(delegateUid: unknown): string {
  if (typeof delegateUid !== "string") return "";
  if (!delegateUid.startsWith(SUPERVISOR_BROADCAST_PREFIX)) return "";
  return delegateUid.slice(SUPERVISOR_BROADCAST_PREFIX.length).trim();
}

/** Same audience as the app inbox (isSupervisorOrAdmin), company roles only. */
export function isCompanySupervisorRole(role: unknown): boolean {
  const r = String(role ?? "").trim().toLowerCase();
  if (!r) return false;
  if (r.includes("super") && !r.includes("supervisor")) return false; // super admin: global, not per company
  if (r.includes("support")) return false;
  return r.includes("supervisor") || r.includes("admin");
}

export interface StaffUser {uid: string; role?: unknown; status?: unknown; isActive?: unknown}

export interface SupervisorSources {
  staffUsers: Array<StaffUser>;
}

/** Unique recipient uids: active company supervisor/admin staff only. */
export function supervisorRecipientUids(src: SupervisorSources): string[] {
  const out = new Set<string>();
  for (const u of src.staffUsers) {
    if (u.uid && isCompanySupervisorRole(u.role) && isActiveStaff(u)) out.add(u.uid);
  }
  return Array.from(out);
}

/** The fields the push needs from a `users` doc (TAS-485: isActive too). */
export function staffUserFrom(uid: string, get: (field: string) => unknown): StaffUser {
  return {uid, role: get("role"), status: get("status"), isActive: get("isActive")};
}

/** Loads the company's staff users for [companyId]. */
export async function loadSupervisorSources(
  db: admin.firestore.Firestore,
  companyId: string,
): Promise<SupervisorSources> {
  const users = db.collection("users");
  const [byUid, byId] = await Promise.all([
    users.where("companyUID", "==", companyId).get(),
    users.where("companyId", "==", companyId).get(),
  ]);
  const staffUsers = new Map<string, StaffUser>();
  for (const snap of [byUid, byId]) {
    for (const doc of snap.docs) staffUsers.set(doc.id, staffUserFrom(doc.id, (k) => doc.get(k)));
  }
  return {staffUsers: Array.from(staffUsers.values())};
}
