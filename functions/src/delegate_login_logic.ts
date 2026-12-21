import * as crypto from "crypto";
import {hasDelegateIdentity, isDeletedDelegateStatus} from "./delegate_identity";
import {
  canonicalStatus,
  inferHoldsFromStatusReason,
  parseHolds,
  statusReasonFromHolds,
} from "./holds";

/**
 * Pure helpers for delegateLoginV2.
 *
 * Phone and national-ID normalization is intentionally tolerant of the
 * formats already stored on delegate documents (local 01…, +20, 0020,
 * Arabic/Persian digits, spaces and dashes). No document rewrite is required
 * for a delegate to sign in.
 */

const ARABIC_DIGITS = ["٠", "١", "٢", "٣", "٤", "٥", "٦", "٧", "٨", "٩"];
const PERSIAN_DIGITS = ["۰", "۱", "۲", "۳", "۴", "۵", "۶", "۷", "۸", "۹"];
const ENGLISH_DIGITS = ["0", "1", "2", "3", "4", "5", "6", "7", "8", "9"];

export const RATE_LIMIT_MAX_FAILURES = 5;
export const RATE_LIMIT_WINDOW_MS = 15 * 60 * 1000;
export const RATE_LIMIT_LOCK_MS = 15 * 60 * 1000;

/** Statuses that must not receive a delegate custom token. */
const DENIED_STATUSES = new Set([
  "pending",
  "suspended",
  "rejected",
  "blocked",
  "inactive",
  "disabled",
  "banned",
]);

const NATIONAL_ID_FIELDS = [
  "nationalityID",
  "nationalityId",
  "nationalId",
  "nationalID",
  "national_id",
  "idNumber",
];

const PHONE_FIELDS = ["phoneNumber", "phone", "mobile", "mobileNumber"];

export interface RateLimitState {
  failCount: number;
  windowStartMs: number;
  lockedUntilMs: number;
}

export interface DelegateCandidate {
  id: string;
  status: unknown;
  statusReason?: string;
  holds?: unknown;
  companyId: string;
  orgId: string;
  createdAtMillis: number | null;
  nationalIdMatches: boolean;
  /**
   * False when the profile was found via national-id lookup and the stored
   * phone does not match the login phone (global block only, not sign-in).
   */
  phoneMatchesLogin?: boolean;
  /** Normalized phone. Copied into the custom token so rules can scope phone queries. */
  phone?: string;
  /** Firestore path of the delegate document, used to mirror the bound device. */
  path?: string;
  /** Legacy client-written binding. Used only when deviceBindings/{uid} is absent. */
  boundDeviceId?: string;
  boundDeviceModel?: string;
  fullName?: string;
  /** TAS-367: shown to a delegate locked on a new device (who to call). */
  supervisorName?: string;
  supervisorPhone?: string;
  /** False for a ghost doc (no name, national ID or phone). Missing = true. */
  hasIdentity?: boolean;
  /**
   * TAS-807 (Grok note 1): the doc carries requireReLogin == true (a forced
   * sign-out). delegateLoginV2 clears the flag only on these docs.
   */
  requireReLogin?: boolean;
}

/**
 * TAS-450: why a delegate cannot sign in. Sent as `details.inactiveReason`
 * next to `reason: "account_inactive"` (kept for older app builds).
 * Highest priority first.
 */
export const INACTIVE_REASON_PRIORITY = [
  "admin_suspend",
  "subscription_expired",
  "billing_cycle_reset",
  "rejected",
  "pending_review",
  "other",
] as const;

export type InactiveReason = typeof INACTIVE_REASON_PRIORITY[number];

/**
 * One profile's reason. Holds first, then the legacy statusReason: the app
 * picks its message the same way (heldDelegateMessage), so both agree even
 * when a shadow hold and statusReason differ.
 */
export function inactiveReasonForCandidate(candidate: DelegateCandidate): InactiveReason {
  const status = canonicalStatus(candidate.status);
  if (status === "suspended") {
    const fromHolds = statusReasonFromHolds(parseHolds(candidate.holds));
    const key = fromHolds ??
      statusReasonFromHolds(inferHoldsFromStatusReason(status, candidate.statusReason, "", ""));
    if (key && (INACTIVE_REASON_PRIORITY as readonly string[]).includes(key)) {
      return key as InactiveReason;
    }
    return "admin_suspend";
  }
  if (status === "rejected") return "rejected";
  if (status === "pending") return "pending_review";
  return "other";
}

/** The most important reason among the profiles that block sign-in. */
export function pickInactiveReason(candidates: DelegateCandidate[]): InactiveReason {
  let best = INACTIVE_REASON_PRIORITY.length - 1;
  for (const candidate of candidates) {
    const rank = INACTIVE_REASON_PRIORITY.indexOf(inactiveReasonForCandidate(candidate));
    if (rank >= 0 && rank < best) best = rank;
  }
  return INACTIVE_REASON_PRIORITY[best];
}

export type CandidateDecision =
  | { outcome: "ok"; primary: DelegateCandidate; ids: string[] }
  | { outcome: "not_found" }
  /**
   * TAS-682: the login phone belongs to a live, real profile, but no
   * profile on that phone has the national ID that was typed.
   */
  | { outcome: "wrong_national_id" }
  /**
   * TAS-682: the national ID belongs to a live, active profile on another
   * phone, and no profile on the login phone may sign in.
   */
  | { outcome: "wrong_phone" }
  | { outcome: "inactive"; idReview?: boolean; inactiveReason: InactiveReason }
  /** Only ghost docs matched: the profile no longer exists. */
  | { outcome: "profile_missing" }
  /** Every real match has a deleted status. */
  | { outcome: "deleted" };

function swapDigits(value: string): string {
  let normalized = value;
  for (let i = 0; i < ENGLISH_DIGITS.length; i++) {
    normalized = normalized.split(ARABIC_DIGITS[i]).join(ENGLISH_DIGITS[i]);
    normalized = normalized.split(PERSIAN_DIGITS[i]).join(ENGLISH_DIGITS[i]);
  }
  return normalized;
}

/** Same shape as the Flutter login normalizer, plus Persian digits. */
export function normalizePhone(phone: string): string {
  let normalized = swapDigits(phone.trim()).replace(/[^\d+]/g, "");

  if (normalized.startsWith("+20")) {
    normalized = "0" + normalized.substring(3);
  } else if (normalized.startsWith("+2")) {
    normalized = normalized.substring(2);
  } else if (normalized.startsWith("0020")) {
    normalized = "0" + normalized.substring(4);
  } else if (normalized.startsWith("002")) {
    normalized = normalized.substring(3);
  }

  if (normalized.length === 10 && /^1[0125]/.test(normalized)) {
    normalized = "0" + normalized;
  }

  // TAS-112 (user decision 2026-11-24): UAE mobiles are stored as
  // 05xxxxxxxx (trunk 0, like the Egyptian 01xxxxxxxxx form).
  if (normalized.startsWith("+971")) {
    normalized = "0" + normalized.substring(4);
  } else if (normalized.startsWith("00971")) {
    normalized = "0" + normalized.substring(5);
  } else if (normalized.startsWith("971") && normalized.length === 12) {
    normalized = "0" + normalized.substring(3);
  } else if (normalized.length === 9 && normalized.startsWith("5")) {
    normalized = "0" + normalized;
  }

  return normalized;
}

/** Egyptian 01[0125]xxxxxxxx or UAE 05xxxxxxxx, after normalizePhone. */
export function isEgyptianMobile(normalized: string): boolean {
  return /^01[0125]\d{8}$/.test(normalized);
}

export function isUaeMobile(normalized: string): boolean {
  return /^05\d{8}$/.test(normalized);
}

