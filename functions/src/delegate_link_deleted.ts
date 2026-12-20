import * as admin from "firebase-admin";
import {DELEGATE_OTP_SESSIONS} from "./delegate_otp_session_logic";
import * as functions from "firebase-functions/v1";
import {
  DELEGATE_NATIONAL_ID_FIELDS,
  DELEGATE_PHONE_FIELDS,
  isLiveDelegateCopy,
  planDeletedLinkCleanup,
} from "./delegate_identity";
import {DELEGATE_MEMBERSHIPS_COLLECTION, delegateAuthUids} from "./delegate_login_logic";
import {forceLogoutFields, writeEachIgnoringMissing} from "./force_logout_logic";
import {
  LinkDocView,
  MEMBERSHIP_CHANGED_CODE,
  MEMBERSHIP_CHANGED_REASON,
  membershipCandidateCount,
  membershipCandidatePaths,
  readMembershipLists,
  rebuildMembership,
  reloginPaths,
  sameMembership,
} from "./delegate_membership_refresh_logic";
import {identityMatchSkipReason, planRequestOnDelegateDeleted} from "./check_delegate_duplicate_logic";
import {requestIdentityQueries, requestIdentityTerms} from "./check_delegate_duplicate_query";
import {buildDeletedRequestUpdate} from "./deleted_request_update";
import {identityLookups, sameIdCopyPaths} from "./delegate_link_lookup_logic";

const DEVICE_BINDINGS = "deviceBindings";
const UNBIND_REQUESTS = "device_unbind_requests";
const DELEGATE_REQUESTS = "delegate_requests";

/**
 * When a delegate link doc is deleted (HR web delete approval, admin cleanup,
 * or the ghost cleanup script) and the delegate has no other live link, clear
 * what lets the deleted delegate keep signing in:
 *   - deviceBindings/{authUid}            (server device binding)
 *   - open device_unbind_requests         (status -> cancelled)
 *   - Firebase refresh tokens + claims    (delegateLoginV2 sessions)
 *   - its delegate_requests (TAS-743): unpaid open ones are cancelled, paid
 *     open and approved ones only get delegateDeletedAt, so the national ID
 *     and phone are free again (checkDelegateDuplicate skips both). Never
 *     deleted: since TAS-860 the app no longer deletes them either, this
 *     trigger is the only place that closes them
 * A staff account whose uid had a ghost doc is never revoked.
 *
 * Deploy by name only:
 *   firebase deploy --only functions:tashil-mobile-notifications:onDelegateLinkDeleted
 */
