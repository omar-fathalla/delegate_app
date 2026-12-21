/**
 * TAS-1066: a delegate's phone still writes the geofence alerts to the
 * company supervisors (`supervisor_<co>` broadcast, TAS-71), and store apps
 * (v1.15.1 and older) send their own `title` / `body`. A modified app could
 * put any text there, e.g. the fake-GPS security warning, under the allowed
 * `geofence_breach` type, and the push and the supervisor inbox showed it.
 *
 * The server now owns the text of these alerts: onNotificationCreated
 * builds a fixed title per type and a body from the delegate's own record
 * (name), the client's branch name and distance (cleaned and capped), uses
 * it for the push, and writes it back over the client's text on the doc.
 * Old apps keep working: the create is still allowed, only the words change.
 */

/** Alert types a delegate's phone may still write (TAS-885 keeps these). */
export const DELEGATE_GEOFENCE_TYPES = [
  "geofence_breach",
  "geofence_breach_offline_sync",
  "geofence_return",
] as const;

export type DelegateGeofenceType = typeof DELEGATE_GEOFENCE_TYPES[number];

/** Fixed titles, same words the store app used for each type. */
export const GEOFENCE_TITLES: Record<DelegateGeofenceType, string> = {
  geofence_breach: "⚠️ تنبيه خروج مؤكد عن نطاق الفرع",
  geofence_breach_offline_sync: "⚠️ تنبيه خروج موثق (أثناء انقطاع الاتصال)",
  geofence_return: "🟢 عودة المندوب لنطاق الفرع",
};

const MAX_NAME = 60;
const MAX_METERS = 100000;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

export function isDelegateGeofenceType(type: unknown): type is DelegateGeofenceType {
  return typeof type === "string" && (DELEGATE_GEOFENCE_TYPES as readonly string[]).includes(type);
}

/**
 * True for a geofence alert written by a client (not by a function), so its
 * text must come from the server. `createdBy: "server"` marks function docs.
 */
export function needsServerText(n: Record<string, unknown>): boolean {
  return isDelegateGeofenceType(n.type) && str(n.createdBy) !== "server";
}

/**
 * A client-sent name for the body: letters (any script), digits, spaces and
 * a few plain marks only, so no emoji, warning signs or line breaks; capped.
 */
export function cleanClientText(v: unknown): string {
  const s = str(v)
    .replace(/[\uFE00-\uFE0F\u200B-\u200F\u202A-\u202E\u2066-\u2069]/g, "")
    .replace(/[^\p{L}\p{M}\p{N} ._()\-/]/gu, " ")
    .replace(/\s+/g, " ")
    .trim();
  return Array.from(s).slice(0, MAX_NAME).join("").trim();
}

export function cleanMeters(v: unknown): number {
  const n = typeof v === "number" ? v : Number(v);
  if (!Number.isFinite(n) || n <= 0) return 0;
  return Math.min(Math.round(n), MAX_METERS);
}

export interface GeofenceTextInput {
  /** Name from the delegate's membership doc; "" when none was found. */
  serverName: string;
  /** The notification doc as the client wrote it. */
  notification: Record<string, unknown>;
}

export interface AlertText {title: string; body: string}

/** Title and body the server stands behind for a delegate geofence alert. */
export function geofenceAlertText(type: DelegateGeofenceType, i: GeofenceTextInput): AlertText {
  const n = i.notification;
  const name = cleanClientText(i.serverName) || cleanClientText(n.targetDelegateName) || "المندوب";
  const branch = cleanClientText(n.branchName) || "غير محدد";
  const meters = cleanMeters(n.breachDistanceMeters);
  const far = meters > 0 ? ` بـ ${meters} متر` : "";
  switch (type) {
  case "geofence_breach":
    return {
      title: GEOFENCE_TITLES[type],
      body: `المندوب ${name} خرج عن نطاق فرع (${branch})${far} ومستمر خارج النطاق بعد فترة السماح.`,
    };
  case "geofence_breach_offline_sync":
    return {
      title: GEOFENCE_TITLES[type],
      body: `تم رصد مغادرة المندوب ${name} لنطاق فرع (${branch})${far} أثناء انقطاع الاتصال.`,
    };
  case "geofence_return":
    return {
      title: GEOFENCE_TITLES[type],
      body: `عاد المندوب ${name} إلى داخل نطاق فرع (${branch}).`,
    };
  }
}

/** Display name from a delegate membership doc (field names vary). */
export function membershipName(link: Record<string, unknown> | null | undefined): string {
  const d = link || {};
  const full = str(d.fullName);
  if (full) return full;
  const parts = [str(d.firstName), str(d.middleName), str(d.lastName)].filter((p) => p);
  if (parts.length) return parts.join(" ");
  return str(d.name);
}

/**
 * The membership doc path for the writer: organizations/{org}/companies/
 * {co}/delegates/{createdBy}. null when an id is missing or not a doc id.
 */
export function membershipPath(n: Record<string, unknown>, companyId: string): string | null {
  const ok = (v: string) => /^[A-Za-z0-9_-]{1,128}$/.test(v);
  const org = str(n.organizationUID) || str(n.organizationId);
  const who = str(n.createdBy);
  if (!ok(org) || !ok(companyId) || !ok(who)) return null;
  return `organizations/${org}/companies/${companyId}/delegates/${who}`;
}
