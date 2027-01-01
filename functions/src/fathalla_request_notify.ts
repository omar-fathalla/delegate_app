/**
 * onFathallaRequestDecided (TAS-1191): the notification for a decision of the
 * base chain's admin on a company's delegate request. Additive: it reads the
 * website's request document and writes only `notifications`, and on an
 * approved delete `baseChainExcluded` on the delegate's other copies. The push
 * goes out from onNotificationCreated.
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:onFathallaRequestDecided
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {BASE_CHAIN_EXCLUDED, baseChainIdFromConfig} from "./base_chain";
import {companyCopies} from "./delete_delegate_all_chains";
import {fathallaRequestNotification, removedFromBaseChain} from "./fathalla_request_notify_logic";

if (getApps().length === 0) initializeApp();

/**
 * A delegate removed from the base chain stays active in the company's other
 * chains, and the daily auto-link would create the removed copy again. The
 * mark keeps it out (planDelegate).
 */
async function keepOutOfBaseChain(db: FirebaseFirestore.Firestore, orgId: string, companyId: string, uid: string) {
  const {copies} = await companyCopies(db, companyId, uid);
  const batch = db.batch();
  for (const ref of copies) {
    if (ref.path.split("/")[1] === orgId) continue;
    batch.update(ref, {[BASE_CHAIN_EXCLUDED]: true, updatedAt: FieldValue.serverTimestamp()});
  }
  await batch.commit();
}

/** Writes the notification once. Exported for the emulator test. */
export async function notifyFathallaDecision(
  db: FirebaseFirestore.Firestore,
  ids: {orgId: string; companyId: string; requestId: string},
  before: Record<string, unknown> | undefined,
  after: Record<string, unknown> | undefined,
): Promise<boolean> {
  const n = fathallaRequestNotification(ids, before, after);
  const removed = removedFromBaseChain(before, after);
  if (!n && !removed) return false;
  // Other chains have no papers requests; asked last, so a write that is not
  // a decision costs no read.
  const config = await db.doc("config/subscriptions").get();
  if (baseChainIdFromConfig(config.data()) !== ids.orgId) return false;
  if (removed) {
    try {
      await keepOutOfBaseChain(db, ids.orgId, ids.companyId, removed);
    } catch (e) {
      // The supervisor still hears the decision.
      functions.logger.error("fathalla delete: copies not marked", {...ids, delegateId: removed, e: String(e)});
    }
  }
  if (!n) return false;
  // The rules do not tie `requestedBy` to the writer: only someone of the
  // request's company hears about it.
  const to = (await db.doc(`users/${n.doc.delegateUid}`).get()).data();
  if (to?.companyUID !== ids.companyId) {
    functions.logger.warn("fathalla request: requester is not of the company", ids);
    return false;
  }
  try {
    await db.collection("notifications").doc(n.id).create({
      ...n.doc,
      createdAt: FieldValue.serverTimestamp(),
    });
    return true;
  } catch (e) {
    // ALREADY_EXISTS on a retried event: already sent.
    if ((e as {code?: number}).code !== 6) throw e;
    return false;
  }
}

export const onFathallaRequestDecided = functions.firestore
  .document("organizations/{orgId}/companies/{companyId}/requests/{requestId}")
  .onUpdate(async (change, context) => {
    await notifyFathallaDecision(getFirestore(), {
      orgId: context.params.orgId as string,
      companyId: context.params.companyId as string,
      requestId: context.params.requestId as string,
    }, change.before.data(), change.after.data());
  });
