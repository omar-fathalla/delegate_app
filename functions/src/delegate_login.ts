import * as admin from "firebase-admin";
import {logAppCheck} from "./app_check_log";
import * as functions from "firebase-functions/v1";
import {moveDelegatePhone, storeDelegateClaims} from "./ensure_auth_user";
import {unbindScopeKeys} from "./device_unbind_notify_logic";
import {
  DelegateCandidate,
  OTP_ENFORCEMENT_DOC,
  DELEGATE_MEMBERSHIPS_COLLECTION,
  buildCompactDelegateClaims,
  buildDelegateMembership,
  candidateFromDelegateDoc,
  clearedRateLimit,
  createdAtMillis,
  decideDeviceBinding,
  evaluateCandidates,
  lockStatus,
  normalizeNationalId,
  DELEGATE_LOGIN_LOOKUP_PAGE_SIZE,
  optionalDeviceLabel,
  parseOtpEnforcementEnabled,
  phoneQueryVariants,
  rateLimitDocId,
  nationalIdRateLimitDocId,
  badCredentialsDetails,
  readString,
  recordFailedAttempt,
  stableDelegateAuthUid,
  DLG_UID_SCHEME,
  delegateAuthUid,
  requestedUidScheme,
  collidingDelegateIds,
  validateDeviceId,
  validateLoginInput,
  isStaffAccountRecord,
  deviceMismatchDetails,
  describeQueryError,
} from "./delegate_login_logic";
import {SUPERVISOR_CONTACT_ROLE_SPELLINGS, pickSupervisorContact} from "./supervisor_contact_logic";
import {IP_WINDOW_MS, callerIp, ipWindowNext} from "./staff_phone_lookup_logic";
import {hasDelegateIdentity, isDeletedDelegateStatus} from "./delegate_identity";
// TAS-486: fail-closed delegate lookups.
import {DelegateLookupFailedError, delegateLookupPlan, runDelegateLookups} from "./delegate_login_logic";
// TAS-507: one pending unbind request per (uid, device).
import {UnbindRequestRef, loginUnbindRequestId, resolveUnbindRequestsInTransaction} from "./delegate_login_logic";

const RATE_LIMIT_COLLECTION = "delegate_login_rate_limits";
const DEVICE_BINDINGS = "deviceBindings";
const UNBIND_REQUESTS = "device_unbind_requests";

/**
 * delegateLoginV2
 *
 * Verifies a delegate's mobile number and national ID together and returns a
 * Firebase custom token. This is a new function name on purpose: the currently
 * released app does not call it, and the existing notification triggers in this
 * codebase are left unchanged.
 *
 * Deploy only this function, after review:
 *   firebase deploy --only functions:tashil-mobile-notifications:delegateLoginV2
 *
 * Do not deploy Firestore rules in the same change. See
 * functions/scripts/README-delegate-auth-backfill.md for the optional backfill
 * that is NOT required before the first login.
 *
 * deviceId is required. The released app does not call this function, so
 * publishing it does not change those installs. A build that calls it without
 * deviceId is rejected with missing_device. Delegates who already have
 * boundDeviceId and no deviceBindings doc keep that device on the first V2
 * login. Delegates with neither are bound to the device that calls. After
 * the rules in this repo are published, clients can no longer write
 * boundDeviceId; an old build that still tries will fail that write.
 */
export const delegateLoginV2 = functions
  .region("us-central1")
  .runWith({ timeoutSeconds: 30, memory: "256MB" })
  .https.onCall(async (data: unknown, context) => {
    logAppCheck("delegateLoginV2", context);
    try {
      const req = context.rawRequest;
      await enforceLoginIpWindow(callerIp(req?.headers as Record<string, unknown> | undefined));
      return await handleDelegateLogin(data);
    } catch (error) {
      if (error instanceof functions.https.HttpsError) throw error;
      // TAS-486: a failed lookup was already logged with its code; other
      // errors log only the code (never error.message).
      if (!(error instanceof DelegateLookupFailedError)) {
        console.error("delegateLoginV2 failed", describeQueryError(error));
      }
      throw new functions.https.HttpsError(
        "internal",
        "Sign-in is temporarily unavailable.",
        { reason: "unavailable" },
      );
    }
  });

