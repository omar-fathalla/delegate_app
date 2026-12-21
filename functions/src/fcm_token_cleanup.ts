/**
 * TAS-80: tokens FCM reports as dead (app uninstalled, token rotated) stayed in
 * fcm_tokens/{uid} forever, so every later push to that user failed the same
 * way. Delete the doc when FCM says its token is dead, but only if the doc
 * still holds that exact token (a new login may have written a fresh one).
 *
 * TAS-258: a user can have several devices. The app writes one doc per
 * install at fcm_tokens/{uid}/devices/{deviceId} and keeps writing the legacy
 * fcm_tokens/{uid} doc (old app versions write only the legacy doc).
 * tokensForUser() reads both; each token carries the docs that hold it, so a
 * dead token is pruned from the right doc(s) only.
 *
 * TAS-1090: from firebase_messaging 17 the app registers by Firebase
 * Installation ID and saves it as `fid` in its device doc (old app versions
 * keep writing `token`). A target is a token or a FID; each is sent with its
 * own field, and a dead FID is pruned like a dead token. FID sends go through
 * firebase-admin 14 (`fcm_fid_messaging.ts`).
 */
import type * as admin from "firebase-admin";
import {FidMessaging, fidMessaging} from "./fcm_fid_messaging";

const DEAD_TOKEN_CODES = new Set([
  "messaging/registration-token-not-registered",
  "messaging/invalid-registration-token",
  "messaging/installation-id-not-registered",
]);

/** FCM's limit for one sendEachForMulticast call. */
export const MULTICAST_LIMIT = 500;

export function isDeadTokenError(err: unknown): boolean {
  const code = (err as {code?: unknown} | null)?.code;
  return typeof code === "string" && DEAD_TOKEN_CODES.has(code);
}

/** Which field a push target is sent with, and stored in. */
export type TargetKind = "token" | "fid";

/**
 * One push target: a registration token or a Firebase Installation ID
 * ([kind]; the value is in [token] either way) and the docs that hold it.
 */
export interface UserToken {
  uid: string;
  token: string;
  kind?: TargetKind;
  refs: admin.firestore.DocumentReference[];
}

const kindOf = (t: {kind?: TargetKind}): TargetKind => t.kind ?? "token";
const keyOf = (t: {token: string; kind?: TargetKind}) => `${kindOf(t)}:${t.token}`;

function legacyRef(db: admin.firestore.Firestore, uid: string) {
  return db.collection("fcm_tokens").doc(uid);
}

