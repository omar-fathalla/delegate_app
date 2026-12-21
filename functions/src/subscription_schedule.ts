import {getApps, initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";
import {sweepPaymobAutoApprovals} from "./paymob_auto_approve";
import {finishUnfinishedCompanyDeductions} from "./company_deduction";
import * as functions from "firebase-functions/v1";
import {
  runSubscriptionSuspension,
  runSubscriptionReminders,
  expireAbandonedRenewals,
  finalizeRenewalOnStatusChange,
} from "./subscription_jobs";
import {TIME_ZONE, checkoutTtlMs} from "./subscription_logic";
import {closeOpenHistoryForRequest, expireStaleHistoryAttempts} from "./payment_history";

if (getApps().length === 0) initializeApp();

/**
 * 00:05 Cairo every day. After each period end, unpaid app-added delegates
 * suspend on 16 Jan and 16 Jul (Africa/Cairo), not on 1 Jan / 1 Jul; the
 * first 15 days of January and July are grace (TAS-558). On other days this is a cheap
 * re-check (idempotent).
 *
 * Production (TAS-792, Mohamed 9 Dec 2026): ships in the launch deploy
 * together with HOLDS_AUTHORITY_MODE=authoritative and
 * expireAbandonedSubscriptionRenewals, each with its own written go on the
 * ticket. Runs before 16 Jan are no-ops (free period to 31 Dec, grace
 * 1-15 Jan). Kill switch before 16 Jan: pause or delete this function by
 * name. Never deploy it without that written go.
 */
export const suspendExpiredSubscriptions = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .pubsub.schedule("5 0 * * *")
  .timeZone(TIME_ZONE)
  .onRun(async () => {
    await runSubscriptionSuspension(getFirestore(), new Date());
    return null;
  });

/**
 * 00:08 Cairo daily. On the reminder day (default 14 Cairo days before each
 * period end — 16 Jun and 17 Dec) notifies supervisors with app-added
 * delegates lacking paid coverage for the next period, and on the grace
 * reminder days (default 10 and 15 Jan / Jul, TAS-560) for the current
 * period. Web-added and free-chain-only delegates are excluded.
 * Production (TAS-792, Mohamed 9 Dec 2026): config/subscriptions
 * graceReminderDays = [15, 6, 1] (1, 10 and 15 Jan) and
 * subscriptionReminderDays = 13, so the pre-period reminder goes out on
 * 18 Dec instead of 17 Dec. Deployed with the launch on 9 Dec; matching is by
 * exact day, nothing catches up.
 */
export const remindSupervisorsBeforeSubscriptionPeriodEnd = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .pubsub.schedule("8 0 * * *")
  .timeZone(TIME_ZONE)
  .onRun(async () => {
    const res = await runSubscriptionReminders(getFirestore(), new Date());
    console.log(JSON.stringify({event: "remind_supervisors_subscription", ...res}));
    return null;
  });

/**
 * 00:10 Cairo every day. Expires abandoned pending renewals whose checkout
 * TTL (60 minutes by default) or Cairo-month quote window has passed, and
 * finishes rejected/cancelled renewals still payment-pending, freeing coverage.
 * The 15-minute reconcileSubscriptionPaymentsScheduled job is the primary
 * sweeper; this daily run is a backstop.
 */
export const expireAbandonedSubscriptionRenewals = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 540, memory: "256MB"})
  .pubsub.schedule("10 0 * * *")
  .timeZone(TIME_ZONE)
  .onRun(async () => {
    const now = new Date();
    const res = await expireAbandonedRenewals(getFirestore(), now);
    // TAS-591: also close open history attempts of any request type
    // (new_delegate checkouts never reach the renewal-only expiry).
    const historyExpired = await expireStaleHistoryAttempts(getFirestore(), now, checkoutTtlMs());
    console.log(JSON.stringify({event: "expire_abandoned_renewals", ...res, historyExpired}));
    return null;
  });

/**
 * When staff reject or cancel a renewal, set paymentStatus to a terminal
 * state and release coverage so those delegates can be renewed again.
 */
export const finalizeSubscriptionRenewalOnStatus = functions
  .region("us-central1")
  .firestore.document("delegate_requests/{requestId}")
  .onUpdate(async (change) => {
    const before = (change.before.data() || {}) as Record<string, unknown>;
    const after = (change.after.data() || {}) as Record<string, unknown>;
    await finalizeRenewalOnStatusChange(getFirestore(), change.after.id, before, after);
    // TAS-591: a rejected / cancelled request (any type, new_delegate too)
    // closes its open payment-history attempt. Paid ones are never touched.
    const status = String(after.status || "");
    if ((status === "rejected" || status === "cancelled") && String(before.status || "") !== status) {
      await closeOpenHistoryForRequest(
        getFirestore(),
        change.after.id,
        status === "rejected" ? "staff_rejected" : "cancelled",
      );
    }
    return null;
  });

/**
 * Every 15 minutes. Auto-expires awaiting-payment renewals that passed the
 * checkout TTL so no request stays pending forever, and releases coverage
 * so the user can retry or start a new request.
 */
export const reconcileSubscriptionPaymentsScheduled = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 540, memory: "256MB"})
  .pubsub.schedule("every 15 minutes")
  .timeZone(TIME_ZONE)
  .onRun(async () => {
    const res = await expireAbandonedRenewals(getFirestore(), new Date());
    // TAS-586: finish Paymob auto-approvals a crash or a late orgCompanyCheck left behind.
    const auto = await sweepPaymobAutoApprovals(getFirestore(), new Date());
    // TAS-711 (Grok point 1): finish company_deduction approvals whose apply crashed.
    const companyDeduction = await finishUnfinishedCompanyDeductions(getFirestore(), new Date());
    console.log(JSON.stringify({event: "reconcile_subscription_payments", ...res, autoApprove: auto,
      companyDeductionFinished: companyDeduction}));
    return null;
  });