async function handleDelegateLogin(data: unknown): Promise<{ token: string; delegateIds: string[]; otpRequired: boolean }> {
  const payload = data && typeof data === "object" ? data as Record<string, unknown> : {};
  const phoneRaw = payload.phone ?? payload.phoneNumber;
  const nationalIdRaw = payload.nationalId ?? payload.nationalityID ?? payload.nationalityId;
  const validated = validateLoginInput(phoneRaw, nationalIdRaw);
  if (!validated.ok) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "Phone and national ID are required.",
      { reason: validated.reason },
    );
  }
  const device = validateDeviceId(payload.deviceId ?? payload.device_id);
  // TAS-261: optional old Android Build.ID (only used to move an old binding).
  const legacyRaw = payload.legacyDeviceId;
  const legacyDeviceId = typeof legacyRaw === "string" && legacyRaw.trim().length >= 4 &&
    legacyRaw.trim().length <= 128 ? legacyRaw.trim() : "";
  if (!device.ok) {
    throw new functions.https.HttpsError(
      "invalid-argument",
      "A device id is required.",
      { reason: device.reason },
    );
  }
  const deviceModel = optionalDeviceLabel(payload.deviceModel ?? payload.device_model);

  const phoneKey = rateLimitDocId(validated.phone);
  const lock = await readLock(phoneKey);
  if (lock.locked) {
    throw new functions.https.HttpsError(
      "resource-exhausted",
      "Too many attempts. Try again later.",
      { reason: "rate_limited", retryAfterSeconds: lock.retryAfterSeconds },
    );
  }

  // TAS-682: a second counter on the national ID. Read before the lookup,
  // but it only replaces a failed answer (wrong_phone / wrong_national_id /
  // not_found) with rate_limited: a login where both match is never blocked,
  // so holding a national ID alone cannot lock its owner out.
  const nidKey = nationalIdRateLimitDocId(validated.nationalId);
  const nidLock = await readLock(nidKey);

  const candidates = await findCandidates(validated.phone, validated.nationalId);
  const decision = evaluateCandidates(candidates);

  // TAS-682 (user decision 2026-12-01, replaces the single TAS-29 answer):
  // say which field is wrong. Still unauthenticated + bad_credentials, so
  // older builds show the generic message; details carry `field` only,
  // never profile or supervisor data.
  if (
    decision.outcome === "not_found" ||
    decision.outcome === "wrong_national_id" ||
    decision.outcome === "wrong_phone"
  ) {
    await writeFailure(phoneKey);
    await writeFailure(nidKey);
    if (nidLock.locked) {
      throw new functions.https.HttpsError(
        "resource-exhausted",
        "Too many attempts. Try again later.",
        { reason: "rate_limited", retryAfterSeconds: nidLock.retryAfterSeconds },
      );
    }
    throw new functions.https.HttpsError(
      "unauthenticated",
      "Phone or national ID is incorrect.",
      badCredentialsDetails(decision.outcome),
    );
  }
  if (decision.outcome === "profile_missing") {
    await writeFailure(phoneKey);
    throw new functions.https.HttpsError(
      "not-found",
      "This delegate profile no longer exists.",
      { reason: "profile_missing" },
    );
  }
  if (decision.outcome === "deleted") {
    await writeFailure(phoneKey);
    throw new functions.https.HttpsError(
      "permission-denied",
      "This delegate account was deleted.",
      { reason: "account_deleted" },
    );
  }
  if (decision.outcome === "inactive") {
    await writeFailure(phoneKey);
    throw new functions.https.HttpsError(
      "permission-denied",
      "This delegate account cannot sign in.",
      decision.idReview ?
        { reason: "id_under_review" } :
        // TAS-450: reason stays account_inactive for older app builds.
        { reason: "account_inactive", inactiveReason: decision.inactiveReason },
    );
  }

  // TAS-541: dlg_ uid only for builds that ask for it (older builds compare
  // the Auth uid to the delegate doc id).
  const uidScheme = requestedUidScheme(payload.uidScheme);
  const legacyUid = stableDelegateAuthUid(decision.primary.id);
  const uid = delegateAuthUid(decision.primary.id, uidScheme);
  // TAS-22 (hotfix live on prod since 2026-11-20): never mint a token for,
  // or overwrite the claims of, a staff account whose uid was planted as a
  // delegate doc id. TAS-476: checked before the device binding, so a refused
  // attempt writes no binding, files no unbind request, consumes no approved
  // request and returns no supervisor details. It always counts as a failure.
  // TAS-541 (Grok round 2, note 1): checked on the doc id (legacy uid) and on
  // the dlg_ uid, since the claims carry the doc id whatever the scheme. Any
  // other id that is a staff uid is dropped from the claims.
  if (await isStaffAccount(legacyUid) || (uid !== legacyUid && await isStaffAccount(uid))) {
    await writeFailure(phoneKey);
    console.error("delegateLoginV2 refused: delegate id collides with a staff account", decision.primary.id);
    throw new functions.https.HttpsError(
      "permission-denied",
      "This delegate account cannot sign in.",
      { reason: "account_inactive" },
    );
  }
  const staffIds: string[] = [];
  for (const id of decision.ids) {
    if (id !== decision.primary.id && await isStaffAccount(stableDelegateAuthUid(id))) staffIds.push(id);
  }
  if (staffIds.length > 0) {
    console.error("delegateLoginV2 dropped ids: delegate id collides with a staff account", staffIds);
  }

  // TAS-541 (Grok note 3): an id another live doc holds for someone else
  // never reaches the claims. A colliding primary refuses the login.
  const colliding = await collidingIdsFor(decision.ids, candidates, validated);
  if (colliding.indexOf(decision.primary.id) !== -1) {
    await writeFailure(phoneKey);
    await recordIdCollision(decision.primary.id, candidates);
    console.error("delegateLoginV2 refused: delegate_id_collision", decision.primary.id);
    throw new functions.https.HttpsError(
      "permission-denied",
      "This delegate account cannot sign in.",
      // Older builds read reason only; inactiveReason tells support why.
      { reason: "account_inactive", inactiveReason: "id_collision" },
    );
  }
  if (colliding.length > 0) {
    console.error("delegateLoginV2 dropped ids: delegate_id_collision", colliding);
  }
  const ids = decision.ids.filter(
    (id) => colliding.indexOf(id) === -1 && staffIds.indexOf(id) === -1,
  );
  const profiles = candidates.filter(
    (candidate) => ids.indexOf(candidate.id) !== -1,
  );
  const deviceDecision = await enforceDeviceBinding({
    uid,
    legacyUid,
    primary: decision.primary,
    profiles,
    deviceId: device.deviceId,
    deviceModel,
    phone: validated.phone,
    legacyDeviceId,
  });
  if (deviceDecision.action === "profile_missing") {
    // The primary link doc was deleted (or is a ghost) between lookup and bind.
    throw new functions.https.HttpsError(
      "not-found",
      "This delegate profile no longer exists.",
      { reason: "profile_missing" },
    );
  }
  if (deviceDecision.action === "mismatch") {
    await clearFailures(phoneKey);
    await clearFailures(nidKey);
    throw new functions.https.HttpsError(
      "failed-precondition",
      "This account is bound to another device.",
      // TAS-367: who to call and how long the request has waited.
      // TAS-457: the phone comes from the company's supervisor / HR account.
      deviceMismatchDetails(
        await mismatchContact(decision.primary),
        deviceDecision.requestCreatedAtMs,
      ),
    );
  }

  const otpEnforcement = await readOtpEnforcementEnabled();
  // TAS-674: compact claims that always fit Firebase's 1000-byte limit. The
  // full chain list goes to delegate_memberships/{primaryId}, which rules
  // read for a chain the claims do not list.
  const fitted = buildCompactDelegateClaims(
    profiles,
    decision.primary,
    ids,
    deviceDecision.deviceId,
    otpEnforcement,
  );
  const claims = fitted.claims;
  if (fitted.dropped.length > 0) {
    console.warn("delegateLoginV2 claims trimmed", {
      delegateId: decision.primary.id,
      dropped: fitted.dropped,
      bytes: fitted.bytes,
      profiles: ids.length,
    });
  }
  try {
    await admin.firestore()
      .collection(DELEGATE_MEMBERSHIPS_COLLECTION)
      .doc(decision.primary.id)
      .set({
        ...buildDelegateMembership(profiles, ids),
        updatedAt: admin.firestore.FieldValue.serverTimestamp(),
        source: "delegateLoginV2",
      });
  } catch (error) {
    console.error("delegateLoginV2 membership write failed", {
      delegateId: decision.primary.id,
      message: String((error as Error)?.message ?? error),
    });
  }

  try {
    // TAS-303: create the Auth user on the first login so the claims are
    // stored on it, not only in this session's custom token.
    await storeDelegateClaims(admin.auth(), uid, claims);
  } catch (error) {
    // TAS-674: never silent. A failed set leaves the stored user without
    // claims, and the next ID token refresh drops role/orgId/companyId.
    console.error("delegateLoginV2 claims update failed", {
      delegateId: decision.primary.id,
      bytes: fitted.bytes,
      code: String((error as {code?: unknown})?.code ?? ""),
      message: String((error as Error)?.message ?? error),
    });
  }
  // TAS-541: the OTP-linked phone follows the account this build uses, both
  // ways (dlg_ build after a legacy one, and an older build after dlg_).
  try {
    await moveDelegatePhone(
      admin.auth(),
      uid === legacyUid ? delegateAuthUid(decision.primary.id, DLG_UID_SCHEME) : legacyUid,
      uid,
    );
  } catch (error) {
    console.error("delegateLoginV2 phone move failed", decision.primary.id);
  }

  const token = await admin.auth().createCustomToken(uid, claims);
  await clearFailures(phoneKey);
  await clearFailures(nidKey);
  console.log("delegateLoginV2 success", {
    delegateId: decision.primary.id,
    profiles: ids.length,
    uidScheme: uidScheme || "legacy",
    otpRequired: otpEnforcement,
  });

  return {
    token,
    delegateIds: ids,
    otpRequired: otpEnforcement,
  };
}