export const onDelegateLinkDeleted = functions.firestore
  .document("organizations/{orgId}/companies/{companyId}/delegates/{delegateId}")
  .onDelete(async (snap, context) => {
    const delegateId = String(context.params.delegateId || "");
    if (!delegateId) return null;
    const db = admin.firestore();
    try {
      const remainingLiveLinks = await countRemainingLiveLinks(db, delegateId, snap.ref.path, snap.data() || {});
      const userSnap = await db.collection("users").doc(delegateId).get();
      const usersRole = userSnap.exists ? String(userSnap.get("role") ?? "") : null;
      const plan = planDeletedLinkCleanup({remainingLiveLinks, usersRole});
      functions.logger.info("onDelegateLinkDeleted", {
        path: snap.ref.path, reason: plan.reason, remainingLiveLinks,
      });
      // TAS-938: in every case (still_linked, no_links_left, staff_account),
      // rebuild the delegate_memberships docs that list this id. On its own:
      // a failure here never stops the cleanups below.
      try {
        await refreshDelegateMemberships(db, delegateId, snap.ref.path);
      } catch (error) {
        functions.logger.error("onDelegateLinkDeleted memberships failed", {
          path: snap.ref.path, message: String(error),
        });
      }
      if (plan.reason !== "no_links_left") return null;

      // TAS-541: the delegate may have signed in with the legacy uid (doc id)
      // and with dlg_<sha256>; clear both.
      const authUids = delegateAuthUids(delegateId);
      if (plan.clearDeviceBinding) {
        for (const authUid of authUids) {
          await db.collection(DEVICE_BINDINGS).doc(authUid).delete();
        }
      }
      if (plan.cancelUnbindRequests) {
        const open = await db.collection(UNBIND_REQUESTS)
          .where("delegateUid", "==", delegateId).limit(50).get();
        const batch = db.batch();
        let n = 0;
        for (const doc of open.docs) {
          const status = String(doc.get("status") ?? "");
          if (status !== "pending" && status !== "approved") continue;
          batch.update(doc.ref, {
            status: "cancelled",
            cancelledReason: "delegate_deleted",
            updatedAt: admin.firestore.FieldValue.serverTimestamp(),
          });
          n++;
        }
        if (n > 0) await batch.commit();
      }
      if (plan.deleteUsersDoc) {
        // Re-read inside a transaction: delete only if it is still a
        // delegate-role doc (a staff role written meanwhile is kept).
        await db.runTransaction(async (tx) => {
          const ref = db.collection("users").doc(delegateId);
          const cur = await tx.get(ref);
          if (!cur.exists) return;
          const again = planDeletedLinkCleanup({remainingLiveLinks: 0, usersRole: String(cur.get("role") ?? "")});
          if (again.deleteUsersDoc) tx.delete(ref);
        });
      }
      for (const authUid of plan.revokeSessions ? authUids : []) {
        try {
          // Only undo what delegateLoginV2 set: never touch an auth user
          // whose claims are not delegate claims (staff/admin accounts,
          // including ones with no users/{uid} doc).
          const user = await admin.auth().getUser(authUid);
          if (user.customClaims?.role !== "delegate") {
            functions.logger.info("onDelegateLinkDeleted skip revoke: not a delegate token", {
              path: snap.ref.path,
            });
          } else {
            await admin.auth().setCustomUserClaims(authUid, null);
            await admin.auth().revokeRefreshTokens(authUid);
            // TAS-896: delegateLoginV2 linked the login phone for the OTP
            // step; free it with the claims, and close any OTP session.
            // Best effort: never stop the cleanups after this loop.
            try {
              if (user.phoneNumber) await admin.auth().updateUser(authUid, {phoneNumber: null});
              await db.collection(DELEGATE_OTP_SESSIONS).doc(authUid).delete();
            } catch (cleanupError) {
              functions.logger.error("onDelegateLinkDeleted otp phone cleanup failed", {
                path: snap.ref.path, message: String(cleanupError),
              });
            }
          }
        } catch (error) {
          const code = (error as {code?: unknown})?.code;
          if (code !== "auth/user-not-found") throw error;
        }
      }
      // TAS-749: last, and on its own: a failure here must never stop the
      // device unbind, users/{uid} delete or session revoke above.
      if (plan.cancelUnbindRequests) {
        try {
          const deletedAtMs = Date.parse(String(context.timestamp || ""));
          await closeDeletedDelegateRequests(db, {
            delegateId,
            deletedPath: snap.ref.path,
            deletedData: snap.data() || {},
            companyId: String(context.params.companyId || ""),
            deletedAtMs: Number.isFinite(deletedAtMs) ? deletedAtMs : Date.now(),
          });
        } catch (error) {
          functions.logger.error("onDelegateLinkDeleted requests failed", {
            path: snap.ref.path, message: String(error),
          });
        }
      }
      return null;
    } catch (error) {
      functions.logger.error("onDelegateLinkDeleted failed", {
        path: snap.ref.path, message: String(error),
      });
      throw error;
    }
  });

/** Firestore batch limit is 500; stay well under it. */
const REQUEST_BATCH_SIZE = 400;
/** Per lookup query; a capped query is logged (warn). */
const LOOKUP_LIMIT = 200;

/**
 * TAS-743: the deleted delegate's requests (doc id = uid for new_delegate,
 * existingDelegateUid / delegateUid for the rest). Idempotent: a marked
 * request is skipped, so a retried trigger writes nothing twice.
 *
 * TAS-860: plus every request checkDelegateDuplicate could find by the
 * deleted copy's national IDs / phones (same queries, requestIdentityTerms /
 * requestIdentityQueries), in its company (the path's company, and the
 * doc's companyUID when different). A request found that way only is
 * touched when it is about this delegate or about nobody, and was made
 * before the delete (identityMatchSkipReason). Before TAS-860 the app
 * deleted such requests itself (profile screen, step 3).
 */
