/**
 * requestPhotoPermission (TAS-905)
 *
 * A supervisor, HR or scoped staff asks for a photo permission for one
 * company. The company is the tenant across every chain it is in, so at most
 * one permission may be pending or active for it at a time. Before this, the
 * app checked that with a read and wrote with a second step, so two requests
 * at the same moment both passed.
 *
 * Here the check and the write are one transaction:
 *   - read photo_permission_locks/{companyUID} (one doc per company, every
 *     chain; server only, firestore.rules default deny), so two requests for
 *     the same company always conflict and one of them retries;
 *   - read the company's photo_permissions collection group (older requests
 *     written before the lock existed, or by old app builds);
 *   - pending or approved-and-not-ended → `already-exists`,
 *     details {reason: "photo_permission_exists"} (the app shows
 *     PhotoPermissionExistsFailure in its language);
 *   - else create the permission with a NEW id under the requested chain
 *     (onPhotoPermissionCreated fires on create as before) and stamp the lock.
 *
 * The document is built here: status pending, no reviewer, requestedBy from
 * the caller, server timestamps; branches must belong to the chain. Only the
 * dates, branches and department come from the app.
 *
 * Old app builds still write directly until min_app_version is raised and
 * the nested create rule is closed (follow-up ticket, TAS-905 deploy order).
 *
 * Deploy (named only, tashil-dev first, prod with the release that calls it):
 *   functions:tashil-mobile-notifications:requestPhotoPermission
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore, Timestamp} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {callerDelegateId} from "./caller_delegate_id";
import {DELEGATE_MEMBERSHIPS_COLLECTION} from "./delegate_login_logic";
import {
  Doc,
  PhotoRequestInput,
  PhotoRequestRefusal,
  actingProfileId,
  branchDocName,
  buildPermissionFields,
  callerProfileIds,
  companyDocCode,
  companyDocName,
  decidePhotoRequestCaller,
  isDelegateRoleToken,
  isPhotoRequestRefusal,
  isTransactionContention,
  parsePhotoRequest,
  permissionBlocksNewRequest,
  refusePhotoRequest,
  retryOnTransactionContention,
  rootBranchInChain,
} from "./photo_permission_request_logic";

if (getApps().length === 0) initializeApp();

export const PHOTO_PERMISSION_LOCKS = "photo_permission_locks";

function fail(r: PhotoRequestRefusal, code: functions.https.FunctionsErrorCode): never {
  throw new functions.https.HttpsError(code, r.message, {reason: r.reason, message: r.message});
}

function dataOf(snap: FirebaseFirestore.DocumentSnapshot): Doc {
  return snap.exists ? (snap.data() || {}) : null;
}

/** Branch names from the chain, or a refusal when one id is not the chain's. */
async function chainBranchNames(
  db: FirebaseFirestore.Firestore,
  input: PhotoRequestInput,
): Promise<string[] | PhotoRequestRefusal> {
  const org = input.organizationUID;
  const nestedRefs = input.branchIds.map((id) =>
    db.collection("organizations").doc(org).collection("branches").doc(id));
  const rootRefs = input.branchIds.map((id) => db.collection("branches").doc(id));
  const snaps = await db.getAll(...nestedRefs, ...rootRefs);
  const n = input.branchIds.length;
  const names: string[] = [];
  for (let i = 0; i < n; i++) {
    const nested = dataOf(snaps[i]);
    const root = dataOf(snaps[n + i]);
    const rootOk = rootBranchInChain(root, org);
    if (!nested && !rootOk) return refusePhotoRequest("branch_not_in_chain");
    names.push(branchDocName(nested) || (rootOk ? branchDocName(root) : "") || input.branchNames[i] || "");
  }
  return names;
}