/**
 * TAS-457: the company supervisor / HR a delegate locked on a new device
 * should call. Read only on the mismatch path; any error keeps the old
 * answer (the name on the delegate doc, no phone) so sign-in never breaks.
 */
async function mismatchContact(
  primary: DelegateCandidate,
): Promise<{supervisorName?: string; supervisorPhone?: string}> {
  const fallback = {supervisorName: primary.supervisorName, supervisorPhone: primary.supervisorPhone};
  if (!primary.companyId) return fallback;
  try {
    const users = admin.firestore().collection("users");
    const [byUid, byId] = await Promise.all([
      // Staff roles only: delegates live in users too, and a big company
      // would fill the limit with them (Grok review). The limit is a guard.
      users.where("companyUID", "==", primary.companyId)
        .where("role", "in", SUPERVISOR_CONTACT_ROLE_SPELLINGS).limit(50).get(),
      users.where("companyId", "==", primary.companyId)
        .where("role", "in", SUPERVISOR_CONTACT_ROLE_SPELLINGS).limit(50).get(),
    ]);
    const docs = [...byUid.docs, ...byId.docs].map((doc) => ({id: doc.id, data: doc.data()}));
    const contact = pickSupervisorContact(docs, primary.supervisorName ?? "");
    if (!contact) {
      // Grok review on f8fa6269: a stored role spelling outside the list
      // would fall back silently. Counts only: no names, no phones.
      console.log("delegateLoginV2 supervisor contact not found", primary.id, {staffDocs: docs.length});
      return fallback;
    }
    return {supervisorName: contact.name || primary.supervisorName, supervisorPhone: contact.phone};
  } catch (error) {
    // TAS-466 rule: the code only, never the error text (it can echo the phone or ID).
    console.error("delegateLoginV2 supervisor contact lookup failed", primary.id, describeQueryError(error));
    return fallback;
  }
}

