/**
 * TAS-303: the delegate's Auth user does not exist on its first login (the
 * app creates it with signInWithCustomToken). setCustomUserClaims then fails
 * with user-not-found, the claims live only in that session's token, and they
 * are gone as soon as the app links a phone (the token is re-minted from the
 * stored user). Create the user first so the claims are stored.
 */
export interface AuthLike {
  getUser(uid: string): Promise<unknown>;
  createUser(props: {uid: string}): Promise<unknown>;
  setCustomUserClaims(uid: string, claims: Record<string, unknown>): Promise<void>;
}

function codeOf(error: unknown): string {
  const e = error as {code?: unknown; errorInfo?: {code?: unknown}};
  return String(e?.code ?? e?.errorInfo?.code ?? "");
}

export async function storeDelegateClaims(
  auth: AuthLike,
  uid: string,
  claims: Record<string, unknown>,
): Promise<"stored" | "created_and_stored"> {
  let created = false;
  try {
    await auth.getUser(uid);
  } catch (error) {
    if (codeOf(error) !== "auth/user-not-found") throw error;
    try {
      await auth.createUser({uid});
      created = true;
    } catch (again) {
      // Another login created it meanwhile.
      if (codeOf(again) !== "auth/uid-already-exists") throw again;
    }
  }
  await auth.setCustomUserClaims(uid, claims);
  return created ? "created_and_stored" : "stored";
}

/**
 * TAS-541: an Auth phone number can sit on one account only. A delegate has
 * two accounts while builds with and without uidScheme are in use: the legacy
 * one (uid == doc id) and dlg_<hash>. The phone linked by the app's OTP
 * (TAS-112) follows the account the delegate signs in with, so the app's OTP
 * link never fails with credential-already-in-use, also when the delegate goes
 * back to an older build (Grok note 2). Only delegate-claims accounts are
 * touched, the target must have no phone, and no account is deleted.
 */
export interface PhoneAuthLike {
  getUser(uid: string): Promise<{phoneNumber?: string | null; customClaims?: Record<string, unknown> | null}>;
  updateUser(uid: string, props: {phoneNumber: string | null}): Promise<unknown>;
}

export async function moveDelegatePhone(
  auth: PhoneAuthLike,
  fromUid: string,
  toUid: string,
): Promise<"moved" | "none" | "skipped"> {
  if (!fromUid || !toUid || fromUid === toUid) return "none";
  let from: {phoneNumber?: string | null; customClaims?: Record<string, unknown> | null};
  try {
    from = await auth.getUser(fromUid);
  } catch (error) {
    if (codeOf(error) === "auth/user-not-found") return "none";
    throw error;
  }
  const phone = from.phoneNumber || "";
  if (!phone) return "none";
  if (from.customClaims?.role !== "delegate") return "skipped";
  const target = await auth.getUser(toUid);
  if (target.phoneNumber) return "none";
  if (target.customClaims?.role !== "delegate") return "skipped";
  await auth.updateUser(fromUid, {phoneNumber: null});
  try {
    await auth.updateUser(toUid, {phoneNumber: phone});
  } catch (error) {
    // Put it back so the delegate keeps a linked phone somewhere.
    await auth.updateUser(fromUid, {phoneNumber: phone});
    throw error;
  }
  return "moved";
}

/**
 * TAS-896: with sign-up disabled (TAS-17), Firebase refuses to send an SMS
 * code to a number that no Auth user holds (17085). Before the app's OTP step
 * the server puts the delegate's phone on the Auth user it signs in, so the
 * code goes to a number of an existing user and the app proves possession
 * with reauthenticateWithCredential. The number comes from the login input
 * (`validated.phone`), the same number the app sends the code to.
 */
export interface DelegatePhoneAuthLike extends PhoneAuthLike {
  getUserByPhoneNumber(phoneNumber: string): Promise<{uid: string; customClaims?: Record<string, unknown> | null}>;
  deleteUser?(uid: string): Promise<void>;
}

export type DelegatePhoneLinkFailure = "phone_linked_elsewhere" | "otp_phone_unavailable";

export class DelegatePhoneLinkError extends Error {
  constructor(readonly reason: DelegatePhoneLinkFailure) {
    super(reason);
    this.name = "DelegatePhoneLinkError";
  }
}

export async function ensureDelegatePhone(
  auth: DelegatePhoneAuthLike,
  uid: string,
  siblingUids: readonly string[],
  phoneE164: string,
): Promise<"already" | "linked" | "moved"> {
  if (!uid || !phoneE164) throw new DelegatePhoneLinkError("otp_phone_unavailable");
  try {
    const me = await auth.getUser(uid);
    if (me.phoneNumber === phoneE164) return "already";
    await auth.updateUser(uid, {phoneNumber: phoneE164});
    return "linked";
  } catch (error) {
    if (codeOf(error) !== "auth/phone-number-already-exists") {
      throw new DelegatePhoneLinkError("otp_phone_unavailable");
    }
  }
  let holder: {uid: string; customClaims?: Record<string, unknown> | null};
  try {
    holder = await auth.getUserByPhoneNumber(phoneE164);
  } catch (error) {
    throw new DelegatePhoneLinkError("otp_phone_unavailable");
  }
  if (holder.uid === uid) return "already";
  // TAS-1005: a phone-change probe user past its TTL gives the number up.
  const hc = holder.customClaims || {};
  if (holder.uid.startsWith("phchg_") && Number(hc.expiresAtMs || 0) < Date.now() && auth.deleteUser) {
    try {
      await auth.deleteUser(holder.uid);
      await auth.updateUser(uid, {phoneNumber: phoneE164});
      return "moved";
    } catch (error) {
      console.warn("ensureDelegatePhone stale probe move failed", {uid, code: codeOf(error)});
      throw new DelegatePhoneLinkError("otp_phone_unavailable");
    }
  }
  // Only the other account of the same delegate (legacy uid or dlg_, TAS-541)
  // gives the number up. A staff account or another delegate keeps it.
  if (!siblingUids.includes(holder.uid) || holder.customClaims?.role !== "delegate") {
    throw new DelegatePhoneLinkError("phone_linked_elsewhere");
  }
  try {
    await auth.updateUser(holder.uid, {phoneNumber: null});
  } catch (error) {
    throw new DelegatePhoneLinkError("otp_phone_unavailable");
  }
  try {
    await auth.updateUser(uid, {phoneNumber: phoneE164});
  } catch (error) {
    // Put it back so the delegate keeps a linked phone somewhere.
    await auth.updateUser(holder.uid, {phoneNumber: phoneE164}).catch(() => undefined);
    throw new DelegatePhoneLinkError("otp_phone_unavailable");
  }
  return "moved";
}
