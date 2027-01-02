import {createHash} from "crypto";
import {FieldValue, getFirestore, Timestamp, Transaction} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {phoneQueryVariants} from "./delegate_login_logic";
import {messageSecrets, sendOnFirst, sendPhoneMessage} from "./message_providers";
import {
  CodeVerdict, cleanCode, hashPhoneCode, inviteChannel, inviteCodeText, inviteMobile, isPhoneInvite, judgeCode,
  newCodeSalt, newPhoneCode, PHONE_CODE_COLLECTION, PHONE_CODE_TTL_MS, PhoneChannel, phoneChannelOrder, toE164,
} from "./phone_invite_logic";
import {inviteWasClaimed} from "./staff_accounts_logic";
import {takeStaffRate} from "./staff_rate";

/** TAS-1192: codes to a phone, and the invite message itself. */

function fail(code: functions.https.FunctionsErrorCode, reason: string): never {
  throw new functions.https.HttpsError(code, reason, {reason});
}

export const inviteCodeKey = (inviteId: string) => `invite_${inviteId}`;
export const resetCodeKey = (uid: string) => `reset_${uid}`;

const millis = (v: unknown): number => {
  const t = v as {toMillis?: () => number} | undefined;
  return typeof t?.toMillis === "function" ? t.toMillis() : 0;
};

/** Another users doc holds this mobile (any role, like createStaffUser). */
export async function phoneTaken(mobile: string, uid = "", tx?: Transaction): Promise<boolean> {
  const users = getFirestore().collection("users");
  const variants = phoneQueryVariants(mobile).slice(0, 10);
  const snaps = await Promise.all(["phoneNumber", "phone"].map((field) => {
    const q = users.where(field, "in", variants).limit(5);
    return tx ? tx.get(q) : q.get();
  }));
  return snaps.some((s) => s.docs.some((d) => d.id !== uid));
}

/** Makes a code for [key], stores only its hash, and returns the code to send. */
export async function createPhoneCode(key: string, mobile: string): Promise<string> {
  const code = newPhoneCode();
  const salt = newCodeSalt();
  await getFirestore().collection(PHONE_CODE_COLLECTION).doc(key).set({
    salt, hash: hashPhoneCode(salt, mobile, code), attempts: 0,
    expiresAt: Timestamp.fromMillis(Date.now() + PHONE_CODE_TTL_MS),
    updatedAt: FieldValue.serverTimestamp(),
  }, {merge: true});
  return code;
}

/**
 * Checks a typed code; a wrong one costs an attempt. With [consume] a right
 * code works once; without it the code stays usable until it expires, so the
 * invite page can retry after a failed step.
 */
export async function checkPhoneCode(key: string, mobile: string, raw: unknown, consume: boolean): Promise<CodeVerdict> {
  const ref = getFirestore().collection(PHONE_CODE_COLLECTION).doc(key);
  const code = cleanCode(raw);
  return getFirestore().runTransaction(async (tx) => {
    const d = (await tx.get(ref)).data();
    const verdict = judgeCode(d ? {salt: d.salt, hash: d.hash, attempts: d.attempts, expiresAtMs: millis(d.expiresAt)} : null,
      mobile, code, Date.now());
    if (verdict === "code_wrong") tx.update(ref, {attempts: FieldValue.increment(1)});
    if (verdict === "ok" && consume) tx.delete(ref);
    return verdict;
  });
}

/**
 * The account made after a right code. claimInvite accepts only this uid, so
 * an account someone made in the browser with the internal email cannot claim.
 */
export async function recordVerifiedUid(inviteId: string, uid: string): Promise<void> {
  await getFirestore().collection(PHONE_CODE_COLLECTION).doc(inviteCodeKey(inviteId))
    .set({verifiedUid: uid, updatedAt: FieldValue.serverTimestamp()}, {merge: true});
}

/**
 * requestInviteCode (public, App Check): sends a 6-digit code to the phone of
 * a pending WhatsApp / SMS invite. The link alone can be forwarded, so the
 * account is made only for someone who also holds the phone.
 * 5 codes an hour per invite and per phone.
 */