/** Server switch. Missing doc / read error => false so login stays open. */
async function readOtpEnforcementEnabled(): Promise<boolean> {
  try {
    const snap = await admin.firestore().doc(OTP_ENFORCEMENT_DOC).get();
    return parseOtpEnforcementEnabled(snap.exists ? snap.data() : null);
  } catch (error) {
    console.error("delegateLoginV2 otp enforcement read failed");
    return false;
  }
}

/**
 * TAS-541: ids in this login that another live delegate doc (same doc id,
 * other path) holds for a different person. Found by the `uid` field
 * (collection-group index); a copy with no `uid` field is not seen until the
 * TAS-540 backfill.
 */
async function collidingIdsFor(
  ids: string[],
  candidates: DelegateCandidate[],
  login: { phone: string; nationalId: string },
): Promise<string[]> {
  if (ids.length === 0) return [];
  // Firestore "in" takes 10 values: query every id, in chunks (fail closed).
  const docs: admin.firestore.QueryDocumentSnapshot[] = [];
  for (let i = 0; i < ids.length; i += 10) {
    const part = await admin.firestore().collectionGroup("delegates")
      .where("uid", "in", ids.slice(i, i + 10)).get();
    docs.push(...part.docs);
  }
  const snap = { docs };
  const others = snap.docs
    .filter((doc) => ids.indexOf(doc.id) !== -1)
    .map((doc) => ({ id: doc.id, path: doc.ref.path, data: doc.data() as Record<string, unknown> }));
  const ownPaths = new Set(candidates.map((c) => c.path).filter((p): p is string => !!p));
  return collidingDelegateIds(ids, others, ownPaths, login);
}

