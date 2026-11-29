/**
 * TAS-372: the printed branch QR, signed by the server, and the device
 * integrity mark of a check-in.
 *
 * User decision (27 Nov): a printed QR signed by the server with a version
 * number. The admin regenerates it from the branch screen (version + 1), so
 * the old printed QR of that branch stops working. No tablet, no QR that
 * changes every minute.
 *
 * QR content (JSON, what the admin prints):
 *   {type: "attendance", v: 2, branch, branchId, organizationUID, qrVersion, sig}
 * Old app versions read it as before (they only look at type/branch/
 * branchId/organizationUID), so the new QR works with them too.
 *
 * sig = base64url(HMAC-SHA256(key, "tashil-att-qr|2|<org>|<branchId>|<qrVersion>")),
 * key from Secret Manager (ATTENDANCE_QR_KEY). The branch doc keeps the
 * current `qrVersion`; it binds nothing by itself (the signature does).
 *
 * Transition: a QR without a signature (old JSON, or a branch name only) is
 * accepted and the record is marked `qrCheck: "legacy"`, unless the branch
 * already has a signed QR (`qrVersion` set: the admin printed the new one,
 * so the old print is void) or ATTENDANCE_LEGACY_QR=reject (after the forced
 * update).
 */
import * as crypto from "crypto";
import {Refusal, refuse} from "./attendance_callables_logic";

export const QR_FORMAT = 2;

/** Server-only fields of attendance_logs (the rules refuse them from clients). */
export const ATTENDANCE_SERVER_INTEGRITY_FIELDS = ["qrCheck", "qrVersion", "deviceIntegrity"] as const;

/**
 * `signed` / `legacy` / `none` as before. TAS-458 (no QR sent, never a
 * refusal by itself):
 * - `none_on_qr_branch`: a location chain, but the branch has a signed QR
 *   (same value as TAS-422).
 * - `none_offline_qr_mode`: a QR chain, check-in sent as offline. Online it
 *   is refused (`qr_missing`); offline is never refused until the forced
 *   update, so HR sees it instead (TAS-445).
 */
export type QrCheck = "signed" | "legacy" | "none" | "none_on_qr_branch" | "none_offline_qr_mode";
export type DeviceIntegrity = "verified" | "replayed" | "missing";

export type QrReason = "qr_invalid" | "qr_old" | "qr_missing";

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function qrRefuse(reason: QrReason): Refusal {
  return refuse(reason);
}

/** The app's name fallback: every chain is location except فتح الله / fathalla. */
function qrByName(name: unknown): boolean {
  const n = (typeof name === "string" ? name : "").toLowerCase();
  return n.includes("فتح الله") || n.includes("fathalla");
}

/**
 * TAS-458: whether a chain checks in by QR, for the server to refuse a
 * check-in without a QR. The same rule as the app's `isGeofenceAttendanceMode`
 * (lib/features/attendance/domain/geofence_helpers.dart), negated: a string
 * `attendanceMode` on the chain doc wins (`geofence` / `gps` = location,
 * anything else = QR, case-sensitive like Dart; the app reads the same doc).
 * Otherwise (missing, or not a string, which the app's `as String?` drops)
 * the app falls back to a name, and for the delegate's own chain that name
 * is the delegate doc's `organizationName`, not the chain doc's `name`. So
 * the server says QR only when both names say فتح الله / fathalla: it never
 * refuses unless the app is surely in QR mode (review, 29 Nov).
 *
 * [delegateOrganizationName]: `organizationName` of the delegate doc
 * (membership); null/undefined when unknown, which means location.
 */
export function isQrAttendanceChain(org: Record<string, unknown> | null | undefined,
  delegateOrganizationName?: unknown): boolean {
  const o = org || {};
  const mode = o.attendanceMode;
  if (typeof mode === "string") return !(mode === "geofence" || mode === "gps");
  return qrByName(o.name) && qrByName(delegateOrganizationName);
}

/** The branch's current QR version (0 = no signed QR issued yet). */
export function branchQrVersion(branch: Record<string, unknown> | null | undefined): number {
  const v = (branch || {}).qrVersion;
  return typeof v === "number" && Number.isInteger(v) && v > 0 ? v : 0;
}

export function qrSigningInput(organizationUID: string, branchId: string, qrVersion: number): string {
  return `tashil-att-qr|${QR_FORMAT}|${organizationUID}|${branchId}|${qrVersion}`;
}

export function signQr(key: string, organizationUID: string, branchId: string, qrVersion: number): string {
  return crypto.createHmac("sha256", key)
    .update(qrSigningInput(organizationUID, branchId, qrVersion))
    .digest("base64url");
}

