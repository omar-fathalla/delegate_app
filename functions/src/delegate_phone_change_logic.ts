/**
 * Pure helpers for the delegate phone change (TAS-112).
 *
 * User decision 2026-11-24: a delegate changes only its phone number, with
 * an OTP on the new number. The national ID stays with company admins /
 * supervisors and the super-admin (editDelegateProfile).
 *
 * Flow: requestDelegatePhoneChange({newPhone, nationalId}) records a pending
 * change; the app verifies the new number with Firebase Phone Auth and links
 * it to the delegate's Auth user; confirmDelegatePhoneChange() checks the
 * Auth phone is the requested one, then updates every copy at once.
 */
import {
  delegateAuthUids,
  isEgyptianMobile,
  isUaeMobile,
  nationalIdsMatch,
  normalizePhone,
  phoneQueryVariants,
  phoneToE164,
} from "./delegate_login_logic";

export const PHONE_CHANGE_TTL_MS = 15 * 60 * 1000;
export const PHONE_CHANGE_MAX_PER_DAY = 5;
export const PHONE_CHANGE_COLLECTION = "delegate_phone_changes";

export type DenialCode =
  | "unauthenticated" | "permission-denied" | "invalid-argument"
  | "already-exists" | "failed-precondition" | "resource-exhausted" | "not-found";

export interface Denial {
  code: DenialCode;
  reason: string;
  message: string;
}

export function isDenial(v: unknown): v is Denial {
  return typeof v === "object" && v !== null && "reason" in v && "code" in v;
}

function deny(code: DenialCode, reason: string, message: string): Denial {
  return {code, reason, message};
}

/** 01xxxxxxxxx -> +201xxxxxxxxx, 05xxxxxxxx -> +9715xxxxxxxx (TAS-112). */
export function toE164(local: string): string {
  return phoneToE164(local);
}

export function isDelegateToken(token: Record<string, unknown> | undefined): boolean {
  return !!token && token.role === "delegate";
}

export interface ParsedRequest {
  newPhone: string; // 01xxxxxxxxx
  nationalId: string;
}

export function parseRequest(data: unknown): ParsedRequest | Denial {
  const d = (typeof data === "object" && data !== null ? data : {}) as Record<string, unknown>;
  const rawPhone = typeof d.newPhone === "string" ? d.newPhone : "";
  const rawId = typeof d.nationalId === "string" ? d.nationalId : "";
  const phone = normalizePhone(rawPhone);
  // User decision 2026-11-24: Egyptian or UAE mobiles.
  if (!isEgyptianMobile(phone) && !isUaeMobile(phone)) {
    return deny("invalid-argument", "bad_phone", "Enter a valid Egyptian or UAE mobile number.");
  }
  if (!rawId.trim()) {
    return deny("invalid-argument", "bad_national_id", "Enter your national ID.");
  }
  return {newPhone: phone, nationalId: rawId};
}

export interface OwnDelegateDoc {
  path: string;
  id: string;
  phone: string;
  nationalId: string;
}

/**
 * The caller's own delegate copies: ids from the token (uid, delegateIds)
 * among the docs found by the token's phones.
 */
export function ownDocs(
  uid: string,
  token: Record<string, unknown>,
  found: OwnDelegateDoc[],
): OwnDelegateDoc[] {
  const ids = new Set<string>([uid]);
  if (Array.isArray(token.delegateIds)) {
    for (const v of token.delegateIds) if (typeof v === "string") ids.add(v);
  }
  if (typeof token.delegateId === "string") ids.add(token.delegateId);
  const seen = new Set<string>();
  return found.filter((d) => ids.has(d.id) && !seen.has(d.path) && !!seen.add(d.path));
}

