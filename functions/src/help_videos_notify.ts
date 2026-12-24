/**
 * onHelpVideosWritten (TAS-1106): announces a newly published guide video to
 * the people it is for: one shared notification in their list, and a push to
 * the audience's own topic (onNotificationCreated finds no token for these
 * shared targets, so nothing is pushed twice).
 *
 * Deploy (named only, tashil-dev first):
 *   functions:tashil-mobile-notifications:onHelpVideosWritten
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {getMessaging, Message} from "firebase-admin/messaging";
import * as functions from "firebase-functions/v1";
import {helpVideoNotifications} from "./help_videos_notify_logic";

if (getApps().length === 0) initializeApp();

/** Exported for the emulator test. Returns the ids written now. */
export async function announceHelpVideos(
  db: FirebaseFirestore.Firestore,
  send: (message: Message) => Promise<unknown>,
  before: Record<string, unknown> | undefined,
  after: Record<string, unknown> | undefined,
): Promise<string[]> {
  const written: string[] = [];
  for (const n of helpVideoNotifications(before, after)) {
    if (n.onlyWith && !written.includes(n.onlyWith)) continue;
    try {
      await db.collection("notifications").doc(n.id).create({
        ...n.doc,
        createdAt: FieldValue.serverTimestamp(),
      });
    } catch (e) {
      // ALREADY_EXISTS: announced before (retried event, published again).
      if ((e as {code?: number}).code !== 6) throw e;
      continue;
    }
    written.push(n.id);
    try {
      await send({
        topic: n.topic,
        notification: {title: n.doc.title as string, body: n.doc.body as string},
        android: {
          priority: "high",
          notification: {channelId: "task_notifications", sound: "default"},
        },
        apns: {payload: {aps: {sound: "default"}}},
        data: n.data,
      });
    } catch (e) {
      // The notification is in the list and the menu shows its mark.
      console.error("help video push failed", (e as {code?: string}).code ?? "unknown");
    }
  }
  return written;
}

export const onHelpVideosWritten = functions.firestore
  .document("system_config/help_videos")
  .onWrite(async (change) => {
    const ids = await announceHelpVideos(
      getFirestore(),
      (m) => getMessaging().send(m),
      change.before.data(),
      change.after.data(),
    );
    console.log(`help videos announced: ${ids.length}`);
  });