/** normalizePhone output to E.164, or "" for anything else. */
export function phoneToE164(normalized: string): string {
  if (isEgyptianMobile(normalized)) return "+20" + normalized.substring(1);
  if (isUaeMobile(normalized)) return "+971" + normalized.substring(1);
  return "";
}

/** Lookup variants so existing docs do not need a phone-format backfill. */
export function phoneQueryVariants(normalizedPhone: string): string[] {
  const variants = new Set<string>();
  if (!normalizedPhone) return [];
  variants.add(normalizedPhone);
  if (normalizedPhone.startsWith("0") && normalizedPhone.length === 11) {
    const withoutZero = normalizedPhone.substring(1);
    variants.add(withoutZero);
    variants.add("20" + withoutZero);
    variants.add("+20" + withoutZero);
    variants.add("0020" + withoutZero);
    variants.add("+2" + normalizedPhone);
    variants.add("002" + normalizedPhone);
  }
  if (/^05\d{8}$/.test(normalizedPhone)) {
    const rest = normalizedPhone.substring(1);
    variants.add(rest);
    variants.add("971" + rest);
    variants.add("+971" + rest);
    variants.add("00971" + rest);
  }
  return Array.from(variants);
}

export function normalizeNationalId(value: string): string {
  return swapDigits(value.trim()).replace(/[\s-]/g, "");
}

export function validateLoginInput(
  phoneRaw: unknown,
  nationalIdRaw: unknown,
): { ok: true; phone: string; nationalId: string } | { ok: false; reason: string } {
  if (typeof phoneRaw !== "string" || phoneRaw.trim() === "") {
    return { ok: false, reason: "missing_phone" };
  }
  if (phoneRaw.length > 32) {
    return { ok: false, reason: "invalid_phone" };
  }
  const phone = normalizePhone(phoneRaw);
  if (!/^\d{10,15}$/.test(phone)) {
    return { ok: false, reason: "invalid_phone" };
  }

  if (typeof nationalIdRaw !== "string" || nationalIdRaw.trim() === "") {
    return { ok: false, reason: "missing_national_id" };
  }
  if (nationalIdRaw.length > 32) {
    return { ok: false, reason: "invalid_national_id" };
  }
  const nationalId = normalizeNationalId(nationalIdRaw);
  if (nationalId.length < 6 || nationalId.length > 20) {
    return { ok: false, reason: "invalid_national_id" };
  }

  return { ok: true, phone, nationalId };
}

export function isLoginDenied(status: unknown): boolean {
  if (status == null) return false;
  const value = String(status).trim().toLowerCase();
  if (!value) return false;
  return DENIED_STATUSES.has(value);
}

/** Enforced suspend in any company blocks sign-in everywhere (not shadow holds alone). */
export function isGlobalLoginBlockedProfile(candidate: DelegateCandidate): boolean {
  return String(candidate.status ?? "").trim().toLowerCase() === "suspended";
}

/**
 * TAS-373 / TAS-772: pending because a supervisor replaced the ID card. A
 * pending profile without this reason (a new registration) is not one.
 */
export function isIdUnderReviewProfile(candidate: DelegateCandidate): boolean {
  return String(candidate.status ?? "").trim().toLowerCase() === "pending" &&
    candidate.statusReason === "supervisor_id_reupload";
}

export const DELEGATE_LOGIN_LOOKUP_PAGE_SIZE = 200;
export const DELEGATE_LOGIN_IN_QUERY_MAX = 10;

export function chunkQueryValues(values: string[], maxSize = DELEGATE_LOGIN_IN_QUERY_MAX): string[][] {
  const unique = Array.from(new Set(values.filter((value) => value)));
  if (unique.length === 0) return [];
  const chunks: string[][] = [];
  for (let index = 0; index < unique.length; index += maxSize) {
    chunks.push(unique.slice(index, index + maxSize));
  }
  return chunks;
}

export function nationalIdsMatch(stored: string, provided: string): boolean {
  const left = Buffer.from(normalizeNationalId(stored), "utf8");
  const right = Buffer.from(normalizeNationalId(provided), "utf8");
  if (left.length === 0 || right.length === 0) return false;
  if (left.length !== right.length) {
    crypto.timingSafeEqual(left, left);
    return false;
  }
  return crypto.timingSafeEqual(left, right);
}

export function extractNationalId(data: Record<string, unknown>): string {
  for (const key of NATIONAL_ID_FIELDS) {
    const value = data[key];
    if (typeof value === "string" && value.trim()) return value;
    if (typeof value === "number" && Number.isFinite(value)) return String(value);
  }
  return "";
}

export function extractPhone(data: Record<string, unknown>): string {
  for (const key of PHONE_FIELDS) {
    const value = data[key];
    if (typeof value === "string" && value.trim()) return value;
    if (typeof value === "number" && Number.isFinite(value)) return String(value);
  }
  return "";
}

export function readString(data: Record<string, unknown>, keys: string[]): string {
  for (const key of keys) {
    const value = data[key];
    if (typeof value === "string" && value.trim()) return value.trim();
  }
  return "";
}

export function createdAtMillis(value: unknown): number | null {
  if (value == null) return null;
  if (typeof value === "number" && Number.isFinite(value)) return value;
  if (typeof value === "string") {
    const parsed = Date.parse(value);
    return Number.isNaN(parsed) ? null : parsed;
  }
  if (typeof value === "object" && value !== null && "toMillis" in value) {
    const toMillis = (value as { toMillis?: unknown }).toMillis;
    if (typeof toMillis === "function") {
      const millis = (toMillis as () => number).call(value);
      return typeof millis === "number" && Number.isFinite(millis) ? millis : null;
    }
  }
  return null;
}

export function idsFromDelegatePath(path: string): { orgId: string; companyId: string } {
  const parts = path.split("/");
  const orgId = parts.length >= 2 && parts[0] === "organizations" ? parts[1] : "";
  const companyId = parts.length >= 4 && parts[2] === "companies" ? parts[3] : "";
  return { orgId, companyId };
}

/**
 * Auth uid is the primary delegate document id so a later rules phase can
 * compare request.auth.uid to that document. Ids longer than Firebase Auth's
 * 128-character limit are replaced with a stable hash of the same id.
 */
export function stableDelegateAuthUid(delegateDocId: string): string {
  if (delegateDocId.length > 0 && delegateDocId.length <= 128) {
    return delegateDocId;
  }
  return crypto.createHash("sha256").update(delegateDocId).digest("hex");
}

/** TAS-541: the only uid scheme a build can ask for besides the legacy one. */
export const DLG_UID_SCHEME = "dlg";

/** The uid scheme the login request asked for: "dlg", or "" (legacy builds). */
export function requestedUidScheme(raw: unknown): string {
  return typeof raw === "string" && raw.trim().toLowerCase() === DLG_UID_SCHEME ? DLG_UID_SCHEME : "";
}

/**
 * TAS-541: Auth uid for a delegate doc. A build that sends uidScheme "dlg"
 * gets "dlg_" + sha256(doc id) (68 chars, never equal to a doc or staff uid).
 * Older builds compare the Auth uid to the delegate doc id
 * (v1.14.2 universal_app_header / profile_screen), so they keep
 * stableDelegateAuthUid (uid == doc id).
 */
export function delegateAuthUid(delegateDocId: string, scheme: string): string {
  if (scheme === DLG_UID_SCHEME) {
    return `dlg_${crypto.createHash("sha256").update(delegateDocId).digest("hex")}`;
  }
  return stableDelegateAuthUid(delegateDocId);
}

/** Every Auth uid a delegate doc id may have signed in with (legacy, then dlg). */
export function delegateAuthUids(delegateDocId: string): string[] {
  return [stableDelegateAuthUid(delegateDocId), delegateAuthUid(delegateDocId, DLG_UID_SCHEME)];
}

