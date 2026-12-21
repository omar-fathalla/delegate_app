import {getAuth, UserRecord} from "firebase-admin/auth";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {decideConfirmDelegateOtp} from "./delegate_login_logic";
import {DELEGATE_OTP_SESSIONS, decideOtpSession, parseOtpSession} from "./delegate_otp_session_logic";

/**
 * confirmDelegateOtp
 *
 * After the client proves the phone (reauthenticateWithCredential on the
 * custom-token delegate user, whose phone delegateLoginV2 linked, TAS-896),
 * this callable checks the open OTP session, the phone sign-in in the ID
 * token, and an Auth phoneNumber that matches the phones claim, then sets
 * otp_verified=true.
 *
 * Deploy with:
 *   firebase deploy --only functions:tashil-mobile-notifications:confirmDelegateOtp
 *
 * Does not deploy Firestore rules. Clients must call getIdToken(true) after a
 * successful response so rules see the updated claim.
 */
export const confirmDelegateOtp = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 15, memory: "256MB"})
  .https.onCall(async (_data, context) => {
    try {
      return await handleConfirmDelegateOtp(context);
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      console.error("confirmDelegateOtp failed");
      throw new functions.https.HttpsError(
        "internal",
        "Phone confirmation is temporarily unavailable.",
        {reason: "unavailable"},
      );
    }
  });

async function handleConfirmDelegateOtp(
  context: functions.https.CallableContext,
): Promise<{ok: true; otpVerified: true}> {
  if (!context.auth || !context.auth.uid) {
    throw new functions.https.HttpsError(
      "unauthenticated",
      "Sign in before confirming the phone.",
      {reason: "not_signed_in"},
    );
  }

  const uid = context.auth.uid;
  let user: UserRecord;
  try {
    user = await getAuth().getUser(uid);
  } catch (error) {
    console.error("confirmDelegateOtp getUser failed", uid);
    throw new functions.https.HttpsError(
      "unauthenticated",
      "Sign in before confirming the phone.",
      {reason: "not_signed_in"},
    );
  }

  const decision = decideConfirmDelegateOtp({
    authPhone: user.phoneNumber,
    claims: (user.customClaims || {}) as Record<string, unknown>,
  });

  if (!decision.ok) {
    const map: Record<string, {code: functions.https.FunctionsErrorCode; message: string}> = {
      not_signed_in: {
        code: "unauthenticated",
        message: "Sign in before confirming the phone.",
      },
      not_delegate: {
        code: "permission-denied",
        message: "Only a delegate session can confirm OTP.",
      },
      phone_not_linked: {
        code: "failed-precondition",
        message: "Link a phone number before confirming OTP.",
      },
      phone_mismatch: {
        code: "permission-denied",
        message: "The linked phone does not match this delegate.",
      },
    };
    const mapped = map[decision.reason];
    throw new functions.https.HttpsError(mapped.code, mapped.message, {
      reason: decision.reason,
    });
  }

  // TAS-896: the phone sign-in must come from the app's own login session
  // (delegate_otp_sessions/{uid}, written by delegateLoginV2), not from a
  // phone sign-in made outside it. Codes are ones older builds show as
  // "try again" (they map failed-precondition / permission-denied to
  // phone messages by code).
  const token = (context.auth.token || {}) as {auth_time?: unknown; firebase?: {sign_in_provider?: unknown}};
  const sessionRef = getFirestore().collection(DELEGATE_OTP_SESSIONS).doc(uid);
  let sessionData: Record<string, unknown> | undefined;
  try {
    sessionData = (await sessionRef.get()).data();
  } catch (error) {
    console.error("confirmDelegateOtp session read failed", uid);
    throw new functions.https.HttpsError(
      "internal",
      "Phone confirmation is temporarily unavailable.",
      {reason: "unavailable"},
    );
  }
  const session = decideOtpSession({
    session: parseOtpSession(sessionData),
    signInProvider: token.firebase?.sign_in_provider,
    authTime: token.auth_time,
    nowMs: Date.now(),
  });
  if (!session.ok) {
    console.warn("confirmDelegateOtp refused", {uid, reason: session.reason});
    throw new functions.https.HttpsError(
      "aborted",
      "Sign in again to confirm the phone.",
      {reason: session.reason},
    );
  }

  try {
    await getAuth().setCustomUserClaims(uid, decision.nextClaims);
  } catch (error) {
    console.error("confirmDelegateOtp claims update failed", uid);
    throw new functions.https.HttpsError(
      "internal",
      "Phone confirmation is temporarily unavailable.",
      {reason: "unavailable"},
    );
  }

  if (!session.alreadyConsumed) {
    // After the claims only: a failed claims write leaves the session open,
    // so the app can retry with the same phone sign-in.
    try {
      await sessionRef.update({
        consumedAuthTime: session.authTime,
        consumedAt: FieldValue.serverTimestamp(),
      });
    } catch (error) {
      console.error("confirmDelegateOtp session close failed", uid);
    }
  }

  console.log("confirmDelegateOtp success", {uid});
  return {ok: true, otpVerified: true};
}
