import * as functions from "firebase-functions/v1";

/**
 * TAS-884: the two writes a delegate sign-in depends on after it returns.
 *
 * - `delegate_memberships/{primaryId}`: rules (`ownsDelegateId` when the
 *   claims are trimmed), `delegateCheckIn` and `onDeviceUnbindRequestCreated`
 *   read it on every call, trimmed claims or not.
 * - the stored custom claims: every ID token refresh after the first hour
 *   reads them, not the custom token's.
 *
 * Either one failing left an old list (or no claims) behind a session that
 * looked fine. Now the sign-in fails closed with the same error the app
 * already shows as «try again» (`internal` + `reason: "unavailable"`). It is
 * our failure, not a wrong attempt, so the caller records no failed attempt.
 */
export interface PersistDelegateSessionInput {
  delegateId: string;
  bytes: number;
  writeMembership: () => Promise<unknown>;
  storeClaims: () => Promise<unknown>;
  log?: (message: string, fields: Record<string, unknown>) => void;
}

export function signInUnavailable(): functions.https.HttpsError {
  return new functions.https.HttpsError(
    "internal",
    "Sign-in is temporarily unavailable.",
    {reason: "unavailable"},
  );
}

// The code only, never the error text (it can echo the uid, phone or claims;
// same rule as TAS-466 / TAS-486 in delegate_login.ts).
function errorFields(error: unknown): {code: string} {
  return {code: String((error as {code?: unknown})?.code ?? "")};
}

export async function persistDelegateSession(input: PersistDelegateSessionInput): Promise<void> {
  const log = input.log ?? ((message, fields) => console.error(message, fields));
  try {
    await input.writeMembership();
  } catch (error) {
    log("delegateLoginV2 membership write failed", {
      delegateId: input.delegateId,
      ...errorFields(error),
    });
    throw signInUnavailable();
  }
  try {
    // TAS-303: creates the Auth user on the first login so the claims are
    // stored on it, not only in this session's custom token.
    await input.storeClaims();
  } catch (error) {
    // TAS-674: a failed set leaves the stored user without (or with old)
    // claims, and the next ID token refresh drops or keeps stale ids.
    log("delegateLoginV2 claims update failed", {
      delegateId: input.delegateId,
      bytes: input.bytes,
      ...errorFields(error),
    });
    throw signInUnavailable();
  }
}
