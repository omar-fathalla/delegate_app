import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {hasDelegateIdentity, isDeletedDelegateStatus, planDeletedLinkCleanup} from "./delegate_identity";
import {delegateAuthUids} from "./delegate_login_logic";
import {planRequestOnDelegateDeleted} from "./check_delegate_duplicate_logic";
import {autoApproveReasonText} from "./paymob_auto_approve_logic";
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
 *     and phone are free again (checkDelegateDuplicate skips both)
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
          await closeDeletedDelegateRequests(db, delegateId, snap.ref.path);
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

/**
 * TAS-743: the deleted delegate's requests (doc id = uid for new_delegate,
 * existingDelegateUid / delegateUid for the rest). Idempotent: a marked
 * request is skipped, so a retried trigger writes nothing twice.
 */
async function closeDeletedDelegateRequests(
  db: admin.firestore.Firestore,
  delegateId: string,
  deletedPath: string,
): Promise<void> {
  const col = db.collection(DELEGATE_REQUESTS);
  const [own, byExisting, byDelegate] = await Promise.all([
    col.doc(delegateId).get(),
    col.where("existingDelegateUid", "==", delegateId).limit(200).get(),
    col.where("delegateUid", "==", delegateId).limit(200).get(),
  ]);
  const docs = new Map<string, admin.firestore.DocumentSnapshot>();
  if (own.exists) docs.set(own.id, own);
  for (const d of [...byExisting.docs, ...byDelegate.docs]) docs.set(d.id, d);

  const now = admin.firestore.FieldValue.serverTimestamp();
  const batch = db.batch();
  const counts = {cancel: 0, mark: 0, paidKept: [] as string[]};
  for (const doc of docs.values()) {
    const data = doc.data() || {};
    const action = planRequestOnDelegateDeleted(data);
    if (action === "skip") continue;
    const marker = {delegateDeletedAt: now, delegateDeletedPath: deletedPath};
    if (action === "cancel") {
      batch.update(doc.ref, {
        ...marker,
        status: "cancelled",
        statusReason: "delegate_deleted",
        cancelledReason: "delegate_deleted",
        updatedAt: now,
      });
      counts.cancel++;
    } else if (String(data.status || "") === "approved") {
      batch.update(doc.ref, marker);
      counts.mark++;
    } else {
      // TAS-749: a paid open request leaves the auto-approval queue and
      // waits for staff (refund); approvals refuse it (checkRequestState).
      batch.update(doc.ref, {
        ...marker,
        needsReview: true,
        autoApproveBlocked: "delegate_deleted",
        autoApproveBlockedText: autoApproveReasonText("delegate_deleted"),
        autoApproveQueue: admin.firestore.FieldValue.delete(),
        updatedAt: now,
      });
      counts.mark++;
      counts.paidKept.push(doc.id);
    }
  }
  if (counts.cancel + counts.mark > 0) await batch.commit();
  functions.logger.info("onDelegateLinkDeleted requests", {
    path: deletedPath, cancelled: counts.cancel, marked: counts.mark,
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
    if (!hasDelegateIdentity(doc.data()) || isDeletedDelegateStatus(doc.get("status"))) return;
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
