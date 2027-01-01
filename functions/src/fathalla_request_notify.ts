/**
 * onFathallaRequestDecided (TAS-1191): the notification for a decision of the
 * base chain's admin on a company's delegate request. Additive: it reads the
 * website's request document and writes only `notifications`, and when an
 * approval moves a delegate who has copies in the company's other chains into
 * or out of the base chain (TAS-1193), `baseChainExcluded` and the chain names
 * on those copies and in `users/{uid}`. The push goes out from
 * onNotificationCreated.
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:onFathallaRequestDecided
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {BASE_CHAIN_EXCLUDED, baseChainIdFromConfig} from "./base_chain";
import {companyCopies} from "./delete_delegate_all_chains";
import {baseChainMove, fathallaRequestNotification} from "./fathalla_request_notify_logic";

if (getApps().length === 0) initializeApp();

const text = (v: unknown): string => (typeof v === "string" ? v.trim() : "");

/**
 * The delegate's copies in the company's other chains after an approval.
 * Removed: they stay active, and the daily auto-link would create the base
 * copy again; the mark keeps it out (planDelegate). Joined with the same uid
 * (TAS-1193): the mark is no longer true. The auto-link writes the chain names
 * only when it creates a copy, so they are kept here. A delegate with no other
 * copy needs nothing. A retried event writes the same values.
 */
async function syncOtherCopies(
  db: FirebaseFirestore.Firestore,
  orgId: string,
  companyId: string,
  {uid, joined}: {uid: string; joined: boolean},
) {
  const {copies} = await companyCopies(db, companyId, uid);
  const isBase = (ref: FirebaseFirestore.DocumentReference) => ref.path.split("/")[1] === orgId;
  const others = copies.filter((ref) => !isBase(ref));
  if (!others.length) return;
  const base = copies.find(isBase);
  // A late approval event, after the copy was removed again: that later
  // decision stands, or the daily auto-link would bring the copy back.
  if (joined && !base) return;
  const userRef = db.doc(`users/${uid}`);
  const [org, user, ...otherDocs] = await db.getAll(db.doc(`organizations/${orgId}`), userRef, ...others);
  const baseName = text(org.data()?.name);
  const otherNames = [...new Set(otherDocs.map((d) => text(d.data()?.organizationName)).filter((n) => n !== ""))];
  const updatedAt = FieldValue.serverTimestamp();
  // The other names go in with it: a copy in a single chain has no list yet.
  const names = !baseName ? undefined : joined ?
    FieldValue.arrayUnion(...otherNames, baseName) : FieldValue.arrayRemove(baseName);

  const batch = db.batch();
  for (const ref of others) {
    batch.update(ref, {
      [BASE_CHAIN_EXCLUDED]: joined ? FieldValue.delete() : true,
      ...(names ? {allOrganizationNames: names} : {}),
      updatedAt,
    });
  }
  if (joined && base && names) batch.update(base, {allOrganizationNames: names, updatedAt});
  if (user.exists && names) batch.update(userRef, {organizationNames: names, updatedAt});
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
  const move = baseChainMove(before, after);
  if (!n && !move) return false;
  // Other chains have no papers requests; asked last, so a write that is not
  // a decision costs no read.
  const config = await db.doc("config/subscriptions").get();
  if (baseChainIdFromConfig(config.data()) !== ids.orgId) return false;
  if (move) {
    try {
      await syncOtherCopies(db, ids.orgId, ids.companyId, move);
    } catch (e) {
      // The supervisor still hears the decision.
      functions.logger.error("fathalla approval: other copies not updated", {...ids, ...move, e: String(e)});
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
