import type * as admin from "firebase-admin";
import {
  AlertText,
  geofenceAlertText,
  membershipName,
  membershipPath,
} from "./delegate_alert_text_logic";

/**
 * TAS-1066: the server's title / body for a delegate geofence alert, written
 * back over the client's text so the inbox shows the same words as the push.
 * The name comes from the writer's membership doc when it can be read.
 */
export async function serverGeofenceText(
  db: admin.firestore.Firestore,
  ref: admin.firestore.DocumentReference,
  notification: admin.firestore.DocumentData,
): Promise<AlertText> {
  const co = String(notification.companyUID || notification.companyId || "").trim();
  let serverName = "";
  const path = membershipPath(notification, co);
  if (path) {
    try {
      const link = await db.doc(path).get();
      if (link.exists) serverName = membershipName(link.data());
    } catch (e) {
      console.warn("TAS-1066: membership read failed, client name cleaned instead", e);
    }
  }
  const text = geofenceAlertText(notification.type, {serverName, notification});
  try {
    await ref.update({title: text.title, body: text.body, textSource: "server"});
  } catch (e) {
    console.error("TAS-1066: could not write the server text on the notification", e);
  }
  return text;
}
