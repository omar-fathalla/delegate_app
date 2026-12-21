/**
 * TAS-1090: sending to a Firebase Installation ID (FID).
 *
 * From firebase_messaging 17 the app registers with FCM by FID, and FCM
 * accepts `message.fid` only through firebase-admin 14 (`FidMessage`).
 * firebase-admin 14 also drops the namespaced API (`admin.firestore()`,
 * `admin.messaging()`, ...) that this whole codebase uses (627 type errors),
 * so the codebase stays on firebase-admin 13 and only FID sends go through
 * firebase-admin 14, installed side by side as `firebase-admin-14`, on its
 * own app (default credentials and project, like the default app). Moving
 * the codebase to firebase-admin 14 removes this file (follow-up ticket).
 */
import type {BatchResponse, Messaging} from "firebase-admin-14/messaging";

/** The firebase-admin 14 calls used for FID sends. */
export type FidMessaging = Pick<Messaging, "send" | "sendEachForMulticast">;

const APP_NAME = "tashil-fcm-fid";
let cached: FidMessaging | undefined;

/** Lazily loads firebase-admin 14 (only functions that send a FID pay for it). */
export function fidMessaging(): FidMessaging {
  if (cached) return cached;
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const appMod = require("firebase-admin-14/app") as typeof import("firebase-admin-14/app");
  // eslint-disable-next-line @typescript-eslint/no-var-requires
  const msgMod = require("firebase-admin-14/messaging") as typeof import("firebase-admin-14/messaging");
  const app = appMod.getApps().find((a) => a.name === APP_NAME) ??
    appMod.initializeApp(undefined, APP_NAME);
  cached = msgMod.getMessaging(app);
  return cached;
}

export type {BatchResponse};