/**
 * TAS-541 (Grok round 2, note 3): what support needs to resolve a refused
 * login on an id collision: the paths holding the id. No phone, no national
 * ID. Best effort; never blocks the refusal.
 */
async function recordIdCollision(id: string, candidates: DelegateCandidate[]): Promise<void> {
  try {
    const snap = await admin.firestore().collectionGroup("delegates").where("uid", "==", id).get();
    const paths = Array.from(new Set(
      snap.docs.map((d) => d.ref.path).concat(candidates.filter((c) => c.id === id && c.path).map((c) => c.path as string)),
    )).sort();
    await admin.firestore().collection("delegate_id_collisions").doc(id).set({
      delegateId: id,
      paths,
      lastRefusedAt: admin.firestore.FieldValue.serverTimestamp(),
      refusals: admin.firestore.FieldValue.increment(1),
    }, { merge: true });
  } catch (error) {
    console.error("delegateLoginV2 collision record failed", id);
  }
}

async function isStaffAccount(uid: string): Promise<boolean> {
  let record: admin.auth.UserRecord | null = null;
  try {
    record = await admin.auth().getUser(uid);
  } catch (error) {
    const code = (error as { code?: string }).code;
    if (code !== "auth/user-not-found") throw error;
  }
  const userDoc = await admin.firestore().collection("users").doc(uid).get();
  return isStaffAccountRecord({
    claimRole: record?.customClaims?.role,
    hasPassword: !!record?.providerData.some((p) => p.providerId === "password"),
    userDocRole: userDoc.exists ? userDoc.get("role") : "",
  });
}

// TAS-29: per caller IP window on top of the per-phone lock, so the callable
// cannot be used to walk many phones. Delegates log in from mobile data or
// a shop's Wi-Fi, so the window is wider than staffPhoneLookup's.
const LOGIN_IP_COLLECTION = "delegate_login_ip_limits";
const LOGIN_IP_MAX = 40;

async function enforceLoginIpWindow(ip: string): Promise<void> {
  if (!ip) return;
  const ref = admin.firestore().collection(LOGIN_IP_COLLECTION).doc(rateLimitDocId(`ip:${ip}`));
  const next = await admin.firestore().runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const d = snap.data() || {};
    const state = snap.exists ? {
      count: typeof d.count === "number" ? d.count : 0,
      windowStartMs: createdAtMillis(d.windowStart) ?? 0,
    } : null;
    const n = ipWindowNext(state, Date.now(), IP_WINDOW_MS, LOGIN_IP_MAX);
    tx.set(ref, {
      count: n.count,
      windowStart: admin.firestore.Timestamp.fromMillis(n.windowStartMs),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    });
    return n;
  });
  if (!next.allowed) {
    throw new functions.https.HttpsError(
      "resource-exhausted",
      "Too many attempts. Try again later.",
      { reason: "rate_limited", retryAfterSeconds: next.retryAfterSeconds },
    );
  }
}

async function readLock(phoneKey: string): Promise<{ locked: boolean; retryAfterSeconds: number }> {
  const snap = await admin.firestore().collection(RATE_LIMIT_COLLECTION).doc(phoneKey).get();
  if (!snap.exists) return { locked: false, retryAfterSeconds: 0 };
  const data = snap.data() || {};
  return lockStatus(
    {
      failCount: typeof data.failCount === "number" ? data.failCount : 0,
      windowStartMs: millisOf(data.windowStart),
      lockedUntilMs: millisOf(data.lockedUntil),
    },
    Date.now(),
  );
}

async function writeFailure(phoneKey: string): Promise<void> {
  const ref = admin.firestore().collection(RATE_LIMIT_COLLECTION).doc(phoneKey);
  await admin.firestore().runTransaction(async (tx) => {
    const snap = await tx.get(ref);
    const data = snap.data() || {};
    const now = Date.now();
    const next = recordFailedAttempt(
      snap.exists ? {
        failCount: typeof data.failCount === "number" ? data.failCount : 0,
        windowStartMs: millisOf(data.windowStart),
        lockedUntilMs: millisOf(data.lockedUntil),
      } : null,
      now,
    );
    const payload: Record<string, unknown> = {
      failCount: next.failCount,
      windowStart: admin.firestore.Timestamp.fromMillis(next.windowStartMs),
      updatedAt: admin.firestore.FieldValue.serverTimestamp(),
    };
    if (next.lockedUntilMs > 0) {
      payload.lockedUntil = admin.firestore.Timestamp.fromMillis(next.lockedUntilMs);
    } else {
      payload.lockedUntil = admin.firestore.FieldValue.delete();
    }
    tx.set(ref, payload, { merge: true });
  });
}

