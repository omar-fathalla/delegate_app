/**
 * markForgottenAttendance (TAS-362): hourly job.
 *
 * Marks check-ins with no check-out 11.5 h after they started as
 * `missingCheckOut: true` (zero hours until HR sets the check-out) and sends
 * the delegate one notification per session. Both attendance paths are
 * covered by one collection-group query (type + timestamp window); the open
 * ones are picked in code because Firestore cannot query a missing field.
 *
 * Gate (2026-12-18): nothing is marked until
 * `system_config/attendance_rules.missingCheckOutRuleFrom` (the same date the
 * app uses for the zero-hours rule) is set, and check-ins that started before
 * it are never marked or notified.
 *
 * Idempotent: a transaction re-checks the record before writing, and the
 * notification id is fixed (missing_checkout_<checkInId>).
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:markForgottenAttendance
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore, Timestamp} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  RULE_CONFIG_PATH,
  isForgotten,
  markFields,
  notificationFor,
  ruleFromMs,
  window,
} from "./attendance_forgotten_logic";

if (getApps().length === 0) initializeApp();

function toMs(v: unknown): number | null {
  return v instanceof Timestamp ? v.toMillis() : null;
}

/** One run. Exported for the emulator test. */
export async function markForgottenAttendanceRun(
  db: FirebaseFirestore.Firestore,
  nowMs: number,
): Promise<{scanned: number; marked: number; ruleFrom: string | null}> {
  const ruleFrom = ruleFromMs((await db.doc(RULE_CONFIG_PATH).get()).data());
  if (ruleFrom == null) {
    // Rule off (no start date): mark and notify nobody.
    return {scanned: 0, marked: 0, ruleFrom: null};
  }
  const {fromMs, toMs: untilMs} = window(nowMs, ruleFrom);
  const ruleFromIso = new Date(ruleFrom).toISOString();
  if (fromMs > untilMs) return {scanned: 0, marked: 0, ruleFrom: ruleFromIso};
  const snap = await db.collectionGroup("attendance_logs")
    .where("type", "==", "check_in")
    .where("timestamp", ">=", Timestamp.fromMillis(fromMs))
    .where("timestamp", "<=", Timestamp.fromMillis(untilMs))
    .get();

  let marked = 0;
  for (const d of snap.docs) {
    if (!isForgotten(d.data(), toMs(d.data().timestamp), nowMs, ruleFrom)) continue;
    const done = await db.runTransaction(async (tx) => {
      const fresh = await tx.get(d.ref);
      const data = fresh.data();
      // Closed meanwhile (delegate, HR, or an old app build): leave it.
      if (!fresh.exists || !isForgotten(data, toMs(data?.timestamp), nowMs, ruleFrom)) return false;
      tx.update(d.ref, {
        ...markFields(),
        missingCheckOutAt: FieldValue.serverTimestamp(),
      });
      const n = notificationFor(d.id, data);
      if (n) {
        tx.set(db.collection("notifications").doc(n.id), {
          ...n.doc,
          createdAt: FieldValue.serverTimestamp(),
        });
      }
      return true;
    });
    if (done) marked++;
  }
  return {scanned: snap.size, marked, ruleFrom: ruleFromIso};
}

export const markForgottenAttendance = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 300, memory: "256MB"})
  .pubsub.schedule("every 60 minutes")
  .timeZone("Africa/Cairo")
  .onRun(async () => {
    const res = await markForgottenAttendanceRun(getFirestore(), Date.now());
    if (res.ruleFrom == null) {
      functions.logger.info("markForgottenAttendance: rule off (no system_config/attendance_rules.missingCheckOutRuleFrom), nothing marked", res);
    } else {
      functions.logger.info("markForgottenAttendance", res);
    }
    return null;
  });