async function closeDeletedDelegateRequests(
  db: admin.firestore.Firestore,
  input: {
    delegateId: string;
    deletedPath: string;
    deletedData: Record<string, unknown>;
    companyId: string;
    deletedAtMs: number;
  },
): Promise<void> {
  const {delegateId, deletedPath, deletedData} = input;
  const col = db.collection(DELEGATE_REQUESTS);
  const nationalIds = DELEGATE_NATIONAL_ID_FIELDS.map((f) => deletedData[f]);
  const phones = DELEGATE_PHONE_FIELDS.map((f) => deletedData[f]);
  const terms = requestIdentityTerms({nationalIds, phones});
  const companies = [input.companyId, String(deletedData.companyUID ?? "")];
  const identityQueries = terms.flatMap((t) =>
    requestIdentityQueries(db, t.field, t.value, companies).map((q) => ({term: t, query: q.limit(LOOKUP_LIMIT)})));

  // The id lookups must not depend on the identity ones: a failed identity
  // query is logged and skipped, the requests found by id are still closed.
  const [[own, byExisting, byDelegate], identityResults] = await Promise.all([
    Promise.all([
      col.doc(delegateId).get(),
      col.where("existingDelegateUid", "==", delegateId).limit(LOOKUP_LIMIT).get(),
      col.where("delegateUid", "==", delegateId).limit(LOOKUP_LIMIT).get(),
    ]),
    Promise.allSettled(identityQueries.map((q) => q.query.get())),
  ]);
  const failedIdentityLookups = identityResults.filter((r) => r.status === "rejected").length;
  if (failedIdentityLookups > 0) {
    functions.logger.error("onDelegateLinkDeleted identity lookups failed", {
      path: deletedPath, failed: failedIdentityLookups,
      message: String(identityResults.find((r) => r.status === "rejected")?.reason ?? ""),
    });
  }
  const byIdentity = identityResults.map((r) => r.status === "fulfilled" ? r.value : null);
  const capped = [byExisting, byDelegate, ...byIdentity].filter((snap) => snap?.size === LOOKUP_LIMIT).length;
  if (capped > 0) {
    functions.logger.warn("onDelegateLinkDeleted request lookup hit its limit", {
      path: deletedPath, queries: capped, limit: LOOKUP_LIMIT,
    });
  }
  const docs = new Map<string, admin.firestore.DocumentSnapshot>();
  if (own.exists) docs.set(own.id, own);
  for (const d of [...byExisting.docs, ...byDelegate.docs]) docs.set(d.id, d);

  // Found by identity only: which docs, and was any match a national ID.
  const identityHits = new Map<string, {doc: admin.firestore.DocumentSnapshot; byNationalId: boolean}>();
  byIdentity.forEach((snap, i) => {
    if (!snap) return;
    const byNid = identityQueries[i].term.kind === "nationalId";
    for (const d of snap.docs) {
      if (docs.has(d.id)) continue;
      const prev = identityHits.get(d.id);
      identityHits.set(d.id, {doc: d, byNationalId: byNid || (prev?.byNationalId ?? false)});
    }
  });
  // Already normalized by requestIdentityTerms.
  const deletedNationalIds = [...new Set(terms.filter((t) => t.kind === "nationalId").map((t) => t.value))];
  const skipped: Record<string, number> = {};
  for (const [id, hit] of identityHits) {
    const reason = identityMatchSkipReason({
      data: hit.doc.data() || {},
      docId: id,
      delegateId,
      deletedAtMs: input.deletedAtMs,
      matchedByNationalId: hit.byNationalId,
      deletedNationalIds,
    });
    if (reason) {
      skipped[reason] = (skipped[reason] || 0) + 1;
      continue;
    }
    docs.set(id, hit.doc);
  }

  const now = admin.firestore.FieldValue.serverTimestamp();
  const counts = {cancel: 0, mark: 0, paidKept: [] as string[], batches: 0};
  let batch = db.batch();
  let pending = 0;
  const flush = async () => {
    if (pending === 0) return;
    await batch.commit();
    counts.batches++;
    batch = db.batch();
    pending = 0;
  };
  for (const doc of docs.values()) {
    const data = doc.data() || {};
    const action = planRequestOnDelegateDeleted(data);
    if (action === "skip") continue;
    const marker = {delegateDeletedAt: now, delegateDeletedPath: deletedPath};
    batch.update(doc.ref, buildDeletedRequestUpdate(action, data, marker, {
      now, remove: admin.firestore.FieldValue.delete(),
    }));
    if (action === "cancel") {
      counts.cancel++;
    } else {
      counts.mark++;
      // TAS-749: a paid open request waits for staff (refund).
      if (String(data.status || "") !== "approved") counts.paidKept.push(doc.id);
    }
    pending++;
    if (pending >= REQUEST_BATCH_SIZE) await flush();
  }
  await flush();
  functions.logger.info("onDelegateLinkDeleted requests", {
    path: deletedPath, found: docs.size, cancelled: counts.cancel, marked: counts.mark,
    batches: counts.batches, identityLookups: identityQueries.length, failedIdentityLookups,
    identitySkipped: skipped,
    // Paid open requests stay as they are: they need a staff refund decision.
    paidOpenKept: counts.paidKept,
  });
}

