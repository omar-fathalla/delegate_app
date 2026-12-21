import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {OTP_ENFORCEMENT_DOC, extractNationalId, extractPhone, normalizePhone, phoneQueryVariants} from "./delegate_login_logic";
import {applyPhoneChangeRevokes, parseRevokeOnPhoneChange} from "./phone_change_revoke";
import {callerDelegateId} from "./caller_delegate_id";
import {
  Denial,
  OwnDelegateDoc,
  PHONE_CHANGE_COLLECTION,
  PHONE_CHANGE_TTL_MS,
  dayKey,
  PHONE_CHANGE_PROBE_CLAIM,
  decideConfirm,
  decideProbeToken,
  decideRequest,
  delegatePatch,
  isDelegateToken,
  isDenial,
  maskPhone,
  nextClaims,
  ownDocs,
  parseRequest,
  profileChangedSince,
  withinConfirmWindow,
  isProbeUid,
  lookupPhones,
  probeUidFor,
  siblingAuthUids,
  siblingClaims,
  toE164,
} from "./delegate_phone_change_logic";

/**
 * TAS-112: a delegate changes its own phone number with an OTP on the new
 * number. The rules keep phoneNumber closed for delegates; these callables
 * write it with the Admin SDK.
 *
 *   firebase deploy --project <id> --only \
 *     functions:tashil-mobile-notifications:requestDelegatePhoneChange,functions:tashil-mobile-notifications:confirmDelegatePhoneChange
 */
const REGION = "us-central1";
const AUDIT = "delegate_profile_audit_logs";

function fail(d: Denial): never {
  throw new functions.https.HttpsError(d.code, d.message, {reason: d.reason});
}

function requireDelegate(context: functions.https.CallableContext): {uid: string; token: Record<string, unknown>} {
  if (!context.auth) {
    fail({code: "unauthenticated", reason: "not_signed_in", message: "Sign in required."});
  }
  const token = context.auth.token as unknown as Record<string, unknown>;
  if (!isDelegateToken(token)) {
    fail({code: "permission-denied", reason: "not_delegate", message: "Delegates only."});
  }
  return {uid: context.auth.uid, token};
}

async function findDelegateDocsByPhones(phones: string[]): Promise<admin.firestore.QueryDocumentSnapshot[]> {
  const db = admin.firestore();
  const out = new Map<string, admin.firestore.QueryDocumentSnapshot>();
  const values = Array.from(new Set(phones)).slice(0, 30);
  for (let i = 0; i < values.length; i += 10) {
    const chunk = values.slice(i, i + 10);
    for (const field of ["phoneNumber", "phone"]) {
      const snap = await db.collectionGroup("delegates").where(field, "in", chunk).limit(50).get();
      for (const d of snap.docs) out.set(d.ref.path, d);
    }
  }
  return Array.from(out.values());
}

function toOwn(d: admin.firestore.QueryDocumentSnapshot): OwnDelegateDoc {
  const data = d.data() as Record<string, unknown>;
  return {path: d.ref.path, id: d.id, phone: extractPhone(data), nationalId: extractNationalId(data)};
}

async function phoneTaken(uid: string, ownPaths: Set<string>, newPhone: string): Promise<{
  otherDelegate: boolean;
  staff: boolean;
}> {
  const variants = phoneQueryVariants(newPhone);
  const delegates = await findDelegateDocsByPhones(variants);
  const otherDelegate = delegates.some((d) => !ownPaths.has(d.ref.path));
  const users = await admin.firestore().collection("users")
    .where("phoneNumber", "in", variants.slice(0, 10)).limit(5).get();
  const staff = users.docs.some((d) => d.id !== uid);
  return {otherDelegate, staff};
}

function authCode(error: unknown): string {
  const e = error as {code?: unknown; errorInfo?: {code?: unknown}};
  return String(e?.code ?? e?.errorInfo?.code ?? "");
}

/**
 * TAS-1005: puts the new number on the probe user phchg_<uid> (created or
 * updated), so the app can receive the code under the sign-up lock. A probe
 * of another delegate that is past its TTL gives the number up; anything
 * else holding it means the number is taken. Logs never carry the number.
 */