/**
 * TAS-541 (Grok note 3): another delegate doc with the same id belongs to the
 * same person only when its national ID matches the login's, or (when it has
 * no national ID) its phone does. A company can create a nested doc with any
 * id, so a doc carrying someone else's id with another identity must not let
 * the login take that id's claims.
 */
export function isSamePersonDoc(
  data: Record<string, unknown>,
  login: {phone: string; nationalId: string},
): boolean {
  const storedId = extractNationalId(data);
  if (storedId) return nationalIdsMatch(storedId, login.nationalId);
  const storedPhone = normalizePhone(extractPhone(data));
  return storedPhone !== "" && storedPhone === login.phone;
}

/**
 * TAS-501: are two delegate docs the same person? The national ID when both
 * have one; else the normalized phone when both have one; else there is
 * nothing to compare ("no_data", callers treat it as a collision: fail closed).
 */
export function sameDelegateIdentity(
  a: Record<string, unknown>,
  b: Record<string, unknown>,
): "same" | "different" | "no_data" {
  const na = extractNationalId(a);
  const nb = extractNationalId(b);
  if (na && nb) return nationalIdsMatch(na, nb) ? "same" : "different";
  const pa = normalizePhone(extractPhone(a));
  const pb = normalizePhone(extractPhone(b));
  if (pa && pb) return pa === pb ? "same" : "different";
  return "no_data";
}

/**
 * The ids to drop from a login decision: ids that another live delegate doc
 * (same doc id, different path) holds for a different person.
 */
export function collidingDelegateIds(
  ids: string[],
  others: Array<{id: string; path: string; data: Record<string, unknown>}>,
  ownPaths: Set<string>,
  login: {phone: string; nationalId: string},
): string[] {
  const out = new Set<string>();
  for (const o of others) {
    if (ids.indexOf(o.id) === -1 || ownPaths.has(o.path)) continue;
    if (isDeletedDelegateStatus(o.data.status)) continue;
    if (!isSamePersonDoc(o.data, login)) out.add(o.id);
  }
  return Array.from(out);
}

export function selectPrimaryDelegate(candidates: DelegateCandidate[]): DelegateCandidate {
  const ordered = candidates.slice();
  ordered.sort((a, b) => {
    const aDenied = isLoginDenied(a.status) ? 1 : 0;
    const bDenied = isLoginDenied(b.status) ? 1 : 0;
    if (aDenied !== bDenied) return aDenied - bDenied;
    const aTime = a.createdAtMillis ?? Number.MAX_SAFE_INTEGER;
    const bTime = b.createdAtMillis ?? Number.MAX_SAFE_INTEGER;
    if (aTime !== bTime) return aTime - bTime;
    if (a.id < b.id) return -1;
    if (a.id > b.id) return 1;
    return 0;
  });
  return ordered[0];
}

/**
 * The sign-in decision (TAS-682 table, first row that applies wins):
 * 1. no candidate: not_found.
 * 2. no profile has both the national ID and the login phone, and the login
 *    phone belongs to a live, real profile: wrong_national_id (the phone
 *    wins, so another profile's national ID is not revealed).
 * 3. the phone is only on deleted / ghost profiles, no national ID match:
 *    not_found.
 * 4. national ID only on ghosts: profile_missing.
 * 5. national ID on a suspended profile: inactive (no reason when on
 *    another phone).
 * 6. national ID only on deleted profiles: deleted.
 * 6b. TAS-772: any live profile pending with supervisor_id_reupload:
 *    inactive, idReview only when that profile is on the login phone
 *    (another active profile does not let the delegate in). Applies only
 *    when some live profile is on the login phone; otherwise rows 7-8.
 * 7. national ID on a live, active profile on another phone, and no profile
 *    on the login phone may sign in: wrong_phone.
 * 8. national ID only on pending / rejected profiles on another phone:
 *    inactive, reason "other".
 * 9. the rest (inactive on the login phone, ok) as before.
 */
export function evaluateCandidates(candidates: DelegateCandidate[]): CandidateDecision {
  if (candidates.length === 0) return { outcome: "not_found" };
  const onLoginPhone = (candidate: DelegateCandidate) => candidate.phoneMatchesLogin !== false;
  const bothMatch = candidates.some(
    (candidate) => candidate.nationalIdMatches && onLoginPhone(candidate),
  );
  if (!bothMatch && candidates.some((candidate) =>
    onLoginPhone(candidate) &&
    candidate.hasIdentity !== false &&
    !isDeletedDelegateStatus(candidate.status))) {
    return { outcome: "wrong_national_id" };
  }
  const matched = candidates.filter((candidate) => candidate.nationalIdMatches);
  if (matched.length === 0) return { outcome: "not_found" };
  // A ghost doc (device fields only, re-created by an old app after the
  // delegate was deleted) is never a sign-in profile.
  const real = matched.filter((candidate) => candidate.hasIdentity !== false);
  if (real.length === 0) return { outcome: "profile_missing" };
  const globalBlocks = real.filter((candidate) => isGlobalLoginBlockedProfile(candidate));
  if (globalBlocks.length > 0) {
    // A suspended profile on another phone blocks sign-in but gives no
    // reason: holding the national ID alone must not reveal why (review).
    const samePhone = globalBlocks.filter((candidate) => candidate.phoneMatchesLogin !== false);
    return { outcome: "inactive", inactiveReason: pickInactiveReason(samePhone) };
  }
  const live = real.filter((candidate) => !isDeletedDelegateStatus(candidate.status));
  if (live.length === 0) return { outcome: "deleted" };
  // TAS-772: a supervisor replaced the ID card on one profile (TAS-373), and
  // the card is one per person, so every profile waits for the admin review,
  // even an active autoLink copy in another chain. Checked before `allowed`
  // (like globalBlocks), or an active copy would let the delegate in.
  // When no live profile is on the login phone, nothing could sign in
  // anyway: the TAS-682 rows below answer (wrong_phone, counted against the
  // national ID rate limit) without revealing the review.
  const idReviews = live.filter((candidate) => isIdUnderReviewProfile(candidate));
  if (idReviews.length > 0 && live.some(onLoginPhone)) {
    const samePhone = idReviews.filter(onLoginPhone);
    if (samePhone.length > 0) {
      return { outcome: "inactive", idReview: true, inactiveReason: pickInactiveReason(samePhone) };
    }
    // Found by national ID on another phone: no review notice (like
    // globalBlocks); only a denied profile on the login phone gives a reason.
    return {
      outcome: "inactive",
      inactiveReason: pickInactiveReason(
        live.filter((candidate) => onLoginPhone(candidate) && isLoginDenied(candidate.status)),
      ),
    };
  }
  const allowed = live.filter(
    (candidate) => candidate.phoneMatchesLogin !== false && !isLoginDenied(candidate.status),
  );
  if (allowed.length === 0) {
    // TAS-682: the national ID is right but this phone is not the one an
    // active profile is registered on (the user decision: say so). When a
    // profile on this phone has the national ID too (pending, rejected, ID
    // under review), the phone is right: its own reason below explains it.
    if (
      !live.some(onLoginPhone) &&
      live.some((candidate) => !isLoginDenied(candidate.status))
    ) {
      return { outcome: "wrong_phone" };
    }
    // Only profiles on the login phone explain the refusal; a profile found
    // by national ID on another phone gives no reason ("other"). (An ID
    // under review, TAS-373, was answered above.)
    const denied = live.filter(
      (candidate) => candidate.phoneMatchesLogin !== false && isLoginDenied(candidate.status),
    );
    return { outcome: "inactive", inactiveReason: pickInactiveReason(denied) };
  }
  const primary = selectPrimaryDelegate(allowed);
  const ids = allowed.map((candidate) => candidate.id).sort();
  return { outcome: "ok", primary, ids };
}