async function clearFailures(phoneKey: string): Promise<void> {
  const now = Date.now();
  const cleared = clearedRateLimit(now);
  await admin.firestore().collection(RATE_LIMIT_COLLECTION).doc(phoneKey).set({
    failCount: cleared.failCount,
    windowStart: admin.firestore.Timestamp.fromMillis(cleared.windowStartMs),
    lockedUntil: admin.firestore.FieldValue.delete(),
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  }, { merge: true });
}

function millisOf(value: unknown): number {
  return createdAtMillis(value) ?? 0;
}

async function enforceDeviceBinding(input: {
  uid: string;
  /** TAS-541: the legacy uid (doc id) whose binding a dlg_ uid inherits once. */
  legacyUid?: string;
  primary: DelegateCandidate;
  profiles: DelegateCandidate[];
  deviceId: string;
  deviceModel: string;
  phone: string;
  legacyDeviceId?: string;
}): Promise<
  { action: "bind" | "allow"; deviceId: string } |
  { action: "mismatch"; requestCreatedAtMs: number } |
  { action: "profile_missing" }
> {
  const db = admin.firestore();
  const bindingRef = db.collection(DEVICE_BINDINGS).doc(input.uid);
  const queried = await loadOpenUnbindRequests(input.profiles.map((profile) => profile.id));
  // TAS-507: the login's own request has a fixed id, read in the transaction.
  const fixedRequestRef = db.collection(UNBIND_REQUESTS).doc(loginUnbindRequestId(input.uid, input.deviceId));

  const primaryRef = input.primary.path ? db.doc(input.primary.path) : null;
  const outcome = await db.runTransaction(async (tx) => {
    const snap = await tx.get(bindingRef);
    // TAS-541: first dlg_ login of a delegate bound under the legacy uid. Read
    // in the same transaction, so two logins at once inherit the same device.
    const legacySnap = !snap.exists && input.legacyUid && input.legacyUid !== input.uid
      ? await tx.get(db.collection(DEVICE_BINDINGS).doc(input.legacyUid))
      : null;
    const fixedSnap = await tx.get(fixedRequestRef);
    const fixedData = fixedSnap.exists ? fixedSnap.data() || {} : null;
    // TAS-547 / TAS-545: every request this transaction may write that is not
    // the fixed doc (pending to update, approved to consume, superseded ones
    // to cancel) is read again here first, so only the fresh copy is written.
    const requests = await resolveUnbindRequestsInTransaction({
      queried,
      fixed: fixedData ? unbindRequestRef(fixedSnap.id, fixedData) : null,
      fixedId: fixedRequestRef.id,
      deviceId: input.deviceId,
      legacyDeviceId: input.legacyDeviceId,
      readRequests: async (ids) => {
        const snaps = await tx.getAll(...ids.map((id) => db.collection(UNBIND_REQUESTS).doc(id)));
        return snaps.map((requestSnap) =>
          requestSnap.exists ? unbindRequestRef(requestSnap.id, requestSnap.data() || {}) : null);
      },
    });
    const approved = requests.approved;
    const pending = requests.pending;
    // Re-read the primary link doc inside the transaction: a deleted or ghost
    // profile must not get a binding or a token.
    if (primaryRef) {
      const primarySnap = await tx.get(primaryRef);
      const primaryData = primarySnap.exists ? primarySnap.data() : null;
      if (!primaryData || !hasDelegateIdentity(primaryData) ||
          isDeletedDelegateStatus(primaryData.status)) {
        return { action: "profile_missing" as const };
      }
    }
    const serverId = snap.exists
      ? readString(snap.data() || {}, ["deviceId"])
      : legacySnap && legacySnap.exists ? readString(legacySnap.data() || {}, ["deviceId"]) : "";
    const legacyId = input.primary.boundDeviceId || "";
    const decision = decideDeviceBinding({
      storedDeviceId: serverId || legacyId,
      requestedDeviceId: input.deviceId,
      approvedRequestId: approved ? approved.id : null,
      pendingRequestId: pending ? pending.id : null,
      legacyDeviceId: input.legacyDeviceId,
      otherApprovedDeviceId: requests.otherApprovedDeviceId,
    });
    if (decision.action === "mismatch") {
      // TAS-507: write the pending request in the same transaction, so two
      // logins at once from a new phone make one request.
      const requestRef = requests.write === "update" && pending
        ? db.collection(UNBIND_REQUESTS).doc(pending.id)
        : requests.write === "create_fixed"
          ? fixedRequestRef
          : db.collection(UNBIND_REQUESTS).doc();
      const payload = pendingUnbindPayload({
        id: requestRef.id,
        primary: input.primary,
        profiles: input.profiles,
        phone: input.phone,
        requestedDeviceId: input.deviceId,
        requestedDeviceModel: input.deviceModel,
        boundDeviceId: decision.boundDeviceId,
      });
      if (requests.write === "update") {
        // TAS-547: the request may be the delegate's own (submitUnbindRequest
        // in the app) with their own reason: keep it.
        delete payload.reason;
        tx.set(requestRef, payload, { merge: true });
      } else {
        tx.create(requestRef, { ...payload, createdAt: admin.firestore.FieldValue.serverTimestamp() });
      }
      return { ...decision, requestCreatedAtMs: pending?.createdAtMs ?? Date.now() };
    }

    const now = admin.firestore.FieldValue.serverTimestamp();
    const payload: Record<string, unknown> = {
      deviceId: decision.deviceId,
      delegateId: input.primary.id,
      orgId: input.primary.orgId,
      companyId: input.primary.companyId,
      updatedAt: now,
    };
    if (decision.action === "bind" || !snap.exists) {
      payload.boundAt = now;
    }
    if (input.deviceModel) payload.deviceModel = input.deviceModel;
    if (legacySnap && legacySnap.exists) {
      // Keep the legacy doc as it is (rollback, older builds).
      payload.inheritedFromUid = input.legacyUid;
      const legacyBoundAt = legacySnap.get("boundAt");
      if (legacyBoundAt && decision.action !== "bind") payload.boundAt = legacyBoundAt;
    }
    tx.set(bindingRef, payload, { merge: true });
    if (decision.action === "bind" && decision.consumeRequestId) {
      tx.update(db.collection(UNBIND_REQUESTS).doc(decision.consumeRequestId), {
        status: "completed",
        consumedAt: now,
        consumedDeviceId: decision.deviceId,
      });
      // TAS-545: the bind closes every other approved request (an old one for
      // another device, an admin reset) and this device's pending ones. All
      // were read in this transaction and are still open, so a decision or a
      // consume made meanwhile is never overwritten (the transaction retries).
      // The status moves away from pending/approved without a decision, so
      // onUnbindRequestDecided sends nothing to the delegate.
      const superseded = new Set([...requests.supersededApprovedIds, ...requests.supersededPendingIds]);
      superseded.delete(decision.consumeRequestId);
      for (const id of superseded) {
        tx.update(db.collection(UNBIND_REQUESTS).doc(id), {
          status: "cancelled",
          cancelledReason: "superseded_by_bind",
          supersededBy: decision.consumeRequestId,
          cancelledAt: now,
        });
      }
    }
    return decision;
  });

  if (outcome.action === "profile_missing") return { action: "profile_missing" };
  if (outcome.action === "mismatch") {
    return { action: "mismatch", requestCreatedAtMs: outcome.requestCreatedAtMs };
  }

  await mirrorBoundDevice(
    input.profiles,
    outcome.deviceId,
    input.deviceModel,
    outcome.action === "bind",
  );
  return { action: outcome.action, deviceId: outcome.deviceId };
}