export const requestInviteCode = functions.region("us-central1")
  .runWith({timeoutSeconds: 30, memory: "256MB", enforceAppCheck: true, secrets: messageSecrets()})
  .https.onCall(async (data: unknown) => {
    const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
    const inviteId = typeof p.inviteId === "string" ? p.inviteId.trim() : "";
    if (!inviteId || inviteId.length > 200 || inviteId.includes("/")) fail("invalid-argument", "invalid_input");
    const snap = await getFirestore().collection("invites").doc(inviteId).get();
    const inv = snap.data() as Record<string, unknown> | undefined;
    if (!inv) fail("failed-precondition", "invite_not_found");
    await takeStaffRate(`invite_code_${inviteId}`);
    if (inviteWasClaimed(inv)) fail("failed-precondition", "invite_already_claimed");
    if (inv.status !== "pending") fail("failed-precondition", "invite_not_pending");
    if (millis(inv.expiresAt) <= Date.now()) fail("failed-precondition", "invite_expired");
    const mobile = inviteMobile(inv);
    if (!isPhoneInvite(inv) || !mobile) fail("failed-precondition", "invite_invalid");
    if (await phoneTaken(mobile)) fail("failed-precondition", "phone_taken");
    await takeStaffRate(`code_phone_${createHash("sha256").update(mobile).digest("hex").slice(0, 32)}`);
    const code = await createPhoneCode(inviteCodeKey(inviteId), mobile);
    const company = typeof inv.companyName === "string" ? inv.companyName.trim() : "";
    const sent = await sendOnFirst(phoneChannelOrder(inviteChannel(inv)), {
      to: toE164(mobile), kind: "code", text: inviteCodeText(code, company), params: [code],
      key: `${inviteId}:${hashPhoneCode("send", mobile, code)}:${Date.now()}`,
    });
    if (!sent.result.ok) {
      console.warn("requestInviteCode: not sent", {inviteId, channel: sent.channel, reason: sent.result.reason, code: sent.result.code});
      fail("unavailable", sent.result.reason === "not_configured" ? "channel_not_ready" : "send_failed");
    }
    console.log("requestInviteCode sent", {inviteId, channel: sent.channel});
    return {sent: true, channel: sent.channel, expiresInSeconds: PHONE_CODE_TTL_MS / 1000};
  });

export const OUTBOUND_COLLECTION = "outbound_messages";

/**
 * sendOutboundMessage: sends one invite message queued by the web functions
 * (onInviteCreated / resendInvite, codebase `default`) and writes the outcome
 * on the invite as `delivery.state` (sent | failed | not_configured), where
 * the pending invites list reads it. Clients cannot write this collection.
 */
export const sendOutboundMessage = functions.region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB", secrets: messageSecrets()})
  .firestore.document(`${OUTBOUND_COLLECTION}/{messageId}`)
  .onCreate(async (snap, context) => {
    await deliverOutboundMessage(snap.ref, context.params.messageId as string);
  });

export async function deliverOutboundMessage(
  ref: FirebaseFirestore.DocumentReference, messageId: string,
): Promise<string> {
  const db = getFirestore();
  const inviteRefOf = (d: Record<string, unknown>) => db.collection("invites").doc(String(d.inviteId));
  // One sender per message: a repeated event finds it already taken.
  const job = await db.runTransaction(async (tx) => {
    const d = (await tx.get(ref)).data();
    if (!d || d.status !== "queued" || typeof d.inviteId !== "string" || !d.inviteId) return null;
    const inv = (await tx.get(inviteRefOf(d))).data();
    const current = inv?.status === "pending" && (inv.delivery as {messageId?: unknown} | undefined)?.messageId === messageId;
    tx.update(ref, {status: current ? "sending" : "skipped", updatedAt: FieldValue.serverTimestamp()});
    return current ? {d, inv: inv as Record<string, unknown>} : null;
  });
  if (!job) return "skipped";
  const channel = job.d.channel as PhoneChannel;
  const mobile = inviteMobile(job.inv);
  const result = !mobile || (channel !== "sms" && channel !== "whatsapp") ?
    {ok: false as const, reason: "rejected" as const, code: "bad_message"} :
    await sendPhoneMessage(channel, {
      to: toE164(mobile), kind: "invite", text: String(job.d.text ?? ""),
      params: Array.isArray(job.d.params) ? job.d.params.map(String) : [], key: messageId,
    }).catch((e) => {
      // Never leave the invite on "queued": the admin must see it failed.
      console.error("sendOutboundMessage error", {messageId, channel, name: (e as Error)?.name || ""});
      return {ok: false as const, reason: "unavailable" as const, code: "internal"};
    });
  const state = result.ok ? "sent" : result.reason === "not_configured" ? "not_configured" : "failed";
  await db.runTransaction(async (tx) => {
    const inv = await tx.get(inviteRefOf(job.d));
    tx.update(ref, {status: state, ...(result.ok ? {providerId: result.providerId} : {errorCode: result.code}),
      updatedAt: FieldValue.serverTimestamp()});
    // A resend may have replaced this message while it was being sent.
    if (inv.exists && (inv.get("delivery") as {messageId?: unknown} | undefined)?.messageId === messageId) {
      tx.update(inv.ref, {
        "delivery.state": state,
        "delivery.errorCode": result.ok ? FieldValue.delete() : result.code,
        "delivery.updatedAt": FieldValue.serverTimestamp(),
      });
    }
  });
  console.log("sendOutboundMessage", {messageId, channel, state});
  return state;
}