/**
 * TAS-833: a refusal that tells the state of a national ID (profile_missing,
 * deleted, inactive) while the typed phone is on no profile with that
 * national ID. Someone holding only the national ID could learn its state by
 * changing the phone each time, so these count on the national ID lock too.
 * When a profile has both, it is the owner: the lock never touches it.
 */
export function isNationalIdOnlyAttempt(candidates: DelegateCandidate[]): boolean {
  return !candidates.some((candidate) => candidate.nationalIdMatches && candidate.phoneMatchesLogin !== false);
}

export function buildCustomClaims(
  primary: DelegateCandidate,
  ids: string[],
  deviceId?: string,
): Record<string, unknown> {
  const claims: Record<string, unknown> = {
    role: "delegate",
    delegateId: primary.id,
    delegateIds: ids,
  };
  if (primary.companyId) claims.companyId = primary.companyId;
  if (primary.orgId) claims.orgId = primary.orgId;
  if (primary.phone) {
    const phones = phoneQueryVariants(normalizePhone(primary.phone));
    if (phones.length > 0) claims.phones = phones;
  }
  if (deviceId) claims.deviceId = deviceId;
  return claims;
}

/**
 * Claims for every authorized profile. companyIds/orgIds are included only
 * when the delegate belongs to more than one company or organization.
 */
export function buildCustomClaimsForProfiles(
  profiles: DelegateCandidate[],
  primary: DelegateCandidate,
  ids: string[],
  deviceId?: string,
): Record<string, unknown> {
  const claims = buildCustomClaims(primary, ids, deviceId);
  const companyIds = Array.from(
    new Set(profiles.map((profile) => profile.companyId).filter((value) => value)),
  );
  const orgIds = Array.from(
    new Set(profiles.map((profile) => profile.orgId).filter((value) => value)),
  );
  if (companyIds.length > 1) claims.companyIds = companyIds;
  else delete claims.companyIds;
  if (orgIds.length > 1) claims.orgIds = orgIds;
  else delete claims.orgIds;
  return claims;
}

/** Firestore doc that turns server-side OTP enforcement on. Default off. */
export const OTP_ENFORCEMENT_DOC = "config/delegate_auth";
export const OTP_ENFORCEMENT_FIELD = "otpEnforcementEnabled";

/** True only for an explicit boolean true. Missing/invalid => false. */
export function parseOtpEnforcementEnabled(data: unknown): boolean {
  if (!data || typeof data !== "object") return false;
  const value = (data as Record<string, unknown>)[OTP_ENFORCEMENT_FIELD];
  return value === true;
}

/**
 * When enforcement is on, the login token carries otp_required=true and
 * otp_verified=false. Rules ignore otp_verified unless otp_required is true,
 * so existing tokens and enforcement-off logins keep working.
 */
export function applyOtpEnforcementClaims(
  claims: Record<string, unknown>,
  enforcementEnabled: boolean,
): Record<string, unknown> {
  const next = { ...claims };
  if (enforcementEnabled) {
    next.otp_required = true;
    next.otp_verified = false;
  } else {
    delete next.otp_required;
    delete next.otp_verified;
  }
  return next;
}

/** Auth phoneNumber is E.164; delegate claims.phones use local/intl variants. */
export function phoneMatchesDelegateClaims(
  authPhoneE164: string,
  claimPhones: unknown,
): boolean {
  if (typeof authPhoneE164 !== "string" || !authPhoneE164.trim()) return false;
  if (!Array.isArray(claimPhones) || claimPhones.length === 0) return false;
  const authNormalized = normalizePhone(authPhoneE164);
  if (!authNormalized) return false;
  const authVariants = new Set(phoneQueryVariants(authNormalized));
  authVariants.add(authPhoneE164.trim());
  for (const raw of claimPhones) {
    if (typeof raw !== "string" || !raw.trim()) continue;
    const stored = normalizePhone(raw);
    if (stored && (authVariants.has(stored) || authVariants.has(raw.trim()))) {
      return true;
    }
    for (const variant of phoneQueryVariants(stored)) {
      if (authVariants.has(variant)) return true;
    }
  }
  return false;
}

/**
 * Pure decision for confirmDelegateOtp. Caller supplies Auth user phone and
 * existing custom claims. Does not talk to Admin SDK.
 */
export type ConfirmDelegateOtpDecision =
  | { ok: true; nextClaims: Record<string, unknown> }
  | { ok: false; reason: "not_signed_in" | "not_delegate" | "phone_not_linked" | "phone_mismatch" };

export function decideConfirmDelegateOtp(input: {
  authPhone: string | null | undefined;
  claims: Record<string, unknown> | null | undefined;
}): ConfirmDelegateOtpDecision {
  const claims = input.claims && typeof input.claims === "object" ? { ...input.claims } : {};
  if (claims.role !== "delegate") {
    return { ok: false, reason: "not_delegate" };
  }
  const authPhone = typeof input.authPhone === "string" ? input.authPhone.trim() : "";
  if (!authPhone) {
    return { ok: false, reason: "phone_not_linked" };
  }
  if (!phoneMatchesDelegateClaims(authPhone, claims.phones)) {
    return { ok: false, reason: "phone_mismatch" };
  }
  claims.otp_verified = true;
  return { ok: true, nextClaims: claims };
}

export function lockStatus(
  state: RateLimitState | null,
  now: number,
): { locked: boolean; retryAfterSeconds: number } {
  if (!state || !state.lockedUntilMs || state.lockedUntilMs <= now) {
    return { locked: false, retryAfterSeconds: 0 };
  }
  return {
    locked: true,
    retryAfterSeconds: Math.max(1, Math.ceil((state.lockedUntilMs - now) / 1000)),
  };
}

export function recordFailedAttempt(
  state: RateLimitState | null,
  now: number,
): RateLimitState & { locked: boolean; retryAfterSeconds: number } {
  const current = lockStatus(state, now);
  if (current.locked && state) {
    return {
      failCount: state.failCount,
      windowStartMs: state.windowStartMs,
      lockedUntilMs: state.lockedUntilMs,
      locked: true,
      retryAfterSeconds: current.retryAfterSeconds,
    };
  }

  const inWindow = state != null && now - state.windowStartMs <= RATE_LIMIT_WINDOW_MS;
  const failCount = (inWindow && state ? state.failCount : 0) + 1;
  const locked = failCount >= RATE_LIMIT_MAX_FAILURES;
  return {
    failCount: locked ? 0 : failCount,
    windowStartMs: inWindow && state ? state.windowStartMs : now,
    lockedUntilMs: locked ? now + RATE_LIMIT_LOCK_MS : 0,
    locked,
    retryAfterSeconds: locked ? Math.ceil(RATE_LIMIT_LOCK_MS / 1000) : 0,
  };
}

export function clearedRateLimit(now: number): RateLimitState {
  return { failCount: 0, windowStartMs: now, lockedUntilMs: 0 };
}

export function rateLimitDocId(normalizedPhone: string): string {
  return crypto.createHash("sha256").update(normalizedPhone).digest("hex");
}

/**
 * TAS-682: the second counter, on the national ID. Built from the
 * normalized value, so Arabic digits or spaces count on the same doc. It
 * only hides wrong_phone / wrong_national_id / not_found after 5 failures
 * (rate_limited instead); it never blocks a login where both match, and it
 * does not stop guessing the phone of a known national ID (a right guess
 * still signs in). The real guard for that is the IP window until TAS-573.
 */
export function nationalIdRateLimitDocId(nationalId: string): string {
  return rateLimitDocId("nid:" + normalizeNationalId(nationalId));
}

/**
 * TAS-682: the error details for a credential failure. Never any profile
 * or supervisor data: only the reason, and which field when known. The
 * reason stays bad_credentials so older builds show the generic message.
 */