function safeEqual(a: string, b: string): boolean {
  const x = Buffer.from(a);
  const y = Buffer.from(b);
  return x.length === y.length && crypto.timingSafeEqual(x, y);
}

/** What the admin prints. */
export function buildQrPayload(x: {
  key: string;
  organizationUID: string;
  branchId: string;
  branchName: string;
  qrVersion: number;
}): Record<string, unknown> {
  return {
    type: "attendance",
    v: QR_FORMAT,
    branch: x.branchName,
    branchId: x.branchId,
    organizationUID: x.organizationUID,
    qrVersion: x.qrVersion,
    sig: signQr(x.key, x.organizationUID, x.branchId, x.qrVersion),
  };
}

/** The QR the app scanned, as sent to delegateCheckIn (`qr`). */
export type QrProof =
  | {kind: "none"}
  | {kind: "legacy"}
  | {kind: "signed"; branchId: string; organizationUID: string; qrVersion: number; sig: string};

export function parseQrProof(raw: unknown): QrProof {
  if (!raw || typeof raw !== "object") return {kind: "none"};
  const d = raw as Record<string, unknown>;
  const sig = str(d.sig);
  if (!sig) return d.legacy === true ? {kind: "legacy"} : {kind: "none"};
  const v = d.qrVersion;
  return {
    kind: "signed",
    branchId: str(d.branchId),
    organizationUID: str(d.organizationUID),
    qrVersion: typeof v === "number" && Number.isInteger(v) ? v : -1,
    sig: sig.slice(0, 200),
  };
}

export interface QrDecisionInput {
  proof: QrProof;
  /** The branch the check-in names (already validated by parseCheckIn). */
  branchId: string;
  branchOrganizationUID: string;
  branch: Record<string, unknown> | null | undefined;
  key: string;
  /** "reject" after the forced update; anything else accepts legacy QRs. */
  legacyMode: string;
  /** TAS-458: the branch's chain checks in by QR (isQrAttendanceChain). */
  qrChain?: boolean;
  /** TAS-458: the check-in was sent as offline (client flag, unproven). */
  offline?: boolean;
}

export type QrDecision = {ok: true; qrCheck: QrCheck; qrVersion?: number} | Refusal;

/** Checks the scanned QR against the branch (runs before the geofence). */
export function decideQr(x: QrDecisionInput): QrDecision {
  const current = branchQrVersion(x.branch);
  const p = x.proof;
  if (p.kind === "none") {
    // TAS-458: a QR chain needs the QR online; offline is marked, not refused.
    if (x.qrChain) return x.offline ? {ok: true, qrCheck: "none_offline_qr_mode"} : qrRefuse("qr_missing");
    return {ok: true, qrCheck: current > 0 ? "none_on_qr_branch" : "none"};
  }
  if (p.kind === "legacy") {
    if (current > 0 || x.legacyMode === "reject") return qrRefuse("qr_old");
    return {ok: true, qrCheck: "legacy"};
  }
  if (!x.key) return qrRefuse("qr_invalid");
  if (p.branchId !== x.branchId || p.organizationUID !== x.branchOrganizationUID || p.qrVersion < 1) {
    return qrRefuse("qr_invalid");
  }
  if (!safeEqual(p.sig, signQr(x.key, p.organizationUID, p.branchId, p.qrVersion))) {
    return qrRefuse("qr_invalid");
  }
  if (p.qrVersion !== current) return qrRefuse("qr_old");
  return {ok: true, qrCheck: "signed", qrVersion: p.qrVersion};
}

/**
 * Device integrity from the App Check token of the call (Play Integrity on
 * Android, DeviceCheck/App Attest on iOS). The app sends a limited-use token
 * and the callable consumes it, so a replayed token is marked too. Only
 * marked, never refused, until enforcement after the forced update.
 */
export function deviceIntegrityOf(app: {alreadyConsumed?: boolean} | null | undefined): DeviceIntegrity {
  if (!app) return "missing";
  return app.alreadyConsumed ? "replayed" : "verified";
}

/** Global staff, or the branch's own chain admin (same as the branch rules). */
export function mayManageBranchQr(token: Record<string, unknown> | null | undefined, canonRole: string,
  branchOrganizationUID: string): boolean {
  if (canonRole === "super-admin" || canonRole === "technical_support") return true;
  if (canonRole !== "organization-admin") return false;
  const t = token || {};
  const org = str(t.orgId) || str(t.organizationId);
  return !!org && org === branchOrganizationUID;
}