async function loadOpenUnbindRequests(
  delegateIds: string[],
): Promise<UnbindRequestRef[]> {
  const ids = Array.from(new Set(delegateIds.filter((id) => id))).slice(0, 10);
  if (ids.length === 0) return [];
  try {
    // TAS-507: filter by status in the query. Closed requests no longer push
    // an open one past the limit. Old random-id requests are found too.
    const snap = await admin.firestore()
      .collection(UNBIND_REQUESTS)
      .where("delegateUid", "in", ids)
      .where("status", "in", ["pending", "approved"])
      .limit(20)
      .get();
    return snap.docs
      .map((doc) => unbindRequestRef(doc.id, doc.data()))
      .filter((request) => request.status === "pending" || request.status === "approved");
  } catch (error) {
    console.error("delegateLoginV2 unbind lookup failed", describeQueryError(error));
    return [];
  }
}

/** TAS-520: the fields of an unbind request the binding decision needs. */
function unbindRequestRef(id: string, data: Record<string, unknown>): UnbindRequestRef {
  return {
    id,
    status: readString(data, ["status"]),
    createdAtMs: createdAtMillis(data.createdAt),
    requestedDeviceId: typeof data.requestedDeviceId === "string" ? data.requestedDeviceId : "",
    reason: typeof data.reason === "string" ? data.reason : "",
  };
}

