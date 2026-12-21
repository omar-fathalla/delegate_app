/**
 * TAS-229: named notifications to the managers of a new penalty's
 * organization. The app cannot read those users when the penalty is
 * recorded by company staff (HR, supervisors), so the server does it.
 * FCM is left to onNotificationCreated, like task_notify.
 *
 * Deploy (named only, tashil-dev first, prod with the combined release):
 *   functions:tashil-mobile-notifications:onPenaltyCreated
 *
 * TAS-365: a penalty created ISSUED (createSupervisorPenalty) also notifies
 * its delegate here (penalty_delegate_notify). A normal penalty starts
 * PENDING_BRANCHES_MARKETING, and the delegate hears when it is issued.
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {penaltyCurrency} from "./company_currency";
import {notifyPenaltyChange} from "./penalty_delegate_notify";
import {
  ManagerUser,
  penaltyManagerNotification,
  penaltyManagerNotificationId,
  penaltyManagerRecipients,
  penaltyOrganizationId,
} from "./penalty_notify_logic";

if (getApps().length === 0) initializeApp();

async function loadOrganizationUsers(
  db: FirebaseFirestore.Firestore,
  org: string,
): Promise<ManagerUser[]> {
  const users = db.collection("users");
  const [single, multi] = await Promise.all([
    users.where("organizationUID", "==", org).get(),
    users.where("organizationUIDs", "array-contains", org).get(),
  ]);
  return [...single.docs, ...multi.docs].map((d) => ({id: d.id, data: d.data()}));
}

export const onPenaltyCreated = functions.firestore
  .document("penalties/{penaltyId}")
  .onCreate(async (snap, context) => {
    const penaltyId = context.params.penaltyId as string;
    const penalty = snap.data() || {};
    const db = getFirestore();
    // TAS-767: the company's currency, read once for every notification.
    const currency = await penaltyCurrency(db, penalty);
    const del = await notifyPenaltyChange(db, penaltyId, null, penalty,
      {eventMs: Date.parse(context.timestamp), currency});
    if (del.delegate) functions.logger.info("onPenaltyCreated: delegate notified", {penaltyId});
    const org = penaltyOrganizationId(penalty);
    if (!org) {
      functions.logger.info("onPenaltyCreated: no organization", {penaltyId});
      return;
    }
    const recipients = penaltyManagerRecipients(await loadOrganizationUsers(db, org), penalty);
    let written = 0;
    for (const r of recipients) {
      const ref = db.collection("notifications").doc(penaltyManagerNotificationId(penaltyId, r.uid));
      try {
        await ref.create({
          ...penaltyManagerNotification(penaltyId, penalty, r, currency),
          createdAt: FieldValue.serverTimestamp(),
        });
        written++;
      } catch (e) {
        // ALREADY_EXISTS on a retried event: that manager was notified.
        if ((e as {code?: number}).code !== 6) throw e;
      }
    }
    functions.logger.info("onPenaltyCreated", {penaltyId, recipients: recipients.length, written});
  });