/**
 * Other link docs for this id that still look like a real, non-deleted
 * delegate. Found by the `uid` field (collection-group index), by every
 * phone and national ID value of the deleted doc on the indexed identity
 * fields (TAS-750, TAS-540), and, when none of that finds one, by reading
 * the same doc id under every company (TAS-540): a live copy with no `uid`
 * and a deleted ghost with no phone or national ID used to look like "no
 * links left", which deleted users/{id} of a working delegate.
 * Fail closed: no catch here, any failed read throws and nothing is cleared.
 */
async function countRemainingLiveLinks(
  db: admin.firestore.Firestore,
  delegateId: string,
  deletedPath: string,
  deletedData: Record<string, unknown>,
): Promise<number> {
  const live = new Set<string>();
  const consider = (doc: admin.firestore.DocumentSnapshot) => {
    if (!doc.exists || doc.id !== delegateId || doc.ref.path === deletedPath) return;
    if (!isLiveDelegateCopy(doc.data())) return;
    live.add(doc.ref.path);
  };
  const byUid = await db.collectionGroup("delegates").where("uid", "==", delegateId).get();
  byUid.docs.forEach(consider);
  for (const {field, value} of identityLookups(deletedData)) {
    const snap = await db.collectionGroup("delegates").where(field, "==", value).limit(50).get();
    snap.docs.forEach(consider);
  }
  if (live.size > 0) return live.size;

  // TAS-540: a copy with no `uid` and no shared phone / national ID. Read
  // the same doc id under every company (path, not query: Firestore refuses
  // a documentId() filter on a collection group with a bare id).
  // listDocuments() also returns chains and companies whose own doc is
  // missing (a deleted parent leaves its subcollections in place).
  // Reads only; it runs once per final delete, which is rare.
  const companyPaths: string[] = [];
  for (const org of await db.collection("organizations").listDocuments()) {
    for (const co of await org.collection("companies").listDocuments()) companyPaths.push(co.path);
  }
  const paths = sameIdCopyPaths(companyPaths, delegateId, deletedPath);
  for (let i = 0; i < paths.length; i += 100) {
    const refs = paths.slice(i, i + 100).map((p) => db.doc(p));
    if (refs.length === 0) continue;
    (await db.getAll(...refs)).forEach(consider);
  }
  return live.size;
}

const MEMBERSHIP_SENTINELS = {
  serverTimestamp: () => admin.firestore.FieldValue.serverTimestamp(),
  deleteField: () => admin.firestore.FieldValue.delete(),
};

function updatedAtMs(v: unknown): number {
  const t = v as {toMillis?: () => number} | null | undefined;
  return t && typeof t.toMillis === "function" ? t.toMillis() : 0;
}