function pendingUnbindPayload(input: {
  id: string;
  primary: DelegateCandidate;
  profiles: DelegateCandidate[];
  phone: string;
  requestedDeviceId: string;
  requestedDeviceModel: string;
  boundDeviceId: string;
}): Record<string, unknown> {
  // TAS-738: every chain and company of the delegate may see and approve the
  // request, not only the primary's (the binding is for the person).
  const all = [input.primary, ...input.profiles];
  return {
    id: input.id,
    delegateUid: input.primary.id,
    delegateName: input.primary.fullName || "",
    delegatePhone: input.phone,
    organizationUID: input.primary.orgId,
    companyUID: input.primary.companyId,
    scopeKeys: unbindScopeKeys(all.map((p) => p.orgId), all.map((p) => p.companyId)),
    boundDeviceId: input.boundDeviceId,
    boundDeviceModel: input.primary.boundDeviceModel || "",
    requestedDeviceId: input.requestedDeviceId,
    requestedDeviceModel: input.requestedDeviceModel,
    status: "pending",
    reason: "طلب تغيير الجهاز من تسجيل الدخول",
    updatedAt: admin.firestore.FieldValue.serverTimestamp(),
  };
}

async function mirrorBoundDevice(
  profiles: DelegateCandidate[],
  deviceId: string,
  deviceModel: string,
  firstBind: boolean,
): Promise<void> {
  const now = admin.firestore.FieldValue.serverTimestamp();
  await Promise.all(profiles.map(async (profile) => {
    if (!profile.path) return;
    const update: Record<string, unknown> = {
      boundDeviceId: deviceId,
      deviceLastSeenAt: now,
      isDeviceLocked: true,
    };
    if (firstBind) update.deviceBoundAt = now;
    if (deviceModel) update.boundDeviceModel = deviceModel;
    try {
      // update(), not set(merge): a link doc deleted meanwhile must stay
      // deleted. set(merge) would re-create it as a nameless ghost.
      await admin.firestore().doc(profile.path).update(update);
    } catch (error) {
      const code = (error as { code?: unknown })?.code;
      if (code === 5 || code === "not-found") {
        console.warn("delegateLoginV2 device mirror skipped: link doc missing", profile.id);
      } else {
        console.error("delegateLoginV2 device mirror failed", profile.id);
      }
    }
  }));
}

async function findCandidates(
  phone: string,
  nationalId: string,
): Promise<DelegateCandidate[]> {
  const variants = phoneQueryVariants(phone);
  const docs = await queryDelegates(variants, nationalId);
  const candidates: DelegateCandidate[] = [];
  const seen = new Set<string>();

  for (const doc of docs) {
    if (seen.has(doc.ref.path)) continue;
    seen.add(doc.ref.path);
    // TAS-674: shared with scripts/backfill-delegate-claims.js.
    const candidate = candidateFromDelegateDoc(
      doc.ref.path,
      doc.id,
      doc.data() as Record<string, unknown>,
      {phone, nationalId},
    );
    if (candidate) candidates.push(candidate);
  }

  return candidates;
}

// TAS-486: any failed lookup throws DelegateLookupFailedError (fail closed).
// It is thrown inside findCandidates, before writeFailure, so a server fault
// never counts as a wrong attempt, and the catch in delegateLoginV2 answers
// internal + reason "unavailable" ("try again"), not bad_credentials.
async function queryDelegates(
  variants: string[],
  nationalId: string,
): Promise<admin.firestore.QueryDocumentSnapshot[]> {
  const db = admin.firestore();
  const docs = await runDelegateLookups<admin.firestore.QueryDocumentSnapshot>(
    delegateLookupPlan(variants, normalizeNationalId(nationalId)),
    async (field, value, startAfter) => {
      let query: admin.firestore.Query = db.collectionGroup("delegates")
        .where(field, "==", value)
        .orderBy(admin.firestore.FieldPath.documentId())
        .limit(DELEGATE_LOGIN_LOOKUP_PAGE_SIZE);
      if (startAfter) query = query.startAfter(startAfter);
      return (await query.get()).docs;
    },
    DELEGATE_LOGIN_LOOKUP_PAGE_SIZE,
  );
  const byPath = new Map<string, admin.firestore.QueryDocumentSnapshot>();
  for (const doc of docs) byPath.set(doc.ref.path, doc);
  return Array.from(byPath.values());
}
