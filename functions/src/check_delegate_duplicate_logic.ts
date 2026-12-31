/** Cross-company national ID / phone uniqueness. A delegate belongs to one company only. */

import {isSelfRegistrationRequest, requestTypeValue} from "./request_type";

export type DuplicateReason = "same_company" | "another_company";
export type DuplicateField = "nationalId" | "phoneNumber";

export interface DuplicateHit {
  companyUID: string;
  companyName: string;
  field: DuplicateField;
}

export interface DuplicateDecision {
  duplicate: boolean;
  reason?: DuplicateReason;
  /** Other company's display name only. Never set for same_company. */
  companyName?: string;
  field?: DuplicateField;
}

const ARABIC_INDIC = /[\u0660-\u0669]/g;
const EXTENDED_ARABIC_INDIC = /[\u06F0-\u06F9]/g;

/** Egyptian national ID is 14 digits after Arabic-Indic normalization. */
export function isValidEgyptianNationalId(nationalId: string): boolean {
  return /^\d{14}$/.test(nationalId);
}

/** TAS-724: Emirates ID is 15 digits starting with the UAE code 784. */
export function isValidEmiratesId(id: string): boolean {
  return /^784\d{12}$/.test(id);
}

/** A delegate ID: Egyptian national ID or Emirates ID (normalized digits). */
export function isValidDelegateNationalId(id: string): boolean {
  return isValidEgyptianNationalId(id) || isValidEmiratesId(id);
}

/**
 * TAS-1143: a delegate ID that can exist, for a NEW registration or a changed
 * national ID only. An Egyptian ID starts with the century (2 = 19xx, 3 = 20xx)
 * and a real birth date that has passed, so an ID typed backwards is refused.
 * Delegates already stored with an impossible ID still log in and keep working:
 * never use this on login or on a stored value. Emirates IDs are as before.
 */
export function isPlausibleNewNationalId(id: string, now: Date = new Date()): boolean {
  if (isValidEmiratesId(id)) return true;
  if (!isValidEgyptianNationalId(id)) return false;
  const century = id[0] === "2" ? 1900 : id[0] === "3" ? 2000 : 0;
  if (!century) return false;
  const year = century + Number(id.slice(1, 3));
  const month = Number(id.slice(3, 5));
  const day = Number(id.slice(5, 7));
  const born = new Date(Date.UTC(year, month - 1, day));
  // Date rolls 30 February over to March: the parts must come back unchanged.
  return born.getUTCFullYear() === year && born.getUTCMonth() === month - 1 &&
    born.getUTCDate() === day && born.getTime() <= now.getTime();
}

/**
 * TAS-818: characters people type or paste inside an ID: whitespace, the ASCII
 * hyphen (as printed on the Emirates ID card, 784-YYYY-NNNNNNN-C), the Unicode
 * dashes U+2010..U+2015, the minus sign U+2212, and invisible marks a copy from
 * Arabic text carries (zero-width space U+200B, LRM/RLM U+200E/U+200F, bidi
 * embeds and isolates U+202A..U+202E, U+2066..U+2069). The value is stored
 * digits only. Login (delegate_login_logic.ts normalizeNationalId) strips only
 * [\s-]; the app sends digits only, so the two agree on what the app sends.
 */
const ID_SEPARATORS = /[\s\-\u2010-\u2015\u2212\u200B\u200E\u200F\u202A-\u202E\u2066-\u2069]+/g;

export function normalizeIdDigits(raw: string): string {
  return raw
    .trim()
    .replace(ARABIC_INDIC, (ch) => String(ch.charCodeAt(0) - 0x0660))
    .replace(EXTENDED_ARABIC_INDIC, (ch) => String(ch.charCodeAt(0) - 0x06F0))
    .replace(ID_SEPARATORS, "");
}

export function isOpenRequestStatus(status: unknown): boolean {
  const s = String(status || "").toLowerCase();
  return s === "pending" || s === "action_required" || s === "approved";
}

/**
 * TAS-743: a request in delegate_requests holds the national ID / phone only
 * while it is open AND still about a living delegate. A delete_delegate
 * request never holds them, and neither does a request marked by
 * onDelegateLinkDeleted after the delegate's last copy was deleted.
 */