function tokenOf(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/**
 * Unique tokens of [uid]: every fcm_tokens/{uid}/devices/* doc plus the legacy
 * fcm_tokens/{uid}.token. When the legacy doc holds the same token as a device
 * doc, the token is listed once with both refs.
 */
export async function tokensForUser(
  db: admin.firestore.Firestore,
  uid: string,
): Promise<UserToken[]> {
  if (!uid) return [];
  const legacy = legacyRef(db, uid);
  const [devices, legacySnap] = await Promise.all([
    legacy.collection("devices").get(),
    legacy.get(),
  ]);
  const byToken = new Map<string, UserToken>();
  const add = (token: string, kind: TargetKind, ref: admin.firestore.DocumentReference) => {
    if (!token) return;
    const key = keyOf({token, kind});
    const cur = byToken.get(key);
    if (cur) cur.refs.push(ref);
    else byToken.set(key, {uid, token, kind, refs: [ref]});
  };
  for (const doc of devices.docs) {
    const fid = tokenOf(doc.get("fid"));
    if (fid) add(fid, "fid", doc.ref);
    else add(tokenOf(doc.get("token")), "token", doc.ref);
  }
  if (legacySnap.exists) add(tokenOf(legacySnap.get("token")), "token", legacy);
  return Array.from(byToken.values());
}

/** tokensForUser for many users; a token shared by two users is sent once. */
export async function tokensForUsers(
  db: admin.firestore.Firestore,
  uids: string[],
): Promise<UserToken[]> {
  const lists = await Promise.all(Array.from(new Set(uids)).map((uid) => tokensForUser(db, uid)));
  const seen = new Set<string>();
  const out: UserToken[] = [];
  for (const t of lists.flat()) {
    const key = keyOf(t);
    if (seen.has(key)) continue;
    seen.add(key);
    out.push(t);
  }
  return out;
}

/**
 * Deletes each doc in [refs] (default: the legacy fcm_tokens/{uid}) that still
 * holds [token] in its [kind] field. Returns true if anything was deleted.
 */
export async function pruneDeadToken(
  db: admin.firestore.Firestore,
  uid: string,
  token: string,
  refs?: admin.firestore.DocumentReference[],
  kind: TargetKind = "token",
): Promise<boolean> {
  if (!uid || !token) return false;
  const targets = refs && refs.length ? refs : [legacyRef(db, uid)];
  return db.runTransaction(async (tx) => {
    const snaps = await Promise.all(targets.map((r) => tx.get(r)));
    let deleted = false;
    snaps.forEach((snap, i) => {
      if (!snap.exists || snap.get(kind) !== token) return;
      tx.delete(targets[i]);
      deleted = true;
    });
    return deleted;
  });
}

/**
 * Sends one message to one user's token. A dead token is pruned and the call
 * returns false instead of throwing; any other error is rethrown.
 */
export async function sendToUserToken(
  db: admin.firestore.Firestore,
  messaging: Pick<admin.messaging.Messaging, "send">,
  uid: string,
  message: admin.messaging.TokenMessage,
  refs?: admin.firestore.DocumentReference[],
): Promise<boolean> {
  try {
    await messaging.send(message);
    return true;
  } catch (err) {
    if (!isDeadTokenError(err)) throw err;
    const pruned = await pruneDeadToken(db, uid, message.token, refs);
    console.log(`FCM token for ${uid} is dead; pruned=${pruned}`);
    return false;
  }
}

/**
 * Sends one message to one target (token or FID). A dead target is pruned
 * and the call returns false instead of throwing; any other error is rethrown.
 */
export async function sendToUserTarget(
  db: admin.firestore.Firestore,
  messaging: Pick<PushMessaging, "send" | "fid">,
  target: UserToken,
  message: PushPayload,
): Promise<boolean> {
  const kind = kindOf(target);
  try {
    if (kind === "fid") {
      await (messaging.fid ?? fidMessaging()).send({...message, fid: target.token});
    } else {
      await messaging.send({...message, token: target.token});
    }
    return true;
  } catch (err) {
    if (!isDeadTokenError(err)) throw err;
    const pruned = await pruneDeadToken(db, target.uid, target.token, target.refs, kind);
    console.log(`FCM ${kind} for ${target.uid} is dead; pruned=${pruned}`);
    return false;
  }
}

/** After sendEachForMulticast: prunes every recipient whose token is dead. */
export async function pruneDeadFromMulticast(
  db: admin.firestore.Firestore,
  recipients: Array<{uid: string; token: string; kind?: TargetKind; refs?: admin.firestore.DocumentReference[]}>,
  response: {responses: Array<{success: boolean; error?: unknown}>},
): Promise<number> {
  let pruned = 0;
  for (let i = 0; i < response.responses.length && i < recipients.length; i++) {
    const r = response.responses[i];
    if (r.success || !isDeadTokenError(r.error)) continue;
    const {uid, token, refs} = recipients[i];
    if (await pruneDeadToken(db, uid, token, refs, kindOf(recipients[i]))) pruned++;
  }
  return pruned;
}

/**
 * firebase-admin 13 messaging for tokens; [fid] (firebase-admin 14) for FIDs,
 * loaded on first use when not given (tests pass a fake).
 */
export type PushMessaging = Pick<admin.messaging.Messaging, "send" | "sendEachForMulticast"> & {
  fid?: FidMessaging;
};

/** A push without its target (token / FID are added per device). */
export type PushPayload = Omit<admin.messaging.MulticastMessage, "tokens" | "fids">;

/**
 * Sends [message] (no token) to every target with sendEachForMulticast, in
 * chunks of 500, and prunes dead tokens. Tokens go to firebase-admin 13,
 * FIDs to firebase-admin 14; responses are matched to targets in that order.
 * Returns the number delivered.
 */
export async function sendMulticastAndPrune(
  db: admin.firestore.Firestore,
  messaging: Pick<PushMessaging, "sendEachForMulticast" | "fid">,
  targets: UserToken[],
  message: PushPayload,
): Promise<number> {
  let delivered = 0;
  for (let i = 0; i < targets.length; i += MULTICAST_LIMIT) {
    const slice = targets.slice(i, i + MULTICAST_LIMIT);
    const tokens = slice.filter((t) => kindOf(t) === "token");
    const fids = slice.filter((t) => kindOf(t) === "fid");
    const responses: Array<{success: boolean; error?: unknown}> = [];
    if (tokens.length) {
      const res = await messaging.sendEachForMulticast({...message, tokens: tokens.map((t) => t.token)});
      responses.push(...res.responses);
    }
    if (fids.length) {
      const res = await (messaging.fid ?? fidMessaging())
        .sendEachForMulticast({...message, fids: fids.map((t) => t.token)});
      responses.push(...res.responses);
    }
    delivered += responses.filter((r) => r.success).length;
    await pruneDeadFromMulticast(db, [...tokens, ...fids], {responses});
  }
  return delivered;
}

/**
 * Sends [message] to every device of one user. One target: messaging.send,
 * exactly as before (other errors are rethrown). Several: sendEachForMulticast.
 * Returns the number of devices reached.
 */
export async function sendToUserTokens(
  db: admin.firestore.Firestore,
  messaging: PushMessaging,
  targets: UserToken[],
  message: PushPayload,
): Promise<number> {
  if (targets.length === 0) return 0;
  if (targets.length === 1) {
    const ok = await sendToUserTarget(db, messaging, targets[0], message);
    return ok ? 1 : 0;
  }
  return sendMulticastAndPrune(db, messaging, targets, message);
}