async function upsertProbe(uid: string, e164: string, expiresAtMs: number): Promise<string> {
  const auth = admin.auth();
  const probeUid = probeUidFor(uid);
  const claims = {[PHONE_CHANGE_PROBE_CLAIM]: true, owner: uid, expiresAtMs};
  const write = async (): Promise<void> => {
    try {
      // Fresh claims first, so the probe never holds the new number with an
      // old (stale-looking) expiry.
      await auth.setCustomUserClaims(probeUid, claims);
      await auth.updateUser(probeUid, {phoneNumber: e164, disabled: false});
    } catch (error) {
      if (authCode(error) !== "auth/user-not-found") throw error;
      await auth.createUser({uid: probeUid, phoneNumber: e164});
      try {
        await auth.setCustomUserClaims(probeUid, claims);
      } catch (again) {
        // Never leave a probe holding a number without its claims.
        await auth.deleteUser(probeUid).catch(() => undefined);
        throw again;
      }
    }
  };
  try {
    await write();
  } catch (error) {
    if (authCode(error) !== "auth/phone-number-already-exists") throw error;
    const holder = await auth.getUserByPhoneNumber(e164);
    const hc = (holder.customClaims || {}) as Record<string, unknown>;
    // A probe past its TTL, or one left without claims, gives the number up.
    const stale = isProbeUid(holder.uid) && Number(hc.expiresAtMs || 0) < Date.now();
    if (!stale) {
      fail({code: "already-exists", reason: "phone_taken", message: "This number belongs to another account."});
    }
    await auth.deleteUser(holder.uid);
    await write();
  }
  return probeUid;
}

async function deleteProbe(uid: string): Promise<void> {
  try {
    await admin.auth().deleteUser(probeUidFor(uid));
  } catch (error) {
    if (authCode(error) !== "auth/user-not-found") throw error;
  }
}

/**
 * TAS-1024: sessions minted before TAS-1030 carry the phones claim in the
 * custom token itself, which wins over setCustomUserClaims on refresh, so
 * after a change their token still lists the old number. The stored claims
 * carry the new one; ownership still comes from the token ids.
 */
async function loadOwn(
  uid: string,
  token: Record<string, unknown>,
  stored: Record<string, unknown>,
): Promise<admin.firestore.QueryDocumentSnapshot[]> {
  const found = await findDelegateDocsByPhones(lookupPhones(token, stored));
  const keep = new Set(ownDocs(uid, token, found.map(toOwn)).map((d) => d.path));
  return found.filter((d) => keep.has(d.ref.path));
}

export const requestDelegatePhoneChange = functions
  .region(REGION)
  .runWith({timeoutSeconds: 30, memory: "256MB"})
  .https.onCall(async (data: unknown, context) => {
    const {uid, token} = requireDelegate(context);
    const parsed = parseRequest(data);
    if (isDenial(parsed)) fail(parsed);

    const db = admin.firestore();
    const stored = ((await admin.auth().getUser(uid)).customClaims || {}) as Record<string, unknown>;
    const own = await loadOwn(uid, token, stored);
    const ownPaths = new Set(own.map((d) => d.ref.path));
    const taken = await phoneTaken(uid, ownPaths, parsed.newPhone);

    const now = Date.now();
    const ref = db.collection(PHONE_CHANGE_COLLECTION).doc(uid);
    const prev = (await ref.get()).data() || {};
    const today = dayKey(now);
    const requestsToday = prev.day === today ? Number(prev.requestsToday || 0) : 0;

    const decision = decideRequest({
      parsed,
      own: own.map(toOwn),
      otherDelegateWithPhone: taken.otherDelegate,
      staffWithPhone: taken.staff,
      requestsToday,
    });
    if (isDenial(decision)) {
      console.warn("requestDelegatePhoneChange denied", {uid, reason: decision.reason});
      fail(decision);
    }

    const expiresAtMs = now + PHONE_CHANGE_TTL_MS;
    // TAS-1005: builds that verify on a second FirebaseApp ask for a probe.
    // Older builds verify on the delegate user itself (works only while
    // sign-up is open), so they get no probe and nothing changes for them.
    const d = (typeof data === "object" && data !== null ? data : {}) as Record<string, unknown>;
    const probeUid = d.probe === true ?
      await upsertProbe(uid, toE164(parsed.newPhone), expiresAtMs) :
      null;
    await ref.set({
      uid,
      newPhone: parsed.newPhone,
      status: "pending",
      day: today,
      requestsToday: requestsToday + 1,
      expiresAt: admin.firestore.Timestamp.fromMillis(expiresAtMs),
      createdAt: admin.firestore.Timestamp.fromMillis(now),
      probeUid,
      // TAS-967: a late confirm checks the profile still has this number.
      oldPhone: normalizePhone(extractPhone(own[0].data() as Record<string, unknown>)),
    });
    return {ok: true, e164: toE164(parsed.newPhone), expiresInSeconds: PHONE_CHANGE_TTL_MS / 1000};
  });