export function requestHoldsIdentity(data: {
  status?: unknown; requestType?: unknown; delegateDeletedAt?: unknown;
}): boolean {
  if (!isOpenRequestStatus(data.status)) return false;
  if (requestTypeValue(data.requestType) === "delete_delegate") return false;
  if (data.delegateDeletedAt != null) return false;
  return true;
}

export type DeletedDelegateRequestAction = "skip" | "cancel" | "mark";

/**
 * TAS-743: what to do with one of a deleted delegate's requests once no copy
 * of the delegate is left.
 *  - unpaid pending / action_required: cancel (and mark), so it leaves the
 *    staff queues and stops holding the national ID;
 *  - paid open, or approved: mark only. Status and payment history stay as
 *    they are (refunds and billing read them);
 *  - delete_delegate: cancelled while still open (TAS-750), else skip;
 *  - closed, or already marked: skip.
 */
export function planRequestOnDelegateDeleted(data: {
  status?: unknown; requestType?: unknown; paymentStatus?: unknown; delegateDeletedAt?: unknown;
}): DeletedDelegateRequestAction {
  if (data.delegateDeletedAt != null) return "skip";
  const status = String(data.status || "").trim().toLowerCase();
  // TAS-750: a delete_delegate request still open once the delegate is gone
  // (deleted from the HR web meanwhile) has nothing left to do: cancel it.
  // An approved one is the delete itself and stays as it is.
  if (requestTypeValue(data.requestType) === "delete_delegate") {
    return status === "pending" || status === "action_required" ? "cancel" : "skip";
  }
  if (status === "approved") return "mark";
  if (status !== "pending" && status !== "action_required") return "skip";
  const paid = String(data.paymentStatus || "").trim().toLowerCase() === "paid";
  return paid ? "mark" : "cancel";
}

/**
 * TAS-860: who a delegate_requests doc is about: delegateUid, then
 * existingDelegateUid, then the doc id for a new_delegate request (its id is
 * the new delegate's uid). '' when the request names nobody.
 */
export function requestOwnerUid(data: Record<string, unknown>, docId: string): string {
  const byField = String(data.delegateUid ?? "").trim() || String(data.existingDelegateUid ?? "").trim();
  if (byField) return byField;
  return requestTypeValue(data.requestType) === "new_delegate" ? docId : "";
}

/**
 * TAS-860: createdAt in ms, written as a Firestore Timestamp (serverTimestamp)
 * or as an ISO string by different app paths. null when missing, unreadable,
 * or an ISO string with no zone offset.
 */
export function requestCreatedAtMs(value: unknown): number | null {
  if (value == null) return null;
  if (typeof value === "string") {
    // The app writes DateTime.now().toIso8601String(): local time with no
    // offset. Date.parse would read it as the server's zone (UTC), hours off
    // in Egypt / UAE, so a request made just before the delete would look
    // later. No offset = unknown = treated as before the delete.
    if (!/(Z|[+-]\d{2}:?\d{2})$/i.test(value.trim())) return null;
    const ms = Date.parse(value);
    return Number.isFinite(ms) ? ms : null;
  }
  if (value instanceof Date) return Number.isFinite(value.getTime()) ? value.getTime() : null;
  const t = value as {toMillis?: () => number; seconds?: unknown; _seconds?: unknown};
  if (typeof t.toMillis === "function") return t.toMillis();
  const sec = typeof t.seconds === "number" ? t.seconds : (typeof t._seconds === "number" ? t._seconds : null);
  return sec === null ? null : sec * 1000;
}

export type IdentityMatchSkip = "renewal" | "other_owner" | "created_after_delete" | "other_national_id";

/**
 * TAS-860: may onDelegateLinkDeleted touch a request it found only by the
 * deleted copy's national ID or phone (not by its id)?
 *  - renewal: a company request for many delegates, never one person's: skip;
 *  - it names another owner (delegateUid / existingDelegateUid / the doc id
 *    of a new_delegate request): skip, always, even when that owner has no
 *    delegate copy yet (a re-added person's pending request, TAS-487);
 *  - created after the delete (a request for the same person added again
 *    meanwhile): skip. createdAt missing or unreadable counts as before;
 *  - found by phone only and it carries another national ID (a family phone): skip.
 * Returns null when the request is the deleted delegate's (owner is them or
 * nobody), and then planRequestOnDelegateDeleted decides as for the others.
 */