export function badCredentialsDetails(
  outcome: "wrong_phone" | "wrong_national_id" | "not_found",
): { reason: "bad_credentials"; field?: "phone" | "national_id" } {
  if (outcome === "wrong_phone") return { reason: "bad_credentials", field: "phone" };
  if (outcome === "wrong_national_id") return { reason: "bad_credentials", field: "national_id" };
  return { reason: "bad_credentials" };
}

export type DeviceBindingAction =
  | { action: "bind"; deviceId: string; consumeRequestId: string | null }
  | { action: "allow"; deviceId: string }
  | { action: "mismatch"; boundDeviceId: string; pendingRequestId: string | null };

/**
 * Server-side device decision.
 *
 * An empty stored id is a legacy delegate with no binding: the first V2
 * login binds the calling device. A stored id comes from deviceBindings/{uid}
 * when that doc exists, otherwise from the delegate's boundDeviceId.
 * An approved, not-yet-consumed device_unbind_requests doc lets the next
 * login rebind. The device that is already bound does not consume it.
 */
/** TAS-261: prefix of the new Android id (Settings.Secure.ANDROID_ID). */
export const ANDROID_ID_PREFIX = "aid_";

/** TAS-409: prefix of the iOS id kept in the Keychain (`ikc_` + first IDFV). */
export const IOS_KEYCHAIN_PREFIX = "ikc_";

/** An iOS identifierForVendor: a plain UUID with no prefix. */
const IDFV_PATTERN = /^[0-9A-F]{8}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{4}-[0-9A-F]{12}$/i;

export function isIdfv(id: string): boolean {
  return IDFV_PATTERN.test(id);
}

export function decideDeviceBinding(input: {
  storedDeviceId: string;
  requestedDeviceId: string;
  approvedRequestId: string | null;
  pendingRequestId: string | null;
  /** TAS-261: the app's old Android Build.ID (TAS-409: or the iOS IDFV), sent next to the new id. */
  legacyDeviceId?: string;
  /**
   * TAS-520: an approved request exists for another device. With nothing
   * bound, that device counts as the bound one, so this device gets a
   * mismatch instead of taking the binding.
   */
  otherApprovedDeviceId?: string;
}): DeviceBindingAction {
  const stored = input.storedDeviceId.trim();
  const requested = input.requestedDeviceId.trim();
  const legacy = (input.legacyDeviceId || "").trim();
  // TAS-261: an old binding holds Build.ID (not unique per phone). When the
  // app proves it is that device (same Build.ID) and now sends the unique
  // ANDROID_ID, move the binding to the new id once. A binding that already
  // holds an ANDROID_ID is never moved this way.
  if (stored && stored !== requested && legacy && stored === legacy &&
      !stored.startsWith(ANDROID_ID_PREFIX) && requested.startsWith(ANDROID_ID_PREFIX)) {
    return {action: "bind", deviceId: requested, consumeRequestId: null};
  }
  // TAS-409: an iOS binding on the IDFV moves once to the Keychain id. Only a
  // plain IDFV moves (never aid_, ikc_, uuid_ or a Build.ID), and only when the
  // app proves it is that install: the same IDFV as legacy, or an ikc_ id made
  // from the bound IDFV (made on an earlier install of the same phone).
  if (stored && stored !== requested && isIdfv(stored) &&
      requested.startsWith(IOS_KEYCHAIN_PREFIX) &&
      (stored === legacy || requested === IOS_KEYCHAIN_PREFIX + stored)) {
    return {action: "bind", deviceId: requested, consumeRequestId: null};
  }
  // TAS-409: an old build (or a Keychain error) on the same install sends the
  // IDFV the bound ikc_ id was made from. Allow it and keep the ikc_ binding.
  if (stored.startsWith(IOS_KEYCHAIN_PREFIX) && isIdfv(requested) &&
      stored === IOS_KEYCHAIN_PREFIX + requested) {
    return {action: "allow", deviceId: stored};
  }
  if (!stored) {
    const otherApproved = (input.otherApprovedDeviceId || "").trim();
    // TAS-520: approveUnbindRequest clears boundDeviceId, so a delegate with
    // no deviceBindings doc has nothing stored right after an approval. Only
    // the approved device (or any device after an admin reset) binds then.
    if (!input.approvedRequestId && otherApproved && otherApproved !== requested) {
      return {
        action: "mismatch",
        boundDeviceId: otherApproved,
        pendingRequestId: input.pendingRequestId,
      };
    }
    return {
      action: "bind",
      deviceId: requested,
      consumeRequestId: input.approvedRequestId,
    };
  }
  if (stored === requested) {
    return { action: "allow", deviceId: stored };
  }
  if (input.approvedRequestId) {
    return {
      action: "bind",
      deviceId: requested,
      consumeRequestId: input.approvedRequestId,
    };
  }
  return {
    action: "mismatch",
    boundDeviceId: stored,
    pendingRequestId: input.pendingRequestId,
  };
}

/** Stable per install. Required so a missing client cannot skip the check. */
export function validateDeviceId(
  raw: unknown,
): { ok: true; deviceId: string } | { ok: false; reason: "missing_device" | "invalid_device" } {
  if (typeof raw !== "string" || raw.trim() === "") {
    return { ok: false, reason: "missing_device" };
  }
  const deviceId = raw.trim();
  if (deviceId.length < 4 || deviceId.length > 128 || /[\u0000-\u001f]/.test(deviceId)) {
    return { ok: false, reason: "invalid_device" };
  }
  return { ok: true, deviceId };
}

export function optionalDeviceLabel(raw: unknown): string {
  if (typeof raw !== "string") return "";
  return raw.trim().slice(0, 80);
}

/**
 * TAS-22 (hotfix live on prod since 2026-11-20): a delegate login must never
 * mint a token for, or overwrite the claims of, a staff account whose uid was
 * planted as a delegate doc id. Staff = a custom-claim role other than
 * delegate, a password provider without the delegate claim, or a users doc
 * role other than delegate / empty.
 */
export function isStaffAccountRecord(input: {
  claimRole: unknown;
  hasPassword: boolean;
  userDocRole: unknown;
}): boolean {
  const claim = typeof input.claimRole === "string" ? input.claimRole : undefined;
  if (claim !== undefined && claim !== "delegate") return true;
  if (input.hasPassword && claim !== "delegate") return true;
  const role = String(input.userDocRole ?? "").trim().toLowerCase();
  return role !== "" && role !== "delegate";
}


/**
 * TAS-367: what a delegate refused on a new device may see. Sent only after
 * the phone and the national ID matched, so nothing leaks to strangers.
 */
export function deviceMismatchDetails(
  primary: { supervisorName?: string; supervisorPhone?: string },
  requestCreatedAtMs: number | null,
): Record<string, unknown> {
  const out: Record<string, unknown> = { reason: "device_mismatch", requestStatus: "pending" };
  const name = String(primary.supervisorName || "").trim();
  const phone = String(primary.supervisorPhone || "").trim();
  if (name) out.supervisorName = name;
  if (phone) out.supervisorPhone = phone;
  if (requestCreatedAtMs != null) out.requestCreatedAtMs = requestCreatedAtMs;
  return out;
}

/**
 * gRPC status names, by number, for the Firestore errors a login lookup can
 * hit. The Admin SDK puts the number in error.code; the client SDKs put the
 * kebab-case name. Both map to the same name here.
 */
const QUERY_ERROR_CODES: Record<number, string> = {
  1: "cancelled",
  2: "unknown",
  3: "invalid-argument",
  4: "deadline-exceeded",
  5: "not-found",
  7: "permission-denied",
  8: "resource-exhausted",
  9: "failed-precondition",
  10: "aborted",
  13: "internal",
  14: "unavailable",
  16: "unauthenticated",
};