export const requestPhotoPermission = functions
  .region("us-central1")
  .https.onCall(async (data: unknown, context) => {
    if (!context.auth) fail(refusePhotoRequest("sign_in_required"), "unauthenticated");
    const uid = context.auth.uid;
    const token = (context.auth.token || {}) as Record<string, unknown>;
    const parsed = parsePhotoRequest(data);
    if (isPhotoRequestRefusal(parsed)) fail(parsed, "invalid-argument");
    const input = parsed as PhotoRequestInput;
    const org = input.organizationUID;
    const co = input.companyUID;
    const db = getFirestore();

    const tokenDelegateId = callerDelegateId(uid, token);
    const isDelegate = isDelegateRoleToken(token);
    const companyRef = db.collection("organizations").doc(org).collection("companies").doc(co);
    const [userSnap, membershipSnap, nestedCompanySnap, rootCompanySnap] = await Promise.all([
      isDelegate ? Promise.resolve(null) : db.collection("users").doc(uid).get(),
      isDelegate ? db.collection(DELEGATE_MEMBERSHIPS_COLLECTION).doc(tokenDelegateId).get() : Promise.resolve(null),
      companyRef.get(),
      db.collection("companies").doc(co).get(),
    ]);
    const membership = membershipSnap ? dataOf(membershipSnap) : null;
    const delegateId = isDelegate ?
      actingProfileId(input.requestedByHint, callerProfileIds(uid, token, membership), tokenDelegateId) :
      tokenDelegateId;
    const delegateSnap = isDelegate ? await companyRef.collection("delegates").doc(delegateId).get() : null;
    const caller = decidePhotoRequestCaller({
      uid,
      token,
      user: userSnap ? dataOf(userSnap) : null,
      membership,
      delegateDoc: delegateSnap ? dataOf(delegateSnap) : null,
      delegateId,
    }, input);
    if (isPhotoRequestRefusal(caller)) fail(caller, "permission-denied");

    // The company must be under the requested chain (rules do not check it):
    // its doc there, or at least one delegate of it there.
    if (!nestedCompanySnap.exists &&
      !(delegateSnap && delegateSnap.exists) &&
      (await companyRef.collection("delegates").limit(1).get()).empty) {
      fail(refusePhotoRequest("out_of_scope"), "permission-denied");
    }

    const names = await chainBranchNames(db, input);
    if (isPhotoRequestRefusal(names)) fail(names, "invalid-argument");

    const nestedCompany = dataOf(nestedCompanySnap);
    const rootCompany = dataOf(rootCompanySnap);
    const companyName = companyDocName(nestedCompany) || companyDocName(rootCompany) || input.companyName;
    const companyCode = companyDocCode(nestedCompany) ?? companyDocCode(rootCompany) ?? input.companyCode;
    const fields = buildPermissionFields(input, {
      requestedBy: (caller as {requestedBy: string}).requestedBy,
      companyName,
      companyCode,
      branchNames: names as string[],
    });

    const lockRef = db.collection(PHOTO_PERMISSION_LOCKS).doc(co);
    const permRef = db.collection("organizations").doc(org).collection("companies").doc(co)
      .collection("photo_permissions").doc();
    const existingQuery = db.collectionGroup("photo_permissions").where("companyUID", "==", co);

    // TAS-1021: a request that loses the race to another one for the same
    // company runs again and then sees the winner's permission
    // (`already-exists`); if it keeps losing, `aborted` with a reason instead
    // of a bare Firestore error.
    try {
      await retryOnTransactionContention(() => db.runTransaction(async (tx) => {
        // Reads first (a transaction may not read after it writes).
        await tx.get(lockRef);
        const existing = await tx.get(existingQuery);
        const nowMs = Date.now();
        if (existing.docs.some((d) => permissionBlocksNewRequest(d.data(), nowMs))) {
          fail(refusePhotoRequest("photo_permission_exists"), "already-exists");
        }
        const now = FieldValue.serverTimestamp();
        tx.create(permRef, {
          ...fields,
          startDate: Timestamp.fromMillis(input.startMs),
          endDate: Timestamp.fromMillis(input.endMs),
          createdAt: now,
          updatedAt: now,
        });
        tx.set(lockRef, {
          companyUID: co,
          lastPermissionId: permRef.id,
          lastOrganizationUID: org,
          updatedAt: now,
        });
      }));
    } catch (err) {
      if (isTransactionContention(err)) fail(refusePhotoRequest("busy_retry"), "aborted");
      throw err;
    }

    const nowMs = Date.now();
    return {
      ok: true,
      permissionId: permRef.id,
      permission: {
        uid: permRef.id,
        ...fields,
        startDate: input.startMs,
        endDate: input.endMs,
        createdAt: nowMs,
        updatedAt: nowMs,
      },
    };
  });