export const confirmDelegatePhoneChange = functions
  .region(REGION)
  .runWith({timeoutSeconds: 30, memory: "256MB"})
  .https.onCall(async (data: unknown, context) => {
    const {uid, token} = requireDelegate(context);
    const db = admin.firestore();
    const ref = db.collection(PHONE_CHANGE_COLLECTION).doc(uid);
    const pendingSnap = await ref.get();
    const p = pendingSnap.data();
    const pending = p ? {
      newPhone: String(p.newPhone || ""),
      status: String(p.status || ""),
      expiresAtMs: p.expiresAt instanceof admin.firestore.Timestamp ? p.expiresAt.toMillis() : 0,
      createdAtMs: p.createdAt instanceof admin.firestore.Timestamp ? p.createdAt.toMillis() : 0,
      probeUid: typeof p.probeUid === "string" ? p.probeUid : "",
      oldPhone: typeof p.oldPhone === "string" ? p.oldPhone : "",
    } : null;

    const before = ((await admin.auth().getUser(uid)).customClaims || {}) as Record<string, unknown>;
    const own = await loadOwn(uid, token, before);
    const ownPaths = new Set(own.map((d) => d.ref.path));
    const taken = pending?.newPhone ?
      await phoneTaken(uid, ownPaths, pending.newPhone) :
      {otherDelegate: false, staff: false};

    // TAS-967: before the number goes on Auth (probe path), so a refusal
    // never leaves Auth and the profile on different numbers.
    if (own.length === 0) {
      fail({code: "failed-precondition", reason: "no_profile", message: "Your delegate profile was not found."});
    }
    if (profileChangedSince(pending, own.map((x) => extractPhone(x.data() as Record<string, unknown>)))) {
      console.warn("confirmDelegatePhoneChange denied", {uid, reason: "profile_changed"});
      fail({code: "failed-precondition", reason: "profile_changed", message: "Your number was changed by your company. Start again."});
    }

    const d = (typeof data === "object" && data !== null ? data : {}) as Record<string, unknown>;
    const probeIdToken = typeof d.probeIdToken === "string" ? d.probeIdToken : "";
    let decision: {ok: true; newPhone: string};
    if (pending?.probeUid && (probeIdToken || pending.status === "probe_verified")) {
      decision = await confirmWithProbe(uid, ref, pending, probeIdToken, taken);
    } else {
      const user = await admin.auth().getUser(uid);
      const old = decideConfirm({
        pending,
        authPhoneE164: user.phoneNumber,
        nowMs: Date.now(),
        otherDelegateWithPhone: taken.otherDelegate,
        staffWithPhone: taken.staff,
      });
      if (isDenial(old)) {
        console.warn("confirmDelegatePhoneChange denied", {uid, reason: old.reason});
        fail(old);
      }
      decision = old;
    }

    const newPhone = decision.newPhone;
    const oldPhone = extractPhone(own[0].data() as Record<string, unknown>);
    // TAS-967 (Grok note 4): claims first. If they fail, the request is
    // still open and a retry finishes it; after the copies are written the
    // session keeps finding them by the new phones.
    // Claims do not change between the read above and here (only the
    // phone number on the Auth user does).
    const claims = nextClaims(before, newPhone);
    await admin.auth().setCustomUserClaims(uid, claims);

    const userRef = db.collection("users").doc(uid);
    // TAS-967: one writer. Two confirms at once (the sheet and the profile
    // retry) write the copies and the audit once; the second one sees done.
    await db.runTransaction(async (tx) => {
      const cur = await tx.get(ref);
      const status = String(cur.get("status") || "");
      if (status === "done" && String(cur.get("newPhone") || "") === newPhone) return false;
      if (status !== "pending" && status !== "probe_verified") {
        fail({code: "not-found", reason: "no_request", message: "Start the phone change again."});
      }
      const userExists = (await tx.get(userRef)).exists;
      for (const d of own) {
        tx.update(d.ref, {
          ...delegatePatch(d.data() as Record<string, unknown>, newPhone),
          updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          phoneChangedAt: admin.firestore.FieldValue.serverTimestamp(),
        });
      }
      if (userExists) {
        tx.set(userRef, {phoneNumber: newPhone, updatedAt: admin.firestore.FieldValue.serverTimestamp()}, {merge: true});
      }
      tx.set(ref, {status: "done", doneAt: admin.firestore.FieldValue.serverTimestamp()}, {merge: true});
      tx.set(db.collection(AUDIT).doc(), {
        type: "delegate_phone_change_otp",
        // TAS-541: the delegate doc id, not the Auth uid (dlg_<hash> on new builds).
        delegateUid: callerDelegateId(uid, token),
        authUid: uid,
        paths: own.map((x) => x.ref.path),
        oldPhoneMasked: maskPhone(oldPhone),
        newPhoneMasked: maskPhone(newPhone),
        at: admin.firestore.FieldValue.serverTimestamp(),
      });
      return true;
    });
    const allIds = [...siblingIds(token), ...own.map((x) => x.id)];
    const siblingFailures = await updateSiblingClaims(uid, allIds, newPhone);
    if (siblingFailures > 0) {
      // TAS-1030 (Grok): a trace to follow up; the change itself is done.
      await ref.set({siblingClaimsPending: siblingFailures}, {merge: true});
    }
    // TAS-1024: a session minted before TAS-1030 still carries the old
    // phones (custom token claims), which rules use to read delegate docs.
    // Builds that ask get a fresh custom token (no developer claims, so it
    // reads the stored ones) and sign in with it.
    let sessionToken: string | undefined;
    if (d.renewSession === true) {
      try {
        // TAS-1030: no developer claims; the new session reads the stored ones.
        sessionToken = await admin.auth().createCustomToken(uid);
      } catch (error) {
        // The change is done; the app falls back to a token refresh.
        console.error("confirmDelegatePhoneChange session token failed", {uid, code: authCode(error)});
      }
    }
    const renewed = sessionToken !== undefined;
    // TAS-1036: behind a flag, before the return (the app signs in with the
    // session token after it, so the new session is not revoked).
    const revokes = await applyPhoneChangeRevokes({
      revokeRefreshTokens: (u) => admin.auth().revokeRefreshTokens(u),
      storedClaims: async (u) => {
        try {
          return ((await admin.auth().getUser(u)).customClaims || {}) as Record<string, unknown>;
        } catch (error) {
          if (authCode(error) === "auth/user-not-found") return null;
          throw error;
        }
      },
    }, {
      enabled: await readRevokeOnPhoneChange(),
      callerUid: uid,
      sessionTokenMinted: renewed,
      siblingUids: siblingAuthUids(uid, allIds),
    });
    if (revokes.callerRevoked) {
      // TAS-1036 (Grok): tokensValidAfterTime has second precision; the app
      // signs in with the session token after this, so start that in the
      // next second.
      await new Promise((r) => setTimeout(r, 1050 - (Date.now() % 1000)));
    }
    if (revokes.failures > 0) {
      console.error("confirmDelegatePhoneChange revoke failed", {uid, failures: revokes.failures});
      await ref.set({revokePending: revokes.failures}, {merge: true});
    }
    console.log("confirmDelegatePhoneChange done", {uid, copies: own.length, renewed, revoked: revokes.callerRevoked});
    return {
      ok: true,
      phoneNumber: newPhone,
      copies: own.length,
      ...(sessionToken ? {sessionToken} : {}),
      ...(revokes.callerRevoked ? {revoked: true} : {}),
    };
  });

