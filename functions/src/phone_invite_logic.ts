import {createHash, randomBytes, randomInt} from "crypto";
import {normalizePhone} from "./delegate_login_logic";

/**
 * TAS-1192: pure helpers for an invited company admin (supervisor) who signs
 * in with a phone number and has no email.
 *
 * Firebase Auth signs in with an email and a password, and the published app
 * asks staffPhoneLookup for the email of a phone. So a phone-only account gets
 * an internal email made from its invite id, on a reserved domain (RFC 2606
 * `.invalid`) that can never receive mail. It is never shown and never mailed.
 */
export const PHONE_LOGIN_DOMAIN = "phone.tashil.invalid";

export type InviteChannel = "email" | "sms" | "whatsapp";
export type PhoneChannel = "sms" | "whatsapp";

export function phoneLoginEmail(inviteId: string): string {
  const id = createHash("sha256").update(`invite:${inviteId}`, "utf8").digest("hex").slice(0, 32);
  return `inv-${id}@${PHONE_LOGIN_DOMAIN}`;
}

export function isPhoneLoginEmail(email: unknown): boolean {
  return typeof email === "string" && email.trim().toLowerCase().endsWith(`@${PHONE_LOGIN_DOMAIN}`);
}

/** The chosen channel; null for an invite made before TAS-1192 (email only). */
export function inviteChannel(invite: {channel?: unknown} | undefined): InviteChannel | null {
  const c = invite?.channel;
  return c === "email" || c === "sms" || c === "whatsapp" ? c : null;
}

/** Sent to a phone, so the account has no email and needs a code. */
export function isPhoneInvite(invite: {channel?: unknown} | undefined): boolean {
  const c = inviteChannel(invite);
  return c === "sms" || c === "whatsapp";
}

/** Normalized mobile of an invite, or "" when it is not a usable mobile. */
export function inviteMobile(invite: {phoneNumber?: unknown} | undefined): string {
  return mobileOf(invite?.phoneNumber);
}

/** Egyptian or UAE mobile in the stored form (01xxxxxxxxx / 05xxxxxxxx), else "". */
export function mobileOf(raw: unknown): string {
  const phone = normalizePhone(typeof raw === "string" ? raw : "");
  return /^01[0125]\d{8}$/.test(phone) || /^05\d{8}$/.test(phone) ? phone : "";
}

export function toE164(mobile: string): string {
  return (mobile.startsWith("05") ? "+971" : "+20") + mobile.slice(1);
}

/** Phone channels to try, the preferred one first. */
export function phoneChannelOrder(preferred: unknown): PhoneChannel[] {
  return preferred === "whatsapp" ? ["whatsapp", "sms"] : ["sms", "whatsapp"];
}

export const PHONE_CODE_COLLECTION = "phone_codes";
export const PHONE_CODE_TTL_MS = 10 * 60 * 1000;
export const PHONE_CODE_MAX_ATTEMPTS = 5;

export function newPhoneCode(): string {
  return String(randomInt(0, 1_000_000)).padStart(6, "0");
}

export function newCodeSalt(): string {
  return randomBytes(16).toString("hex");
}

/** The phone is part of the hash, so a code only fits the number it went to. */
export function hashPhoneCode(salt: string, mobile: string, code: string): string {
  return createHash("sha256").update(`${salt}|${mobile}|${code}`, "utf8").digest("hex");
}

/** Six digits, Arabic digits and spaces accepted; "" when it is not a code. */
export function cleanCode(raw: unknown): string {
  if (typeof raw !== "string") return "";
  const digits = raw.replace(/[٠-٩]/g, (d) => String(d.charCodeAt(0) - 0x0660))
    .replace(/[۰-۹]/g, (d) => String(d.charCodeAt(0) - 0x06f0)).replace(/\s/g, "");
  return /^\d{6}$/.test(digits) ? digits : "";
}

export type CodeVerdict = "ok" | "code_wrong" | "code_expired" | "code_locked";

export function judgeCode(
  doc: {salt?: unknown; hash?: unknown; attempts?: unknown; expiresAtMs: number} | null,
  mobile: string, code: string, nowMs: number,
): CodeVerdict {
  if (!doc || typeof doc.salt !== "string" || typeof doc.hash !== "string") return "code_expired";
  if (doc.expiresAtMs <= nowMs) return "code_expired";
  if ((typeof doc.attempts === "number" ? doc.attempts : 0) >= PHONE_CODE_MAX_ATTEMPTS) return "code_locked";
  return code && hashPhoneCode(doc.salt, mobile, code) === doc.hash ? "ok" : "code_wrong";
}

export function inviteCodeText(code: string, company: string): string {
  return `${code} كود تفعيل حسابك${company ? ` في ${company}` : ""} على تسهيل. صالح 10 دقايق، وماتديهوش لحد.`;
}

export function resetCodeText(code: string, pageUrl: string): string {
  return `${code} كود تغيير باسورد تسهيل، صالح 10 دقايق.${pageUrl ? ` اكتبه هنا: ${pageUrl}` : ""}`;
}

/** Page where the phone, the code and a new password are typed. */
export function phoneResetPageUrl(env: Record<string, string | undefined>): string {
  const base = (env.ADMIN_WEB_BASE_URL || "").replace(/\/+$/, "");
  return base ? `${base}/phone-reset` : "";
}
