/**
 * TAS-896: the OTP session a delegate login opens. delegateLoginV2 writes
 * delegate_otp_sessions/{uid} when the app runs the phone step; only that
 * session lets confirmDelegateOtp set otp_verified, and the web project's
 * beforeUserSignedIn guard lets a phone sign-in on a delegate uid through
 * only while it is open. A phone sign-in made outside the app's login (a
 * SIM holder signing in directly on the delegate's number) has no session.
 */
export const DELEGATE_OTP_SESSIONS = "delegate_otp_sessions";
export const OTP_SESSION_TTL_MS = 10 * 60 * 1000;

export interface OtpSessionRecord {
  createdAtMs: number;
  expiresAtMs: number;
  /** auth_time (seconds) of the phone sign-in that consumed it, if any. */
  consumedAuthTime: number | null;
}

export type OtpSessionReason = "otp_session_missing" | "stale_phone_auth";

export type OtpSessionDecision =
  | {ok: true; alreadyConsumed: boolean; authTime: number}
  | {ok: false; reason: OtpSessionReason};

function millisOf(value: unknown): number | null {
  if (typeof value === "number" && Number.isFinite(value)) return value;
  const v = value as {toMillis?: () => number} | null | undefined;
  if (v && typeof v.toMillis === "function") {
    const ms = v.toMillis();
    return Number.isFinite(ms) ? ms : null;
  }
  return null;
}

/** Reads a stored session; null when the doc is missing or malformed. */
export function parseOtpSession(data: Record<string, unknown> | null | undefined): OtpSessionRecord | null {
  if (!data) return null;
  const createdAtMs = millisOf(data.createdAt);
  const expiresAtMs = millisOf(data.expiresAt);
  if (createdAtMs === null || expiresAtMs === null) return null;
  const consumed = data.consumedAuthTime;
  return {
    createdAtMs,
    expiresAtMs,
    consumedAuthTime: typeof consumed === "number" && Number.isFinite(consumed) ? consumed : null,
  };
}

/**
 * Pure decision for confirmDelegateOtp. The caller's ID token must come from
 * a phone sign-in (reauthenticateWithCredential) made after the session was
 * opened. A retry of the same phone sign-in (same auth_time) after the
 * claims were stored is accepted again, so a failed response can be retried.
 */
export function decideOtpSession(input: {
  session: OtpSessionRecord | null;
  signInProvider: unknown;
  authTime: unknown;
  nowMs: number;
}): OtpSessionDecision {
  const session = input.session;
  if (!session) return {ok: false, reason: "otp_session_missing"};
  if (input.signInProvider !== "phone") return {ok: false, reason: "stale_phone_auth"};
  const authTime = typeof input.authTime === "number" && Number.isFinite(input.authTime) ? input.authTime : NaN;
  // auth_time is in seconds; createdAt in milliseconds.
  if (!(authTime >= Math.floor(session.createdAtMs / 1000))) {
    return {ok: false, reason: "stale_phone_auth"};
  }
  if (session.consumedAuthTime !== null) {
    return session.consumedAuthTime === authTime ?
      {ok: true, alreadyConsumed: true, authTime} :
      {ok: false, reason: "otp_session_missing"};
  }
  if (input.nowMs > session.expiresAtMs) return {ok: false, reason: "otp_session_missing"};
  return {ok: true, alreadyConsumed: false, authTime};
}

/** True while a session lets a phone sign-in on the delegate uid through. */
export function otpSessionOpen(session: OtpSessionRecord | null, nowMs: number): boolean {
  return !!session && session.consumedAuthTime === null && nowMs <= session.expiresAtMs;
}