/**
 * TAS-938: every delegate_memberships doc that lists [delegateId] (the
 * primary's own doc and any old primary's doc) is rebuilt from the link docs
 * that are still live: found by `uid` (collection group) and by path for
 * every stored chain x company x id (copies with no `uid`). No live link
 * left -> the doc is deleted. The write is in a transaction that skips the
 * doc when delegateLoginV2 rewrote it meanwhile (updatedAt moved), so a
 * newer sign-in is never overwritten; the rebuild keeps updatedAt and
 * writes refreshedAt. When the lists changed, every live link of the
 * remaining ids is asked to sign in again (requireReLogin, TAS-807, on
 * whichever copy the app is open), so the stored claims are rebuilt too
 * (Grok note 3, option 2: link deletes are rare; 20 Dec note 1).
 */
async function refreshDelegateMemberships(
  db: admin.firestore.Firestore,
  delegateId: string,
  deletedPath: string,
): Promise<void> {
  const found = await db.collection(DELEGATE_MEMBERSHIPS_COLLECTION)
    .where("delegateIds", "array-contains", delegateId).limit(20).get();
  for (const m of found.docs) {
    const stored = readMembershipLists(m.data());
    const docs: LinkDocView[] = [];
    const seen = new Set<string>();
    const add = (d: admin.firestore.DocumentSnapshot) => {
      if (!d.exists || seen.has(d.ref.path)) return;
      seen.add(d.ref.path);
      docs.push({path: d.ref.path, id: d.id, data: d.data()});
    };
    for (const id of stored.delegateIds) {
      const byUid = await db.collectionGroup("delegates").where("uid", "==", id).limit(200).get();
      if (byUid.size >= 200) {
        functions.logger.warn("onDelegateLinkDeleted uid lookup hit its limit", {membership: m.id, id});
      }
      byUid.docs.forEach(add);
    }
    const paths = membershipCandidatePaths(stored);
    if (membershipCandidateCount(stored) > paths.length) {
      // Grok 20 Dec note 3: copies with no uid past the cap are not read.
      functions.logger.warn("onDelegateLinkDeleted candidate paths capped", {
        membership: m.id, span: membershipCandidateCount(stored), read: paths.length,
      });
    }
    for (let i = 0; i < paths.length; i += 100) {
      const refs = paths.slice(i, i + 100).map((p) => db.doc(p));
      if (refs.length > 0) (await db.getAll(...refs)).forEach(add);
    }
    const next = rebuildMembership(stored, docs, deletedPath);
    const readAt = updatedAtMs(m.get("updatedAt"));
    // Grok 20 Dec notes 2 and 4: updatedAt stays the sign-in's own time (a
    // rebuild never makes an old primary's doc look newer than a later
    // sign-in), the rebuild writes refreshedAt. Only a sign-in (updatedAt
    // moved) skips the doc; another rebuild meanwhile does not: both rebuild
    // from the live links, so the later write is as right as the first.
    const outcome = await db.runTransaction(async (tx) => {
      const again = await tx.get(m.ref);
      if (!again.exists) return "gone";
      if (updatedAtMs(again.get("updatedAt")) !== readAt) return "newer_login";
      if (next === null) {
        tx.delete(m.ref);
        return "deleted";
      }
      if (sameMembership(next, readMembershipLists(again.data()))) return "unchanged";
      tx.set(m.ref, {
        ...next,
        updatedAt: again.get("updatedAt") ?? null,
        refreshedAt: admin.firestore.FieldValue.serverTimestamp(),
        source: "onDelegateLinkDeleted",
      });
      return "rebuilt";
    });
    functions.logger.info("onDelegateLinkDeleted membership", {
      path: deletedPath, membership: m.id, outcome,
      before: stored.delegateIds.length, after: next ? next.delegateIds.length : 0,
    });
    if (outcome !== "rebuilt" || next === null) continue;
    const primaryLive = reloginPaths(next, docs, deletedPath);
    if (primaryLive.length === 0) continue;
    const fields = forceLogoutFields(
      {reason: MEMBERSHIP_CHANGED_REASON, by: "system:onDelegateLinkDeleted", code: MEMBERSHIP_CHANGED_CODE},
      MEMBERSHIP_SENTINELS,
    );
    const result = await writeEachIgnoringMissing(primaryLive, (path) => db.doc(path).update(fields));
    if (result.failed.length > 0) {
      functions.logger.error("onDelegateLinkDeleted re-login mark failed", {membership: m.id, failed: result.failed});
    }
  }
}