export function decideRequest(input: {
  parsed: ParsedRequest;
  own: OwnDelegateDoc[];
  otherDelegateWithPhone: boolean;
  staffWithPhone: boolean;
  requestsToday: number;
}): {ok: true} | Denial {
  const {parsed, own} = input;
  if (own.length === 0) {
    return deny("failed-precondition", "no_profile", "Your delegate profile was not found.");
  }
  if (!own.some((d) => nationalIdsMatch(d.nationalId, parsed.nationalId))) {
    return deny("permission-denied", "national_id_mismatch", "The national ID does not match your profile.");
  }
  const current = new Set(own.map((d) => normalizePhone(d.phone)));
  if (current.has(parsed.newPhone)) {
    return deny("invalid-argument", "same_phone", "This is already your number.");
  }
  if (input.otherDelegateWithPhone || input.staffWithPhone) {
    return deny("already-exists", "phone_taken", "This number belongs to another account.");
  }
  if (input.requestsToday >= PHONE_CHANGE_MAX_PER_DAY) {
    return deny("resource-exhausted", "too_many", "Too many attempts today. Try again tomorrow.");
  }
  return {ok: true};
}

export interface PendingChange {
  newPhone: string;
  status: string;
  expiresAtMs: number;
  /** TAS-967: the profile number when the change was requested ("" on old requests). */
  oldPhone?: string;
}

/**
 * TAS-967: once the new number is proven (it is on the delegate's Auth user,
 * or the probe token was checked), a confirm that failed (network, closed
 * sheet) may finish after the 15 min TTL, for this long. Only for requests
 * that stored oldPhone, so a later edit by staff is never overwritten.
 */
export const PHONE_CHANGE_RESUME_MS = 7 * 24 * 60 * 60 * 1000;

/** TAS-967: true when the request may still finish at [nowMs]. */
export function withinConfirmWindow(p: PendingChange, nowMs: number, proven: boolean): boolean {
  if (nowMs <= p.expiresAtMs) return true;
  return proven && !!p.oldPhone && nowMs <= p.expiresAtMs + PHONE_CHANGE_RESUME_MS;
}

/**
 * TAS-967 (Grok note 2): staff (editDelegateProfile) may have changed the
 * number after the request. A copy on a number that is neither the old nor
 * the new one means the profile changed: the confirm must not overwrite it.
 * Old requests (no oldPhone) keep the TTL as their only guard.
 */
export function profileChangedSince(p: PendingChange | null, ownPhones: string[]): boolean {
  if (!p || !p.oldPhone) return false;
  const old = normalizePhone(p.oldPhone);
  const next = normalizePhone(p.newPhone);
  return ownPhones.some((ph) => {
    const n = normalizePhone(ph);
    return n !== old && n !== next;
  });
}

export function decideConfirm(input: {
  pending: PendingChange | null;
  authPhoneE164: string | undefined;
  nowMs: number;
  otherDelegateWithPhone: boolean;
  staffWithPhone: boolean;
}): {ok: true; newPhone: string} | Denial {
  const p = input.pending;
  if (!p || p.status !== "pending") {
    return deny("not-found", "no_request", "Start the phone change again.");
  }
  const auth = input.authPhoneE164 ? normalizePhone(input.authPhoneE164) : "";
  const proven = !!auth && auth === p.newPhone;
  // TAS-967: Firebase puts a number on the user only after an OTP on it, so
  // the Auth number is the proof; past the TTL it still finishes the change.
  if (!withinConfirmWindow(p, input.nowMs, proven)) {
    return deny("failed-precondition", "expired", "The request expired. Start again.");
  }
  if (!proven) {
    return deny("failed-precondition", "phone_not_verified", "Verify the new number with the code first.");
  }
  if (input.otherDelegateWithPhone || input.staffWithPhone) {
    return deny("already-exists", "phone_taken", "This number belongs to another account.");
  }
  return {ok: true, newPhone: p.newPhone};
}

/** Claims after the change: phones follow the new number, the rest stays. */
export function nextClaims(claims: Record<string, unknown>, newPhone: string): Record<string, unknown> {
  const next: Record<string, unknown> = {...claims, phones: phoneQueryVariants(newPhone)};
  if (next.otp_required === true) next.otp_verified = true;
  return next;
}

function stringList(v: unknown): string[] {
  return Array.isArray(v) ? v.filter((p): p is string => typeof p === "string" && p.length > 0) : [];
}

