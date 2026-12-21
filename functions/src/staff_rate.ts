import {getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {nextRate} from "./staff_accounts_logic";

/** Default-deny in the rules; one doc per rate key. */
export const STAFF_RATE_COLLECTION = "staff_setup_rate_limits";

/**
 * Counts one attempt for [key] (5 per hour, see nextRate) and throws
 * resource-exhausted / rate_limited when over the limit. Each callable uses
 * its own key prefix so one limit does not lock another (TAS-504).
 */
export async function takeStaffRate(key: string): Promise<void> {
  const ref = getFirestore().collection(STAFF_RATE_COLLECTION).doc(key);
  const ok = await getFirestore().runTransaction(async (tx) => {
    const s = await tx.get(ref);
    const next = nextRate(s.data(), Date.now());
    if (!next) return false;
    tx.set(ref, next);
    return true;
  });
  if (!ok) {
    throw new functions.https.HttpsError("resource-exhausted", "rate_limited", {reason: "rate_limited"});
  }
}
