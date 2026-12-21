/**
 * onDeviceUnbindRequestCreated (TAS-367): notifies the delegate's company
 * supervisors when a device-change request is created. The push itself goes
 * out from onNotificationCreated (supervisor broadcast, TAS-211).
 *
 * TAS-738: a request written without `scopeKeys` (the app's
 * submitUnbindRequest, old or new, or a staff-made approved request) gets
 * them here from delegate_memberships, so every chain and company of the
 * delegate sees it. delegateLoginV2 writes them itself.
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:onDeviceUnbindRequestCreated
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  readScopeKeys,
  unbindRequestNotifications,
  unbindScopeKeys,
} from "./device_unbind_notify_logic";
import {DELEGATE_MEMBERSHIPS_COLLECTION} from "./delegate_login_logic";
import {pickNewestMembership} from "./delegate_membership_refresh_logic";

if (getApps().length === 0) initializeApp();

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** The request's own chain / company, plus every one the membership lists. */
async function resolveScopeKeys(data: Record<string, unknown>): Promise<string[]> {
  const orgIds: unknown[] = [str(data.organizationUID) || str(data.organizationId)];
  const companyIds: unknown[] = [str(data.companyUID) || str(data.companyId)];
  const delegateUid = str(data.delegateUid);
  if (delegateUid) {
    try {
      // TAS-938 (Grok 20 Dec note 2-b): the newest sign-in among the doc of
      // this id and every doc that lists it (updatedAt is the sign-in's own
      // time; a rebuild writes refreshedAt), so an old primary's doc never
      // wins over a later primary's.
      const col = getFirestore().collection(DELEGATE_MEMBERSHIPS_COLLECTION);
      const [own, snap] = await Promise.all([
        col.doc(delegateUid).get(),
        col.where("delegateIds", "array-contains", delegateUid).limit(20).get(),
      ]);
      const ms = (d: FirebaseFirestore.DocumentSnapshot) => {
        const t = d.get("updatedAt") as {toMillis?: () => number} | undefined;
        return {data: d.data() || {}, updatedAtMs: t && typeof t.toMillis === "function" ? t.toMillis() : 0};
      };
      const candidates = snap.docs.filter((d) => d.id !== delegateUid).map(ms);
      if (own.exists) candidates.push(ms(own));
      const newest = pickNewestMembership(candidates);
      const m: Record<string, unknown> = newest ? newest.data : {};
      if (Array.isArray(m.orgIds)) orgIds.push(...m.orgIds);
      if (Array.isArray(m.companyIds)) companyIds.push(...m.companyIds);
    } catch (e) {
      console.error("onDeviceUnbindRequestCreated membership lookup failed",
        String((e as Error)?.message ?? e));
    }
  }
  return unbindScopeKeys(orgIds, companyIds);
}

export const onDeviceUnbindRequestCreated = functions.firestore
  .document("device_unbind_requests/{requestId}")
  .onCreate(async (snap, context) => {
    const data = snap.data() || {};
    let scopeKeys = readScopeKeys(data);
    if (scopeKeys.length === 0) {
      scopeKeys = await resolveScopeKeys(data);
      if (scopeKeys.length > 0) {
        try {
          await snap.ref.update({scopeKeys});
        } catch (e) {
          console.error("onDeviceUnbindRequestCreated scopeKeys write failed",
            context.params.requestId, String((e as Error)?.message ?? e));
        }
      }
    }
    const notifications = unbindRequestNotifications(
      context.params.requestId as string, data, scopeKeys);
    for (const n of notifications) {
      try {
        await getFirestore().collection("notifications").doc(n.id).create({
          ...n.doc,
          createdAt: FieldValue.serverTimestamp(),
        });
      } catch (e) {
        // Already sent (a retried event): nothing to do.
        if ((e as {code?: number}).code !== 6) throw e;
      }
    }
  });