const QUERY_ERROR_REASONS: Record<string, string> = {
  "failed-precondition": "missing index or failed precondition",
  "permission-denied": "service account lacks permission",
  "resource-exhausted": "quota exceeded",
  "deadline-exceeded": "query timed out",
  "unavailable": "Firestore unavailable",
  "invalid-argument": "invalid query",
  "internal": "Firestore internal error",
  "aborted": "query aborted",
  "cancelled": "query cancelled",
  "unauthenticated": "credentials rejected",
  "not-found": "database or collection not found",
};

/**
 * TAS-466: what a failed lookup query writes to the log. Only the status code
 * and a fixed reason from the table above; error.message is never read,
 * because it can echo the phone or national ID being searched.
 */
export function describeQueryError(error: unknown): { code: string; reason: string } {
  const raw = error !== null && typeof error === "object" ?
    (error as { code?: unknown }).code :
    undefined;
  let code = "none";
  if (typeof raw === "number" && Number.isInteger(raw)) {
    code = QUERY_ERROR_CODES[raw] ?? `grpc-${raw}`;
  } else if (typeof raw === "string" && /^[a-z][a-z-]{0,39}$/.test(raw.trim().toLowerCase())) {
    code = raw.trim().toLowerCase();
  } else if (typeof raw === "string" && raw.trim()) {
    code = "unrecognized";
  }
  return { code, reason: QUERY_ERROR_REASONS[code] ?? "unexpected error" };
}

/**
 * TAS-486: thrown when one of the delegate lookup queries fails. Login must
 * stop here (fail closed) instead of deciding on a partial candidate list,
 * because a missing suspended profile in another company would let the
 * delegate in. It carries no phone or national ID.
 */
export class DelegateLookupFailedError extends Error {
  constructor(readonly field: string, readonly detail: { code: string; reason: string }) {
    super("delegate lookup failed");
    this.name = "DelegateLookupFailedError";
  }
}

export type DelegateLookupPageFetcher<T> = (
  field: string,
  value: string,
  startAfter: T | undefined,
) => Promise<T[]>;

/**
 * TAS-486: runs every lookup (field == value), page by page, one after the
 * other. Any failure, on the first page or a later one, is logged with
 * describeQueryError and rethrown as DelegateLookupFailedError; nothing found
 * before the failure is returned.
 */
export async function runDelegateLookups<T>(
  plan: Array<{ field: string; value: string }>,
  fetchPage: DelegateLookupPageFetcher<T>,
  pageSize: number = DELEGATE_LOGIN_LOOKUP_PAGE_SIZE,
  log: (...args: unknown[]) => void = console.error,
): Promise<T[]> {
  const out: T[] = [];
  for (const { field, value } of plan) {
    if (!value) continue;
    try {
      let last: T | undefined;
      for (;;) {
        const page = await fetchPage(field, value, last);
        out.push(...page);
        if (page.length < pageSize) break;
        last = page[page.length - 1];
      }
    } catch (error) {
      const detail = describeQueryError(error);
      // TAS-466: code + a fixed reason only, never error.message.
      log("delegateLoginV2 query failed", field, detail);
      throw new DelegateLookupFailedError(field, detail);
    }
  }
  return out;
}

/** TAS-486: the lookups delegateLoginV2 runs, in order. */
export function delegateLookupPlan(
  phoneVariants: string[],
  normalizedNationalId: string,
): Array<{ field: string; value: string }> {
  const phones = Array.from(new Set(phoneVariants.filter((entry) => entry)));
  return [
    ...phones.map((value) => ({ field: "phoneNumber", value })),
    ...phones.map((value) => ({ field: "phone", value })),
    ...["nationalityID", "nationalId", "nationalID", "nationalityId", "national_id", "idNumber"]
      .map((field) => ({ field, value: normalizedNationalId })),
  ];
}

/** TAS-507: an unbind request as delegateLoginV2 reads it. */
export interface UnbindRequestRef {
  id: string;
  status: string;
  createdAtMs: number | null;
  /** TAS-520: the device the request is for ("" for an admin reset). */
  requestedDeviceId: string;
  /** TAS-520: tells an admin reset apart from other requests. */
  reason: string;
}

/** TAS-520: the reason resetDelegateDeviceBinding writes (device_binding_service.dart). */
export const ADMIN_RESET_REASON = "فك الربط من الإدارة";

/**
 * TAS-507: the fixed id of the unbind request a login makes for (uid,
 * deviceId). Two logins from the same new phone land on the same doc, so a
 * duplicate pending request cannot be made, even when the open-request query
 * fails. A hash keeps any deviceId characters out of the doc id.
 */
export function loginUnbindRequestId(uid: string, deviceId: string): string {
  return "login_" + crypto.createHash("sha256").update(`${uid}\n${deviceId}`).digest("hex").slice(0, 40);
}

/**
 * TAS-520: an admin reset ("فك الربط من الإدارة") is the only approved
 * request that lets any device bind. Any other request with no device opens
 * nothing; the supervisor resets the binding instead.
 */
export function isAdminResetRequest(request: UnbindRequestRef): boolean {
  return request.requestedDeviceId.trim() === "" && request.reason.trim() === ADMIN_RESET_REASON;
}

/**
 * TAS-520: is this request for the device logging in? The same id, or an id
 * from an old build of the same phone under the moves decideDeviceBinding
 * allows: Build.ID to aid_ (TAS-261), IDFV to ikc_ (TAS-409).
 * TAS-546: and back, a request for ikc_X from the same install that now sends
 * only its IDFV X (old build or Keychain error), as decideDeviceBinding allows
 * for a binding on ikc_X. The binding then goes to X and moves to ikc_X once
 * on the next login that sends ikc_X with legacy X.
 */
export function unbindRequestIsForDevice(
  requestedDeviceId: string,
  deviceId: string,
  legacyDeviceId = "",
): boolean {
  const asked = requestedDeviceId.trim();
  const current = deviceId.trim();
  const legacy = legacyDeviceId.trim();
  if (!asked || !current) return false;
  if (asked === current) return true;
  if (legacy && asked === legacy && !asked.startsWith(ANDROID_ID_PREFIX) &&
      current.startsWith(ANDROID_ID_PREFIX)) {
    return true;
  }
  if (isIdfv(current) && asked === IOS_KEYCHAIN_PREFIX + current) return true;
  return isIdfv(asked) && current.startsWith(IOS_KEYCHAIN_PREFIX) &&
    (asked === legacy || current === IOS_KEYCHAIN_PREFIX + asked);
}

/**
 * TAS-507 / TAS-520: merge the open requests the query found (any id, old
 * random ids too) with the fixed-id doc read inside the binding transaction.
 * - approved: one this device may consume: approved for this device first,
 *   then an admin reset. An approved request for another device stays open.
 * - otherApprovedDeviceId: the device of an approved request this device may
 *   not take (used as the bound device when nothing is bound yet).
 * - pending: this device's own pending request; another device's pending
 *   request is never touched. TAS-547: a request with this exact device id
 *   first, then one from an old build of the same phone (the same rules as
 *   for approved, unbindRequestIsForDevice), so updating the app does not
 *   make a second request for the same phone. Build.ID is not unique
 *   (TAS-261): another phone of the same delegate with the same model and
 *   firmware takes over that old request and writes its own device id and
 *   model on it. Accepted: it is the same delegate, and the supervisor sees
 *   the new phone's details.
 * - reread: requests read again inside the binding transaction (TAS-547);
 *   they win over the query's copy like the fixed doc, and null means the doc
 *   is gone.
 * - supersededApprovedIds / supersededPendingIds (TAS-545): what a bind that
 *   consumes `approved` closes. Every other approved request (for a device or
 *   an admin reset with none), so no old approval stays open with no end, and
 *   every pending request of this device (the exact id or an old build of the
 *   same phone, as for `pending`), so the supervisor does not see a request
 *   for a phone that is bound already. Another device's pending request stays
 *   (TAS-520: approving it later is a new decision). Empty when nothing can be
 *   consumed.
 * - write: where a mismatch writes this device's pending request:
 *   "update" (its pending request exists), "create_fixed" (the fixed doc does
 *   not exist), or "create_random" (the fixed doc is closed: completed,
 *   rejected or cancelled. Keep its history and make a new doc so onCreate
 *   notifies).
 */
