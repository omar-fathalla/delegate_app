/**
 * TAS-361 (phase 2): the decisions behind delegateCheckIn / delegateCheckOut.
 *
 * The app used to write attendance_logs itself and to run every check on the
 * phone. The callables move the checks to the server: the branch comes from
 * Firestore (never from the request), the distance uses radius + 50 m, one
 * open session per delegate, the same branch at most once per Cairo day, and
 * the identity comes from the token. A check-out is never refused for the
 * distance; it is flagged (checkOutOutsideBranch) for HR.
 *
 * Limits: the position is still the one the phone sends. TAS-372 adds the
 * signed branch QR and the App Check integrity mark (attendance_qr_logic.ts).
 */
import {
  GEOFENCE_TOLERANCE_METERS,
  branchGeofence,
  haversineMeters,
} from "./delegate_tracking_verify_logic";

/** Same window the app and HR screens use for a forgotten session. */
export const OPEN_SESSION_WINDOW_MS = (11 * 60 + 30) * 60 * 1000;

export type Doc = Record<string, unknown> | null | undefined;

/** Machine-readable refusal; the app picks its Arabic message from it. */
export type AttendanceReason =
  | "not_delegate"
  | "bad_request"
  | "no_branch"
  | "branch_not_found"
  | "branch_without_location"
  | "branch_other_chain"
  | "not_member"
  | "no_position"
  | "outside_branch"
  | "open_session_same_branch"
  | "open_session_other_branch"
  | "same_branch_today"
  | "record_not_found"
  | "not_owner"
  | "already_checked_out"
  // TAS-372: the scanned QR.
  | "qr_invalid"
  | "qr_old"
  // TAS-458: no QR sent online to a branch of a QR chain.
  | "qr_missing";

export interface Refusal {
  ok: false;
  reason: AttendanceReason;
  /** Arabic text the app may show as is. */
  message: string;
  distanceMeters?: number;
  allowedMeters?: number;
  branchName?: string;
}

export const MESSAGES: Record<AttendanceReason, string> = {
  not_delegate: "تسجيل الحضور للمناديب بس.",
  bad_request: "البيانات اللي اتبعتت ناقصة. حدّث التطبيق وجرّب تاني.",
  no_branch: "اختار الفرع الأول.",
  branch_not_found: "الفرع ده مش موجود. اتأكد من الكود أو كلّم المشرف.",
  branch_without_location: "مكان الفرع مش متسجل في النظام. بلّغ المشرف.",
  branch_other_chain: "الفرع ده تبع سلسلة إنت مش فيها.",
  not_member: "إنت مش مسجل في الشركة دي. كلّم المشرف.",
  no_position: "مش قادرين نحدد مكانك. شغّل الـ GPS وجرّب تاني.",
  outside_branch: "إنت برّه نطاق الفرع.",
  open_session_same_branch: "إنت مسجل حضور في الفرع ده بالفعل، والجلسة لسه مفتوحة.",
  open_session_other_branch: "عندك حضور مفتوح في فرع تاني. سجّل انصراف الأول.",
  same_branch_today: "ماينفعش تسجل حضور في نفس الفرع مرتين في نفس اليوم.",
  record_not_found: "سجل الحضور مش موجود.",
  not_owner: "سجل الحضور ده مش بتاعك.",
  already_checked_out: "إنت سجلت انصراف بالفعل.",
  qr_invalid: "الكود ده مش كود حضور سليم للفرع ده. امسح الكود المطبوع في الفرع.",
  qr_old: "الكود ده قديم، والمشرف عمل كود جديد للفرع. امسح الكود المطبوع في الفرع دلوقتي.",
  qr_missing: "الفرع ده الحضور فيه بالـ QR. امسح الكود المطبوع في الفرع.",
};

export function refuse(reason: AttendanceReason, extra: Partial<Refusal> = {}): Refusal {
  return {ok: false, reason, message: MESSAGES[reason], ...extra};
}

