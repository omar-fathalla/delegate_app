/**
 * onFathallaRequestDecided (TAS-1191): the notification for a decision of the
 * base chain's admin on a company's delegate request. Additive: it reads the
 * website's request document and writes only `notifications`. The push goes
 * out from onNotificationCreated.
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:onFathallaRequestDecided
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {baseChainIdFromConfig} from "./base_chain";
import {fathallaRequestNotification} from "./fathalla_request_notify_logic";

if (getApps().length === 0) initializeApp();

/** Writes the notification once. Exported for the emulator test. */
export async function notifyFathallaDecision(
  db: FirebaseFirestore.Firestore,
  ids: {orgId: string; companyId: string; requestId: string},
  before: Record<string, unknown> | undefined,
  after: Record<string, unknown> | undefined,
): Promise<boolean> {
  const n = fathallaRequestNotification(ids, before, after);
  if (!n) return false;
  // Other chains have no papers requests; asked last, so a write that is not
  // a decision costs no read.
  const config = await db.doc("config/subscriptions").get();
  if (baseChainIdFromConfig(config.data()) !== ids.orgId) return false;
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