/**
 * TAS-1024: phones to find the caller's delegate docs by: the token's and
 * the stored claims' (a session minted before TAS-1030 keeps the phones its
 * custom token carried). Ownership is still checked by ownDocs.
 */
export function lookupPhones(token: Record<string, unknown>, stored: Record<string, unknown>): string[] {
  return Array.from(new Set([...stringList(token.phones), ...stringList(stored.phones)]));
}

/**
 * TAS-1030: the other Auth uids of the same person: legacy (doc id) and
 * dlg_<hash> (TAS-541) for each of its delegate doc ids, since an earlier
 * login may have used another chain's copy as primary. Never the caller.
 */
export function siblingAuthUids(uid: string, ids: string[]): string[] {
  const out = new Set<string>();
  for (const id of ids) {
    if (typeof id !== "string" || !id) continue;
    for (const u of delegateAuthUids(id)) if (u !== uid) out.add(u);
  }
  return Array.from(out);
}

/**
 * TAS-1030: stored claims of the sibling uid with the new phones, or null
 * when it is not a delegate account (nothing to change).
 */
export function siblingClaims(stored: Record<string, unknown>, newPhone: string): Record<string, unknown> | null {
  if (stored.role !== "delegate") return null;
  return {...stored, phones: phoneQueryVariants(newPhone)};
}

/** Patch for one delegate copy: write the phone fields that copy uses. */
export function delegatePatch(data: Record<string, unknown>, newPhone: string): Record<string, unknown> {
  const patch: Record<string, unknown> = {phoneNumber: newPhone};
  if (typeof data.phone === "string" && data.phone.trim()) patch.phone = newPhone;
  return patch;
}

/** 0100****001 for logs and the audit doc. */
export function maskPhone(phone: string): string {
  const p = normalizePhone(phone);
  return p.length >= 7 ? `${p.slice(0, 4)}****${p.slice(-3)}` : "***";
}

export function dayKey(nowMs: number): string {
  return new Date(nowMs + 2 * 60 * 60 * 1000).toISOString().slice(0, 10);
}

/**
 * TAS-1005: with sign-up disabled (TAS-17) Firebase sends a code only to a
 * number some Auth user holds, and the new number belongs to nobody yet.
 * requestDelegatePhoneChange puts it on a short-lived probe user
 * (phchg_<uid>); the app signs in to that user on a second FirebaseApp with
 * the SMS code and sends its ID token to confirmDelegatePhoneChange, which
 * then moves the number to the delegate. Rules refuse the probe role.
 */
/**
 * Claim on the probe user. Deliberately no `role` claim: rules treat a token
 * without a role like a self-registered account (knownIdentity() false), and
 * staffToken() / storage refuse this claim (TAS-1005).
 */
export const PHONE_CHANGE_PROBE_CLAIM = "phone_change_probe";

export function probeUidFor(uid: string): string {
  return `phchg_${uid}`;
}

export function isProbeUid(uid: string): boolean {
  return uid.startsWith("phchg_");
}

/** Checks the probe user's ID token against the pending change. */
export function decideProbeToken(input: {
  decoded: Record<string, unknown> | null;
  callerUid: string;
  pending: {newPhone: string; createdAtMs: number};
}): {ok: true} | Denial {
  const d = input.decoded;
  const notVerified = deny("failed-precondition", "phone_not_verified", "Verify the new number with the code first.");
  if (!d) return notVerified;
  const firebase = (d.firebase || {}) as Record<string, unknown>;
  if (d.uid !== probeUidFor(input.callerUid) || d.owner !== input.callerUid) return notVerified;
  if (d[PHONE_CHANGE_PROBE_CLAIM] !== true || d.role !== undefined) return notVerified;
  if (firebase.sign_in_provider !== "phone") return notVerified;
  if (normalizePhone(String(d.phone_number || "")) !== input.pending.newPhone) return notVerified;
  const authTime = typeof d.auth_time === "number" ? d.auth_time : NaN;
  if (!(authTime >= Math.floor(input.pending.createdAtMs / 1000))) return notVerified;
  return {ok: true};
}