export function identityMatchSkipReason(input: {
  data: Record<string, unknown>;
  docId: string;
  delegateId: string;
  deletedAtMs: number;
  matchedByNationalId: boolean;
  deletedNationalIds: string[];
}): IdentityMatchSkip | null {
  const {data, docId, delegateId} = input;
  if (requestTypeValue(data.requestType) === "renewal") return "renewal";
  const owner = requestOwnerUid(data, docId);
  if (owner && owner !== delegateId) return "other_owner";
  if (owner === delegateId) return null;
  const created = requestCreatedAtMs(data.createdAt);
  if (created !== null && created > input.deletedAtMs) return "created_after_delete";
  if (!input.matchedByNationalId) {
    const ids = [data.nationalId, data.nationalityID]
      .map((v) => normalizeIdDigits(typeof v === "string" || typeof v === "number" ? String(v) : ""))
      .filter(Boolean);
    if (ids.some((id) => !input.deletedNationalIds.includes(id))) return "other_national_id";
  }
  return null;
}

/** Which collection a duplicate-check hit came from. */
export type DuplicateDocKind = "delegate" | "request";

/**
 * True when a request or delegate document is the same person as excludeUid.
 * TAS-1081: a new_delegate (self-registration) request, a missing requestType
 * included, is about its own doc id only (TAS-1022 / TAS-1074), so its
 * existingDelegateUid / delegateUid / uid never make it "the same delegate".
 * A delegate document has no requestType, so the caller says which kind it is.
 */
export function isSameDelegateRecord(
  data: {uid?: unknown; existingDelegateUid?: unknown; delegateUid?: unknown; requestType?: unknown},
  docId: string,
  excludeUid?: string,
  kind: DuplicateDocKind = "delegate",
): boolean {
  const ex = String(excludeUid || "").trim();
  if (!ex) return false;
  if (kind === "request" && isSelfRegistrationRequest(data as Record<string, unknown>)) {
    return docId === ex;
  }
  return docId === ex
    || String(data.uid || "").trim() === ex
    || String(data.existingDelegateUid || "").trim() === ex
    || String(data.delegateUid || "").trim() === ex;
}

/**
 * Honor excludeDelegateUid only for a hit in the caller's company.
 * A client-supplied id must not hide another company's duplicate (L-7).
 */
export function isExcludableDelegateRecord(
  data: {
    uid?: unknown; existingDelegateUid?: unknown; delegateUid?: unknown;
    companyUID?: unknown; companyId?: unknown; requestType?: unknown;
  },
  docId: string,
  excludeUid: string | undefined,
  callerCompanyUID: string,
  kind: DuplicateDocKind = "delegate",
): boolean {
  if (!isSameDelegateRecord(data, docId, excludeUid, kind)) return false;
  const hitCo = String(data.companyUID || data.companyId || "").trim();
  const caller = String(callerCompanyUID || "").trim();
  return !!caller && hitCo === caller;
}

export function isExistingDelegateStatus(status: unknown): boolean {
  const s = String(status || "").toLowerCase();
  return s !== "inactive";
}

export function decideDuplicate(
  callerCompanyUID: string,
  hits: DuplicateHit[],
): DuplicateDecision {
  const caller = callerCompanyUID.trim();
  if (!hits.length || !caller) return {duplicate: false};
  const same = hits.find((h) => h.companyUID === caller);
  if (same) {
    return {duplicate: true, reason: "same_company", field: same.field};
  }
  const other = hits[0];
  const name = (other.companyName || "").trim();
  return {
    duplicate: true,
    reason: "another_company",
    field: other.field,
    ...(name ? {companyName: name} : {}),
  };
}

/** Public payload: boolean, reason, which value matched, and the other company NAME only. */
export function publicDuplicateResult(decision: DuplicateDecision): {
  duplicate: boolean;
  reason?: DuplicateReason;
  companyName?: string;
  /** TAS-1143: the matched value, so the client marks the right field. */
  field?: DuplicateField;
} {
  const field = decision.field ? {field: decision.field} : {};
  if (!decision.duplicate) return {duplicate: false};
  if (decision.reason === "another_company") {
    return {
      duplicate: true,
      reason: "another_company",
      ...(decision.companyName ? {companyName: decision.companyName} : {}),
      ...field,
    };
  }
  return {duplicate: true, reason: "same_company", ...field};
}