/**
 * TAS-1030: the other Auth uid of this delegate keeps its stored phones
 * otherwise, and a device on it keeps reading by the old number. Best
 * effort: the change itself is done.
 */
async function updateSiblingClaims(uid: string, ids: string[], newPhone: string): Promise<number> {
  let failures = 0;
  for (const sibling of siblingAuthUids(uid, ids)) {
    try {
      const user = await admin.auth().getUser(sibling);
      const next = siblingClaims((user.customClaims || {}) as Record<string, unknown>, newPhone);
      if (next) await admin.auth().setCustomUserClaims(sibling, next);
    } catch (error) {
      if (authCode(error) === "auth/user-not-found") continue;
      failures += 1;
      console.error("confirmDelegatePhoneChange sibling claims failed", {uid, code: authCode(error)});
    }
  }
  return failures;
}

async function readRevokeOnPhoneChange(): Promise<boolean> {
  try {
    const snap = await admin.firestore().doc(OTP_ENFORCEMENT_DOC).get();
    return parseRevokeOnPhoneChange(snap.exists ? snap.data() : null);
  } catch (error) {
    // Off when the flag cannot be read: nobody is signed out by surprise.
    console.error("confirmDelegatePhoneChange revoke flag read failed");
    return false;
  }
}

function siblingIds(token: Record<string, unknown>): string[] {
  const ids: string[] = [];
  if (typeof token.delegateId === "string") ids.push(token.delegateId);
  if (Array.isArray(token.delegateIds)) {
    for (const v of token.delegateIds) if (typeof v === "string") ids.push(v);
  }
  return ids;
}