export function resolveUnbindRequests(input: {
  queried: UnbindRequestRef[];
  fixed: UnbindRequestRef | null;
  deviceId: string;
  legacyDeviceId?: string;
  reread?: Map<string, UnbindRequestRef | null>;
}): {
  approved: UnbindRequestRef | null;
  otherApprovedDeviceId: string;
  /** TAS-545: the request otherApprovedDeviceId comes from ("" if none). */
  otherApprovedRequestId: string;
  pending: UnbindRequestRef | null;
  supersededApprovedIds: string[];
  supersededPendingIds: string[];
  write: "update" | "create_fixed" | "create_random";
} {
  const fixed = input.fixed;
  // The fixed doc is read inside the binding transaction, so it is newer than
  // the same doc from the query: it wins, even when it is now closed.
  const byId = new Map<string, UnbindRequestRef>();
  const reread = input.reread || new Map<string, UnbindRequestRef | null>();
  for (const [id, r] of reread) {
    if (r) byId.set(id, r);
  }
  for (const r of [...(fixed ? [fixed] : []), ...input.queried]) {
    if (!byId.has(r.id) && !reread.has(r.id)) byId.set(r.id, r);
  }
  const open = [...byId.values()].filter((r) => r.status === "pending" || r.status === "approved");
  const forThisDevice = (r: UnbindRequestRef) =>
    unbindRequestIsForDevice(r.requestedDeviceId, input.deviceId, input.legacyDeviceId);
  const approvedAll = open.filter((r) => r.status === "approved");
  const approved = approvedAll.find(forThisDevice) || approvedAll.find(isAdminResetRequest) || null;
  const other = approved ? null : approvedAll.find((r) => r.requestedDeviceId.trim() !== "");
  const pendingAll = open.filter((r) => r.status === "pending");
  const pending = pendingAll.find((r) => r.requestedDeviceId.trim() === input.deviceId.trim()) ||
    pendingAll.find(forThisDevice) || null;
  const write = pending ? "update" : fixed ? "create_random" : "create_fixed";
  const supersededApprovedIds = approved
    ? approvedAll.filter((r) => r.id !== approved.id).map((r) => r.id)
    : [];
  const supersededPendingIds = approved
    ? pendingAll
      .filter((r) => r.requestedDeviceId.trim() === input.deviceId.trim() || forThisDevice(r))
      .map((r) => r.id)
    : [];
  return {
    approved,
    otherApprovedDeviceId: other ? other.requestedDeviceId.trim() : "",
    otherApprovedRequestId: other ? other.id : "",
    pending,
    supersededApprovedIds,
    supersededPendingIds,
    write,
  };
}

/**
 * TAS-547: resolveUnbindRequests, then read the chosen pending request again
 * inside the binding transaction before it is updated (the fixed doc is read
 * there already). A supervisor may approve or reject it between the query
 * and the transaction; a merge on the query's copy would turn it back to
 * pending and lose that decision. The fresh copy wins and the choice is made
 * again.
 * TAS-545: the same for every request the transaction may write: the approved
 * request it consumes and the superseded ones it cancels. Another login may
 * have cancelled or consumed them after this login's query (the query is not
 * read again when the transaction retries), so only the fresh copy counts.
 * The approved request for another device that would refuse this login
 * (otherApprovedDeviceId) is read again too.
 * Each round reads every id not read yet in one round trip (tx.getAll), until
 * every request in the answer is the fixed doc or one read in the transaction.
 * readRequests must be a transaction read, called before any write, and
 * answer in the order of the ids (null: the doc is gone).
 */
export async function resolveUnbindRequestsInTransaction(input: {
  queried: UnbindRequestRef[];
  fixed: UnbindRequestRef | null;
  fixedId: string;
  deviceId: string;
  legacyDeviceId?: string;
  readRequests: (ids: string[]) => Promise<Array<UnbindRequestRef | null>>;
}): Promise<ReturnType<typeof resolveUnbindRequests>> {
  const reread = new Map<string, UnbindRequestRef | null>();
  // The fixed doc was read in the transaction: when it is gone, the query's
  // copy of it is stale too.
  if (!input.fixed) reread.set(input.fixedId, null);
  const resolve = () => resolveUnbindRequests({
    queried: input.queried,
    fixed: input.fixed,
    deviceId: input.deviceId,
    legacyDeviceId: input.legacyDeviceId,
    reread,
  });
  let requests = resolve();
  // Each round reads at least one new id, so this ends after at most one read
  // per request.
  for (;;) {
    const ids = [
      ...(requests.approved ? [requests.approved.id] : []),
      ...(requests.pending ? [requests.pending.id] : []),
      // A closed approval for another device must not refuse this login.
      ...(requests.otherApprovedRequestId ? [requests.otherApprovedRequestId] : []),
      ...requests.supersededApprovedIds,
      ...requests.supersededPendingIds,
    ];
    const toRead = [...new Set(ids)].filter((id) => id !== input.fixedId && !reread.has(id));
    if (toRead.length === 0) return requests;
    const fresh = await input.readRequests(toRead);
    toRead.forEach((id, i) => reread.set(id, fresh[i] ?? null));
    requests = resolve();
  }
}

/**
 * TAS-674: Firebase refuses custom claims whose JSON is over 1000 bytes. A
 * delegate in many chains (39 on prod) overflowed it with orgIds/companyIds,
 * setCustomUserClaims failed, and the stored user kept no claims at all (not
 * even role), so every ID token after the first refresh had none. Keep a
 * margin under the limit.
 */
export const DELEGATE_CLAIMS_MAX_BYTES = 900;

/** Collection with the full chain list of a delegate (server-only). */
export const DELEGATE_MEMBERSHIPS_COLLECTION = "delegate_memberships";

/** Byte size Firebase checks: the JSON of the claims. */
export function claimsByteSize(claims: Record<string, unknown>): number {
  return Buffer.byteLength(JSON.stringify(claims), "utf8");
}

/**
 * Drops the optional lists until the claims fit: orgIds, then companyIds,
 * then delegateIds, then phones. role, delegateId, the primary orgId /
 * companyId, deviceId and the otp_* flags always stay. Rules fall back to
 * the delegate docs (organizations/{org}/companies/{co}/delegates/{id}) and
 * to delegate_memberships/{delegateId} for a chain the claims do not list.
 */
export function fitDelegateClaims(
  claims: Record<string, unknown>,
  maxBytes: number = DELEGATE_CLAIMS_MAX_BYTES,
): {claims: Record<string, unknown>; dropped: string[]; bytes: number} {
  const next = {...claims};
  const dropped: string[] = [];
  for (const key of ["orgIds", "companyIds", "delegateIds", "phones"]) {
    if (claimsByteSize(next) <= maxBytes) break;
    if (Object.prototype.hasOwnProperty.call(next, key)) {
      delete next[key];
      dropped.push(key);
    }
  }
  return {claims: next, dropped, bytes: claimsByteSize(next)};
}

/** delegate_memberships/{primaryId}: every chain / company / id of the login. */
export function buildDelegateMembership(
  profiles: DelegateCandidate[],
  ids: string[],
): {delegateIds: string[]; orgIds: string[]; companyIds: string[]} {
  const uniq = (values: string[]) =>
    Array.from(new Set(values.filter((value) => typeof value === "string" && value !== ""))).sort();
  return {
    delegateIds: uniq(ids),
    orgIds: uniq(profiles.map((profile) => profile.orgId)),
    companyIds: uniq(profiles.map((profile) => profile.companyId)),
  };
}

