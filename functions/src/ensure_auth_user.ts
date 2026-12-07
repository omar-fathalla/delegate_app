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