/**
 * TAS-1005: confirm with the probe user's ID token. The token is checked
 * once and the request marked probe_verified in a transaction; then the
 * probe is deleted and the number goes on the delegate's Auth user. A retry
 * while probe_verified (a step after the check failed) continues without
 * the token.
 */
async function confirmWithProbe(
  uid: string,
  ref: admin.firestore.DocumentReference,
  pending: {newPhone: string; status: string; expiresAtMs: number; createdAtMs: number; oldPhone: string},
  probeIdToken: string,
  taken: {otherDelegate: boolean; staff: boolean},
): Promise<{ok: true; newPhone: string}> {
  if (pending.status !== "pending" && pending.status !== "probe_verified") {
    fail({code: "not-found", reason: "no_request", message: "Start the phone change again."});
  }
  // TAS-967: probe_verified means the token was already checked, so a retry
  // after a failed step may finish past the TTL.
  if (!withinConfirmWindow(pending, Date.now(), pending.status === "probe_verified")) {
    fail({code: "failed-precondition", reason: "expired", message: "The request expired. Start again."});
  }
  if (taken.otherDelegate || taken.staff) {
    fail({code: "already-exists", reason: "phone_taken", message: "This number belongs to another account."});
  }
  if (pending.status === "pending") {
    let decoded: Record<string, unknown> | null = null;
    try {
      decoded = (await admin.auth().verifyIdToken(probeIdToken)) as unknown as Record<string, unknown>;
    } catch (error) {
      console.warn("confirmDelegatePhoneChange probe token invalid", {uid, code: authCode(error)});
      decoded = null;
    }
    const check = decideProbeToken({decoded, callerUid: uid, pending});
    if (isDenial(check)) {
      console.warn("confirmDelegatePhoneChange probe refused", {uid, reason: check.reason});
      fail(check);
    }
    await admin.firestore().runTransaction(async (tx) => {
      const cur = await tx.get(ref);
      const status = String(cur.get("status") || "");
      if (status !== "pending" && status !== "probe_verified") {
        fail({code: "not-found", reason: "no_request", message: "Start the phone change again."});
      }
      tx.update(ref, {status: "probe_verified", probeVerifiedAt: admin.firestore.FieldValue.serverTimestamp()});
    });
  }
  await deleteProbe(uid);
  try {
    await admin.auth().updateUser(uid, {phoneNumber: toE164(pending.newPhone)});
  } catch (error) {
    if (authCode(error) === "auth/phone-number-already-exists") {
      fail({code: "already-exists", reason: "phone_taken", message: "This number belongs to another account."});
    }
    throw error;
  }
  return {ok: true, newPhone: pending.newPhone};
}