function str(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

function num(value: unknown): number | null {
  return typeof value === "number" && Number.isFinite(value) ? value : null;
}

/** Org ids the delegate token names (claims `orgId` + `orgIds`). */
export function tokenOrgIds(token: Doc): string[] {
  const t = token || {};
  const list = Array.isArray(t.orgIds) ? t.orgIds.map(str) : [];
  return [...new Set([str(t.orgId), ...list].filter(Boolean))];
}

export function isDelegateToken(token: Doc): boolean {
  return str((token || {}).role) === "delegate";
}

/**
 * TAS-674: a delegate whose stored Auth user lost its claims (the set failed
 * over Firebase's 1000-byte limit) gets ID tokens with no role at all. Such a
 * token still acts as a delegate here, because every caller of this proves
 * the delegate: the check-in needs the delegate doc under the chain and the
 * check-out the record's owner. A token with any other role stays out.
 */
export function isDelegateOrUnclaimedToken(token: Doc): boolean {
  const role = str((token || {}).role);
  return role === "delegate" || role === "";
}

const ID_RE = /^[A-Za-z0-9_-]{6,128}$/;

export interface CheckInInput {
  branchId: string;
  branchOrganizationUID: string;
  organizationId: string;
  companyId: string;
  lat: number | null;
  lng: number | null;
  requestId: string;
  deviceInfo: string;
  branchName: string;
  delegateName: string;
  phoneNumber: string;
  companyName: string;
  personalPhotoURL: string;
  /** TAS-372: the scanned QR as sent by the app (parsed by parseQrProof). */
  qr: unknown;
  /** TAS-363: set when the check-in was saved on the phone without network. */
  offline: OfflineMeta | null;
}

/**
 * TAS-363: a record saved on the phone without network and sent later.
 * `capturedAtMs` is the phone's trusted time (last server time + boot clock),
 * `timeTrusted` is the phone's own verdict (false after a restart or with no
 * sync), `syncedAtMs` the server time of the phone's last sync.
 */
export interface OfflineMeta {
  capturedAtMs: number | null;
  timeTrusted: boolean;
  syncedAtMs: number | null;
}

export function parseOffline(data: unknown): OfflineMeta | null {
  const d = (data && typeof data === "object") ? data as Record<string, unknown> : null;
  if (!d || d.offline !== true) return null;
  const captured = num(d.capturedAtMs);
  const synced = num(d.syncedAtMs);
  return {
    capturedAtMs: captured != null && captured > 0 ? Math.round(captured) : null,
    timeTrusted: d.timeTrusted === true,
    syncedAtMs: synced != null && synced > 0 ? Math.round(synced) : null,
  };
}

/** Oldest offline record the server accepts with its own time (24 h). */
export const OFFLINE_MAX_AGE_MS = 24 * 60 * 60 * 1000;
/** Clock skew allowed between the phone's trusted time and the server. */
export const OFFLINE_FUTURE_SKEW_MS = 2 * 60 * 1000;

export type OfflineTimeIssue =
  | "device_untrusted"
  | "no_captured_time"
  | "in_future"
  | "too_old"
  | "before_last_sync"
  | "before_last_session";

export interface OfflineTime {
  /** The time the record counts from (ms). */
  atMs: number;
  /** True when `atMs` is the phone's captured time and passed every limit. */
  trusted: boolean;
  /** Why the server used its own time instead, if it did. */
  issue: OfflineTimeIssue | null;
}

/**
 * TAS-363 (user decision 27 Nov): hours count right away. A trusted captured
 * time inside the limits counts as is; otherwise the record counts from the
 * time it reached the server, and HR can adjust it. Never refuses.
 *
 * Limits: not in the future (2 min skew), at most 24 h old, not before the
 * phone's last sync, and after [notBeforeMs] (end of the last session for a
 * check-in, the check-in itself for a check-out).
 */
export function decideOfflineTime(meta: OfflineMeta, nowMs: number, notBeforeMs: number | null): OfflineTime {
  const server = (issue: OfflineTimeIssue): OfflineTime => ({atMs: nowMs, trusted: false, issue});
  if (!meta.timeTrusted) return server("device_untrusted");
  const at = meta.capturedAtMs;
  if (at == null) return server("no_captured_time");
  if (at > nowMs + OFFLINE_FUTURE_SKEW_MS) return server("in_future");
  if (nowMs - at > OFFLINE_MAX_AGE_MS) return server("too_old");
  if (meta.syncedAtMs != null && (at < meta.syncedAtMs || meta.syncedAtMs > nowMs + OFFLINE_FUTURE_SKEW_MS)) {
    return server("before_last_sync");
  }
  if (notBeforeMs != null && at <= notBeforeMs) return server("before_last_session");
  return {atMs: Math.min(at, nowMs), trusted: true, issue: null};
}

/** Latest moment the caller's recent records reach (check-in or check-out). */
export function lastRecordEndMs(recent: RecentLog[]): number | null {
  let max: number | null = null;
  for (const l of recent) {
    for (const v of [l.atMs, l.endMs]) {
      if (v != null && (max == null || v > max)) max = v;
    }
  }
  return max;
}

/** Validates the request shape. Everything trusted is re-read on the server. */
export function parseCheckIn(data: unknown): CheckInInput | Refusal {
  const d = (data && typeof data === "object") ? data as Record<string, unknown> : {};
  const organizationId = str(d.organizationId);
  const companyId = str(d.companyId);
  const requestId = str(d.requestId);
  if (!organizationId || !companyId || !ID_RE.test(requestId)) return refuse("bad_request");
  const branchId = str(d.branchId);
  if (!branchId) return refuse("no_branch");
  return {
    branchId,
    branchOrganizationUID: str(d.branchOrganizationUID) || organizationId,
    organizationId,
    companyId,
    lat: num(d.lat),
    lng: num(d.lng),
    requestId,
    deviceInfo: str(d.deviceInfo).slice(0, 300),
    branchName: str(d.branchName).slice(0, 200),
    delegateName: str(d.delegateName).slice(0, 200),
    phoneNumber: str(d.phoneNumber).slice(0, 30),
    companyName: str(d.companyName).slice(0, 200),
    personalPhotoURL: str(d.personalPhotoURL).slice(0, 1000),
    qr: d.qr,
    offline: parseOffline(d),
  };
}

export interface CheckOutInput {
  attendanceId: string;
  lat: number | null;
  lng: number | null;
  offline: OfflineMeta | null;
}

export function parseCheckOut(data: unknown): CheckOutInput | Refusal {
  const d = (data && typeof data === "object") ? data as Record<string, unknown> : {};
  const attendanceId = str(d.attendanceId);
  if (!ID_RE.test(attendanceId)) return refuse("bad_request");
  return {attendanceId, lat: num(d.lat), lng: num(d.lng), offline: parseOffline(d)};
}

function validPos(lat: number | null, lng: number | null): boolean {
  if (lat == null || lng == null) return false;
  if (Math.abs(lat) > 90 || Math.abs(lng) > 180) return false;
  return !(lat === 0 && lng === 0);
}

/** Calendar day in Cairo (Africa/Cairo, DST-aware), e.g. "2026-11-27". */
export function cairoDay(ms: number): string {
  return new Intl.DateTimeFormat("en-CA", {
    timeZone: "Africa/Cairo", year: "numeric", month: "2-digit", day: "2-digit",
  }).format(new Date(ms));
}

/** A recent attendance record of the caller, reduced to what the rules use. */
export interface RecentLog {
  id: string;
  type: string;
  /** Check-in time in ms (server timestamp), or null while pending. */
  atMs: number | null;
  branchId: string;
  branchOrganizationUID: string;
  branchName: string;
  closed: boolean;
  /** Check-out time in ms, when the session has one. */
  endMs: number | null;
}

export function toRecentLog(id: string, data: Doc, toMs: (v: unknown) => number | null): RecentLog {
  const d = data || {};
  return {
    id,
    type: str(d.type),
    atMs: toMs(d.timestamp),
    branchId: str(d.branchId),
    branchOrganizationUID: str(d.branchOrganizationUID) || str(d.organizationId),
    branchName: str(d.branchName),
    closed: d.checkOutTime != null || d.isAutoCheckOut === true || d.missingCheckOut === true,
    endMs: toMs(d.checkOutTime),
  };
}

function sameBranch(log: RecentLog, input: CheckInInput): boolean {
  if (log.branchId) {
    return log.branchId === input.branchId &&
      (!log.branchOrganizationUID || log.branchOrganizationUID === input.branchOrganizationUID);
  }
  // Legacy logs without branchId: compare the stored name.
  return !!log.branchName && log.branchName === input.branchName;
}

export interface CheckInDecisionInput {
  input: CheckInInput;
  token: Doc;
  /** organizations/{org}/companies/{co}/delegates/{delegateId}, or null. */
  membership: Doc;
  /**
   * TAS-674: delegate_memberships/{delegateId}.orgIds, the chains that no
   * longer fit in the claims. Empty when the doc is missing.
   */
  chainOrgIds?: string[];
  /** The branch as stored (nested under its chain, then root), or null. */
  branch: Doc;
  /** The caller's latest attendance records (newest first). */
  recent: RecentLog[];
  nowMs: number;
}

export interface CheckInAccepted {
  ok: true;
  distanceMeters: number;
  allowedMeters: number;
}

/** Every check a check-in must pass, in the order the app shows them. */
export function decideCheckIn(x: CheckInDecisionInput): CheckInAccepted | Refusal {
  const {input} = x;
  if (!isDelegateOrUnclaimedToken(x.token)) return refuse("not_delegate");
  // TAS-674: the claims carry the primary chain (and the others only while
  // they fit). The delegate doc under the requested chain proves that chain,
  // and delegate_memberships lists the rest for the branch's chain.
  const orgs = new Set(tokenOrgIds(x.token));
  if (x.membership) orgs.add(input.organizationId);
  for (const org of x.chainOrgIds || []) if (str(org)) orgs.add(str(org));
  const status = str((x.membership || {}).status).toLowerCase();
  if (!x.membership || ["deleted", "removed", "archived"].includes(status)) {
    return tokenOrgIds(x.token).includes(input.organizationId) ? refuse("not_member") : refuse("branch_other_chain");
  }
  if (!orgs.has(input.organizationId) || !orgs.has(input.branchOrganizationUID)) {
    return refuse("branch_other_chain");
  }

  // One open session per delegate, whatever the day (a session older than
  // the auto-close window is a forgotten one: TAS-362 closes it).
  const open = x.recent.find((l) => l.type === "check_in" && !l.closed &&
    (l.atMs == null || x.nowMs - l.atMs < OPEN_SESSION_WINDOW_MS));
  if (open) {
    return sameBranch(open, input) ?
      refuse("open_session_same_branch") :
      refuse("open_session_other_branch", {branchName: open.branchName || undefined});
  }
  const today = cairoDay(x.nowMs);
  if (x.recent.some((l) => l.type === "check_in" && l.atMs != null &&
    cairoDay(l.atMs) === today && sameBranch(l, input))) {
    return refuse("same_branch_today");
  }

  if (!x.branch) return refuse("branch_not_found");
  const fence = branchGeofence(x.branch);
  if (!fence) return refuse("branch_without_location");
  if (!validPos(input.lat, input.lng)) return refuse("no_position");
  const distance = haversineMeters(input.lat as number, input.lng as number, fence.lat, fence.lng);
  const allowed = fence.radius + GEOFENCE_TOLERANCE_METERS;
  if (distance > allowed) {
    return refuse("outside_branch", {
      distanceMeters: Math.round(distance),
      allowedMeters: Math.round(allowed),
      message: `إنت برّه نطاق الفرع (${Math.round(distance)} متر). المسموح ${Math.round(allowed)} متر.`,
    });
  }
  return {ok: true, distanceMeters: Math.round(distance * 10) / 10, allowedMeters: allowed};
}

/** The check-in record the server writes (timestamp added by the caller). */
export function buildCheckInDoc(input: CheckInInput, delegateId: string): Record<string, unknown> {
  const doc: Record<string, unknown> = {
    delegateId,
    userId: delegateId,
    companyId: input.companyId,
    organizationId: input.organizationId,
    type: "check_in",
    location: {latitude: input.lat, longitude: input.lng},
    deviceInfo: input.deviceInfo,
    branchName: input.branchName,
    branchId: input.branchId,
    branchOrganizationUID: input.branchOrganizationUID,
    source: "server",
  };
  if (input.delegateName) doc.delegateName = input.delegateName;
  if (input.phoneNumber) doc.phoneNumber = input.phoneNumber;
  if (input.companyName) doc.companyName = input.companyName;
  if (input.personalPhotoURL) doc.personalPhotoURL = input.personalPhotoURL;
  return doc;
}

/**
 * TAS-363: fields that flag an offline record for HR (a flag only, not a
 * condition for pay). `capturedAt` is what the phone claimed, `timeTrusted`
 * is the server's verdict after the limits.
 *
 * TAS-444: every field written here (plain and with the checkOut prefix) is
 * server-only. Add a new one to attendanceServerKeys() in firestore.rules;
 * functions/test/attendance_callables_logic.test.js compares the two lists.
 */
export function offlineFields(
  prefix: "" | "checkOut",
  meta: OfflineMeta,
  time: OfflineTime,
  ts: (ms: number) => unknown = (ms) => ms,
): Record<string, unknown> {
  const k = (name: string) => prefix ? `${prefix}${name[0].toUpperCase()}${name.slice(1)}` : name;
  const out: Record<string, unknown> = {
    [k("timeTrusted")]: time.trusted,
    [k("deviceTimeTrusted")]: meta.timeTrusted,
  };
  if (meta.capturedAtMs != null) out[k("capturedAt")] = ts(meta.capturedAtMs);
  if (meta.syncedAtMs != null) out[k("deviceSyncedAt")] = ts(meta.syncedAtMs);
  if (time.issue) out[k("offlineTimeIssue")] = time.issue;
  return out;
}

export interface CheckOutDecisionInput {
  attendanceId: string;
  record: Doc;
  /** Every id that names the caller (uid + delegateId claim). */
  selfIds: string[];
  token: Doc;
}

export type CheckOutDecision =
  | {ok: true; already: boolean}
  | Refusal;

/** Ownership and state; the distance never refuses a check-out. */
export function decideCheckOut(x: CheckOutDecisionInput): CheckOutDecision {
  // TAS-674: ownership below proves the caller; a token with no claims is allowed.
  if (!isDelegateOrUnclaimedToken(x.token)) return refuse("not_delegate");
  if (!x.record) return refuse("record_not_found");
  const r = x.record;
  if (str(r.type) && str(r.type) !== "check_in") return refuse("record_not_found");
  const owner = [str(r.delegateId), str(r.userId)].filter(Boolean);
  if (!owner.some((id) => x.selfIds.includes(id))) return refuse("not_owner");
  if (r.checkOutTime != null) {
    // A retry after a timeout whose first attempt landed: same result.
    if (str(r.checkOutDocId) === `${x.attendanceId}_out`) return {ok: true, already: true};
    return refuse("already_checked_out");
  }
  return {ok: true, already: false};
}

/** Distance of the check-out, for the response and the flag. */
export function checkOutDistance(lat: number | null, lng: number | null, branch: Doc):
  {distanceMeters: number | null; outside: boolean} {
  const fence = branchGeofence(branch);
  if (!fence || !validPos(lat, lng)) return {distanceMeters: null, outside: false};
  const d = haversineMeters(lat as number, lng as number, fence.lat, fence.lng);
  return {distanceMeters: Math.round(d * 10) / 10, outside: d > fence.radius + GEOFENCE_TOLERANCE_METERS};
}