/** UAE mobile 05xxxxxxxx from its +971 / 00971 / 971 / 5xxxxxxxx forms, else "" (TAS-1143). */
function normalizeUaeMobile(digits: string): string {
  const m = /^(?:00971|971|0)?0?(5\d{8})$/.exec(digits);
  return m ? "0" + m[1] : "";
}

/** Strip separators and fold +20 / 0020 / 20 prefixes to 01xxxxxxxxx (and +971 to 05xxxxxxxx). */
export function normalizeEgyptianPhone(raw: string): string {
  let s = normalizeIdDigits(raw).replace(/[^\d]/g, "");
  const uae = normalizeUaeMobile(s);
  if (uae) return uae;
  if (s.startsWith("0020")) s = s.slice(4);
  else if (s.startsWith("20") && s.length >= 12) s = s.slice(2);
  if (s.startsWith("1") && s.length === 10) s = "0" + s;
  return s;
}

/** Unique query values covering how phones are stored on legacy docs. */
export function phoneQueryVariants(raw: string): string[] {
  const local = normalizeEgyptianPhone(raw);
  if (!local) return [];
  const out = new Set<string>([local]);
  if (local.startsWith("01") && local.length === 11) {
    const rest = local.slice(1); // 1xxxxxxxxx
    const nat = local.slice(2); // xxxxxxxxx (no leading 0/1)
    out.add("20" + rest);
    out.add("+20" + rest);
    out.add("0020" + rest);
    out.add(rest);
    // Stored-side separators (User Test L-1): dashes/spaces must also match.
    // 010-xxxx-xxxx
    out.add(local.slice(0, 3) + "-" + local.slice(3, 7) + "-" + local.slice(7));
    // 0100 xxx xxxx
    out.add(local.slice(0, 4) + " " + local.slice(4, 7) + " " + local.slice(7));
    // +20 10x xxx xxxx  and  +20 1xxxxxxxxx
    out.add("+20 " + rest.slice(0, 3) + " " + rest.slice(3, 6) + " " + rest.slice(6));
    out.add("+20 " + rest);
    out.add("20 " + rest);
    out.add(local.slice(0, 3) + " " + local.slice(3, 7) + " " + local.slice(7));
    out.add(local.slice(0, 4) + "-" + local.slice(4, 7) + "-" + local.slice(7));
    if (nat.length === 9) {
      // +20 10x xxx xxxx when rest is 10 digits starting with 1
      out.add("+20 " + nat.slice(0, 3) + " " + nat.slice(3, 6) + " " + nat.slice(6));
    }
  }
  if (/^05\d{8}$/.test(local)) {
    const rest = local.slice(1); // 5xxxxxxxx
    for (const v of [rest, "971" + rest, "+971" + rest, "00971" + rest]) out.add(v);
  }
  out.add(normalizeIdDigits(raw).replace(/[^\d+]/g, ""));
  return [...out].filter(Boolean);
}

/** Local Egyptian mobile: 01 followed by 9 digits, after normalization. */
export function isValidEgyptianPhone(raw: string): boolean {
  return /^01[0-9]{9}$/.test(normalizeEgyptianPhone(raw));
}

/** Map a stored request/delegate doc to a uniqueness hit, including legacy docs. */
export function duplicateHitFromDoc(
  data: {
    companyUID?: unknown;
    companyId?: unknown;
    companyName?: unknown;
    company_name?: unknown;
    organizationUID?: unknown;
    organizationId?: unknown;
  },
  kind: DuplicateField,
): DuplicateHit {
  const uid = String(data.companyUID || data.companyId || "").trim();
  const name = String(data.companyName || data.company_name || "").trim();
  if (!uid) {
    const org = String(data.organizationUID || data.organizationId || "").trim();
    return {
      companyUID: `__legacy__:${org || "unknown"}`,
      companyName: name || "شركة غير محددة",
      field: kind,
    };
  }
  return {companyUID: uid, companyName: name, field: kind};
}

