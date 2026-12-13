/**
 * TAS-713: the fake-GPS alert moves from the delegate's phone to the server.
 *
 * The app still raises the flag (isMockLocationDetected = true, mockDetectedAt
 * = request.time, TAS-529 rules). onDelegateTrackingWritten sees that write
 * and sends the supervisor broadcast + the security audit log once per day of
 * the detection (the company's own time zone), stamping the server-only
 * mockNotifiedAt in the same transaction. Pure logic, no Firebase imports.
 */
import {zoneDay} from "./company_zone_logic";
import {DELEGATE_PHONE_FIELDS} from "./delegate_identity";

type Doc = Record<string, unknown> | null | undefined;

export const MOCK_ALERT_TYPE = "mock_location_alert";
export const MOCK_AUDIT_ACTION = "mock_location_detected_during_tracking";
export const MOCK_ALERT_TITLE = "🚨 تحذير أمني: رصد موقع وهمي (Mock Location)";
/** Server-only: a copy of the mockDetectedAt an alert was sent for. */
export const MOCK_NOTIFIED_FIELD = "mockNotifiedAt";
/** A failing event older than this is logged and dropped, not retried forever. */
export const MAX_RETRY_AGE_MS = 60 * 60 * 1000;

function str(value: unknown): string {
  return typeof value === "string" ? value.trim() : "";
}

/** Millis of a Firestore Timestamp (anything with toMillis()), else null. */
export function instantMs(value: unknown): number | null {
  if (!value || typeof value !== "object") return null;
  const fn = (value as {toMillis?: unknown}).toMillis;
  if (typeof fn !== "function") return null;
  const ms = fn.call(value);
  return typeof ms === "number" && Number.isFinite(ms) ? ms : null;
}

/**
 * Same instant by value. Every event carries new Timestamp objects, so `!==`
 * would treat every location point as a new detection.
 */
export function sameInstant(a: unknown, b: unknown): boolean {
  return instantMs(a) === instantMs(b);
}

/**
 * The cheap filter, from the event alone (no read): the millis of a new
 * detection when this write raised the flag with a new mockDetectedAt, else
 * null. A flag left from an older detection (it stays true across shifts)
 * does nothing until the app writes a new mockDetectedAt, so the first
 * deploy sends nothing for old detections.
 */
export function newMockDetection(before: Doc, after: Doc): number | null {
  if (!after || after.isMockLocationDetected !== true) return null;
  const detected = instantMs(after.mockDetectedAt);
  if (detected == null) return null;
  if (before && sameInstant(before.mockDetectedAt, after.mockDetectedAt)) return null;
  return detected;
}

/** Alert when nothing was sent yet, or the last alert was on an earlier day. */
export function shouldAlert(detectedMs: number, notifiedMs: number | null, zone: string): boolean {
  if (notifiedMs == null) return true;
  return zoneDay(detectedMs, zone) > zoneDay(notifiedMs, zone);
}

/** Display name from the delegate link doc (field names vary). */
export function delegateNameOf(link: Doc): string {
  const d = link || {};
  const full = str(d.fullName);
  if (full) return full;
  const parts = [str(d.firstName), str(d.middleName), str(d.lastName)].filter((p) => p);
  if (parts.length) return parts.join(" ");
  return str(d.name);
}

export function delegatePhoneOf(link: Doc): string {
  const d = link || {};
  for (const f of DELEGATE_PHONE_FIELDS) {
    const v = str(d[f]);
    if (v) return v;
  }
  return "";
}

/** Branch name for the alert text only (never decides the recipients). */
export function branchNameOf(branch: Doc, fallback: unknown): string {
  const b = branch || {};
  return str(b.name) || str(b.branchName) || str(fallback);
}

export interface MockAlertInput {
  delegateId: string;
  organizationId: string;
  companyId: string;
  delegateName: string;
  delegatePhone: string;
  branchName: string;
}

export function mockAlertBody(i: MockAlertInput): string {
  return `تم رصد استخدام برنامج تزييف موقع (Fake GPS) بواسطة المندوب ${i.delegateName} في فرع (${i.branchName}).`;
}

/**
 * The supervisor broadcast, same map the app wrote
 * (delegate_tracking_service.dart _sendGeofenceNotification). [createdAt] is
 * the server timestamp sentinel from the caller.
 */
export function mockNotification(i: MockAlertInput, createdAt: unknown): Record<string, unknown> {
  return {
    title: MOCK_ALERT_TITLE,
    body: mockAlertBody(i),
    type: MOCK_ALERT_TYPE,
    delegateUid: `supervisor_${i.companyId}`,
    createdBy: "server",
    companyId: i.companyId,
    companyUID: i.companyId,
    organizationId: i.organizationId,
    organizationUID: i.organizationId,
    targetDelegateId: i.delegateId,
    targetDelegateName: i.delegateName,
    targetDelegatePhone: i.delegatePhone,
    branchName: i.branchName,
    breachDistanceMeters: 0,
    isRead: false,
    read: false,
    createdAt,
    deletedBy: [],
  };
}

/**
 * The security audit log the HR attendance tab reads (companyUID + timestamp
 * range, grouped by delegateUid, classified by action). [timestamp] is the
 * detection time (mockDetectedAt), not the run time.
 */
export function mockAuditLog(
  i: MockAlertInput,
  position: {latitude: number | null; longitude: number | null},
  timestamp: unknown,
): Record<string, unknown> {
  return {
    action: MOCK_AUDIT_ACTION,
    type: "security_violation",
    delegateUid: i.delegateId,
    delegateId: i.delegateId,
    companyUID: i.companyId,
    companyId: i.companyId,
    organizationUID: i.organizationId,
    organizationId: i.organizationId,
    delegateName: i.delegateName,
    delegatePhone: i.delegatePhone,
    branchName: i.branchName,
    latitude: position.latitude,
    longitude: position.longitude,
    timestamp,
    createdBy: "server",
  };
}
