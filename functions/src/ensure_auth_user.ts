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
 * TAS-541: an Auth phone number can sit on one account only. On the first
 * dlg_ login of a delegate whose legacy account (uid == doc id) has the phone
 * linked (TAS-112 OTP), move it to the new account so the app's OTP link does
 * not fail with credential-already-in-use. Only a delegate-claims legacy
 * account is touched; the legacy account itself is kept (rollback).
 */
export interface PhoneAuthLike {
  getUser(uid: string): Promise<{phoneNumber?: string | null; customClaims?: Record<string, unknown> | null}>;
  updateUser(uid: string, props: {phoneNumber: string | null}): Promise<unknown>;
}

export async function moveLegacyDelegatePhone(
  auth: PhoneAuthLike,
  legacyUid: string,
  uid: string,
): Promise<"moved" | "none" | "skipped"> {
  if (!legacyUid || legacyUid === uid) return "none";
  let legacy: {phoneNumber?: string | null; customClaims?: Record<string, unknown> | null};
  try {
    legacy = await auth.getUser(legacyUid);
  } catch (error) {
    if (codeOf(error) === "auth/user-not-found") return "none";
    throw error;
  }
  const phone = legacy.phoneNumber || "";
  if (!phone) return "none";
  if (legacy.customClaims?.role !== "delegate") return "skipped";
  const target = await auth.getUser(uid);
  if (target.phoneNumber) return "none";
  await auth.updateUser(legacyUid, {phoneNumber: null});
  try {
    await auth.updateUser(uid, {phoneNumber: phone});
  } catch (error) {
    // Put it back so the delegate keeps a linked phone somewhere.
    await auth.updateUser(legacyUid, {phoneNumber: phone});
    throw error;
  }
  return "moved";
}