/**
 * The compact claims delegateLoginV2 stores and mints (and the backfill
 * writes): the claims of every profile, OTP flags, then fitted under the
 * limit.
 */
export function buildCompactDelegateClaims(
  profiles: DelegateCandidate[],
  primary: DelegateCandidate,
  ids: string[],
  deviceId: string | undefined,
  otpEnforcement: boolean,
): {claims: Record<string, unknown>; dropped: string[]; bytes: number} {
  const full = applyOtpEnforcementClaims(
    buildCustomClaimsForProfiles(profiles, primary, ids, deviceId),
    otpEnforcement,
  );
  return fitDelegateClaims(full);
}

/**
 * One delegate doc as a login candidate for {phone, nationalId}, or null when
 * neither the national ID nor the phone matches. delegateLoginV2's lookup and
 * the TAS-674 claims backfill both use this, so they decide the same way.
 */
export function candidateFromDelegateDoc(
  path: string,
  id: string,
  data: Record<string, unknown>,
  login: {phone: string; nationalId: string},
): DelegateCandidate | null {
  const storedPhone = normalizePhone(extractPhone(data));
  const nationalIdMatches = nationalIdsMatch(extractNationalId(data), login.nationalId);
  if (!nationalIdMatches && storedPhone !== login.phone) return null;
  const pathIds = idsFromDelegatePath(path);
  const companyId = pathIds.companyId || readString(data, ["companyUID", "companyId", "company_id"]);
  const orgId = pathIds.orgId || readString(data, ["organizationUID", "organizationId", "orgId", "organization_id"]);
  return {
    id,
    status: data.status,
    statusReason: readString(data, ["statusReason", "status_reason"]),
    holds: data.holds,
    companyId,
    orgId,
    phone: storedPhone,
    path,
    boundDeviceId: readString(data, ["boundDeviceId"]),
    boundDeviceModel: readString(data, ["boundDeviceModel"]),
    fullName: readString(data, ["fullName", "name"]),
    supervisorName: readString(data, ["supervisorName"]),
    supervisorPhone: readString(data, ["supervisorPhone"]),
    hasIdentity: hasDelegateIdentity(data),
    requireReLogin: data.requireReLogin === true,
    createdAtMillis: createdAtMillis(data.createdAt ?? data.hiredAt ?? data.startDate),
    nationalIdMatches,
    phoneMatchesLogin: storedPhone === login.phone,
  };
}

/** A nested delegate doc (organizations/{org}/companies/{co}/delegates/{id}). */
export interface DelegateDocRow {
  path: string;
  id: string;
  data: Record<string, unknown>;
}

/** In-memory index of every nested delegate doc, for the claims backfill. */
export interface DelegateDocIndex {
  byId: Map<string, DelegateDocRow[]>;
  byPhone: Map<string, DelegateDocRow[]>;
  byNationalId: Map<string, DelegateDocRow[]>;
  /** dlg_<sha256(docId)> -> docId (TAS-541 uid scheme). */
  byDlgUid: Map<string, string>;
}

function pushTo(map: Map<string, DelegateDocRow[]>, key: string, row: DelegateDocRow): void {
  if (!key) return;
  const list = map.get(key);
  if (list) list.push(row); else map.set(key, [row]);
}

export function indexDelegateDocs(rows: DelegateDocRow[]): DelegateDocIndex {
  const index: DelegateDocIndex = {byId: new Map(), byPhone: new Map(), byNationalId: new Map(), byDlgUid: new Map()};
  for (const row of rows) {
    if (row.path.split("/").length !== 6) continue;
    pushTo(index.byId, row.id, row);
    pushTo(index.byPhone, normalizePhone(extractPhone(row.data)), row);
    pushTo(index.byNationalId, normalizeNationalId(extractNationalId(row.data)), row);
    if (!index.byDlgUid.has(row.id)) {
      index.byDlgUid.set(delegateAuthUid(row.id, DLG_UID_SCHEME), row.id);
    }
  }
  return index;
}

export type BackfillPlan =
  | {action: "set"; delegateId: string; claims: Record<string, unknown>; dropped: string[]; bytes: number;
     membership: {delegateIds: string[]; orgIds: string[]; companyIds: string[]}}
  | {action: "skip"; reason: string};

/**
 * TAS-674: the compact claims delegateLoginV2 would store for this Auth user,
 * decided from the delegate docs alone (no login request). The person's
 * phone and national ID come from the delegate doc the uid names; the
 * candidates, decision, dropped ids and claims follow the login. Differences
 * on purpose: no device binding (deviceId is left out; no rule reads it), no
 * OTP flags (these sessions are already signed in; otp_required would lock
 * them out until an OTP the app never asks for), and an account whose claims
 * already carry a role is left alone.
 */
export function planDelegateClaimsBackfill(input: {
  uid: string;
  claims: Record<string, unknown> | null | undefined;
  disabled?: boolean;
  isStaff: boolean;
  index: DelegateDocIndex;
}): BackfillPlan {
  const {uid, index} = input;
  const existingRole = input.claims && typeof input.claims.role === "string" ? input.claims.role : "";
  if (existingRole) return {action: "skip", reason: "has_role_claim"};
  if (input.disabled) return {action: "skip", reason: "disabled"};
  const docId = index.byId.has(uid) ? uid : (index.byDlgUid.get(uid) || "");
  if (!docId) return {action: "skip", reason: "not_delegate"};
  if (input.isStaff) return {action: "skip", reason: "staff_account"};
  const own = index.byId.get(docId) || [];
  const anchor = own.find((row) => !isDeletedDelegateStatus(row.data.status)) || own[0];
  if (!anchor) return {action: "skip", reason: "not_delegate"};
  const phone = normalizePhone(extractPhone(anchor.data));
  const nationalId = normalizeNationalId(extractNationalId(anchor.data));
  if (!phone && !nationalId) return {action: "skip", reason: "no_identity"};
  const login = {phone, nationalId};

  const rows = new Map<string, DelegateDocRow>();
  for (const variant of phone ? phoneQueryVariants(phone) : []) {
    for (const row of index.byPhone.get(normalizePhone(variant)) || []) rows.set(row.path, row);
  }
  for (const row of (nationalId ? index.byNationalId.get(nationalId) : undefined) || []) rows.set(row.path, row);
  const candidates: DelegateCandidate[] = [];
  for (const row of rows.values()) {
    const candidate = candidateFromDelegateDoc(row.path, row.id, row.data, login);
    if (candidate) candidates.push(candidate);
  }
  const decision = evaluateCandidates(candidates);
  if (decision.outcome !== "ok") return {action: "skip", reason: `login_${decision.outcome}`};
  // The login mints for the primary doc id; another id's Auth user is stale.
  if (decision.primary.id !== docId) return {action: "skip", reason: "not_primary"};

  const others: Array<{id: string; path: string; data: Record<string, unknown>}> = [];
  for (const id of decision.ids) {
    for (const row of index.byId.get(id) || []) others.push(row);
  }
  const ownPaths = new Set(candidates.map((c) => c.path).filter((p): p is string => !!p));
  const colliding = collidingDelegateIds(decision.ids, others, ownPaths, login);
  if (colliding.indexOf(decision.primary.id) !== -1) return {action: "skip", reason: "id_collision"};
  const ids = decision.ids.filter((id) => colliding.indexOf(id) === -1);
  const profiles = candidates.filter((candidate) => ids.indexOf(candidate.id) !== -1);
  const fitted = buildCompactDelegateClaims(profiles, decision.primary, ids, undefined, false);
  return {
    action: "set",
    delegateId: decision.primary.id,
    claims: fitted.claims,
    dropped: fitted.dropped,
    bytes: fitted.bytes,
    membership: buildDelegateMembership(profiles, ids),
  };
}
