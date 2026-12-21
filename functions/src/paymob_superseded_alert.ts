import {FieldValue, Firestore} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";
import {PushMessaging, sendToUserTokens, tokensForUser} from "./fcm_token_cleanup";
import {
  PRIVILEGED_ALERT_ROLE_VALUES,
  privilegedAlertDoc,
  uniqueRecipientIds,
} from "./delegate_profile_edit_logic";

export const PAYMOB_SUPERSEDED_NOTIFICATION_TYPE = "paymob_superseded_payment";
const ADMIN_ALERTS = "admin_alerts";

/** TAS-258: one device uses send (as before); several use sendEachForMulticast. */
export type PaymobMessaging = PushMessaging;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function formatAmountEgp(amountCents: number, currency: string): string {
  const cur = str(currency).toUpperCase() || "EGP";
  const major = amountCents / 100;
  return `${major.toFixed(2)} ${cur}`;
}

async function privilegedRecipientUids(
  db: Firestore,
): Promise<string[]> {
  const users = await db.collection("users").where("role", "in", [
    ...PRIVILEGED_ALERT_ROLE_VALUES,
  ]).get();
  return uniqueRecipientIds(users.docs.map((d) => d.id));
}

async function sendFcmTokenPush(
  db: Firestore,
  messaging: PaymobMessaging,
  recipientUid: string,
  payload: {
    title: string;
    body: string;
    type: string;
    organizationId: string;
    companyId: string;
    requestId: string;
    attemptId: string;
    txId: string;
  },
): Promise<boolean> {
  const targets = await tokensForUser(db, recipientUid);
  if (targets.length === 0) return false;
  const delivered = await sendToUserTokens(db, messaging, targets, {
    notification: {title: payload.title, body: payload.body},
    android: {
      priority: "high",
      notification: {
        channelId: "task_notifications",
        sound: "default",
      },
    },
    apns: {
      payload: {aps: {sound: "default", badge: 1}},
    },
    data: {
      type: payload.type,
      organizationId: payload.organizationId,
      companyId: payload.companyId,
      requestId: payload.requestId,
      attemptId: payload.attemptId,
      paymobTransactionId: payload.txId,
    },
  });
  return delivered > 0;
}

export interface PaymobSupersededAlertResult {
  adminAlert: boolean;
  notifications: number;
  fcmSent: number;
}

/**
 * Platform alert for a superseded Paymob success (needs manual refund).
 * Writes `admin_alerts/{txId}`, privileged `notifications`, and FCM to staff tokens.
 */
/** TAS-588: the refused-payment reason in Arabic for the admin alert. */
export function refusedReasonText(reason: string): string {
  const map: Record<string, string> = {
    amount_mismatch: "المبلغ المدفوع مختلف عن المطلوب",
    currency_mismatch: "عملة الدفع مختلفة",
    period_mismatch: "فترة الاشتراك خلصت قبل الدفع",
    already_covered: "المناديب متغطيين في طلب تاني",
    delegates_changed: "المناديب في الطلب اتغيروا بعد فتح صفحة الدفع",
    not_payable: "الطلب مش قابل للدفع",
    duplicate_payment: "دفعة تانية لطلب مدفوع قبل كده",
    payment_after_reversal: "دفعة على طلب فلوسه اترجعت",
  };
  return map[reason] ?? reason;
}

export async function notifyPaymobSupersededPaymentRefund(
  db: Firestore,
  opts: {
    requestId: string;
    attemptId: string;
    txId: string;
    amountCents: number;
    currency: string;
    companyUID: string;
    organizationUID: string;
    companyName?: string;
    messaging?: PaymobMessaging;
    /** TAS-588: why the money is refused; absent / "superseded" = an old attempt. */
    reason?: string;
  },
): Promise<PaymobSupersededAlertResult> {
  const reason = str(opts.reason);
  const refused = reason !== "" && reason !== "superseded";
  const title = refused ? "دفعة اترفضت بعد الخصم — استرجاع مطلوب" : "دفعة مكررة — استرجاع مطلوب";
  const amountLabel = formatAmountEgp(opts.amountCents, opts.currency);
  const companyLabel = str(opts.companyName) || "شركة غير محددة";
  const body = [
    refused ? "دفعة اتخصمت واترفضت، ومحتاجة استرجاع." : "دفعة مكررة محتاجة استرجاع.",
    `الشركة: ${companyLabel}`,
    `الطلب: ${opts.requestId}`,
    `المبلغ: ${amountLabel}`,
    `معاملة Paymob: ${opts.txId}`,
    refused ? `السبب: ${refusedReasonText(reason)}` : `محاولة قديمة: ${opts.attemptId}`,
  ].join(" ");
  const ts = FieldValue.serverTimestamp();
  const alertRef = db.collection(ADMIN_ALERTS).doc(opts.txId);
  const alertData = {
    type: PAYMOB_SUPERSEDED_NOTIFICATION_TYPE,
    requestId: opts.requestId,
    attemptId: opts.attemptId,
    paymobTransactionId: opts.txId,
    companyUID: opts.companyUID,
    companyName: companyLabel,
    organizationUID: opts.organizationUID,
    organizationId: opts.organizationUID,
    amountCents: opts.amountCents,
    currency: opts.currency,
    needs_refund: true,
    reason: reason || "superseded",
    createdAt: ts,
  };

  const created = await db.runTransaction(async (tx) => {
    const snap = await tx.get(alertRef);
    if (snap.exists) return false;
    tx.create(alertRef, alertData);
    return true;
  });
  if (!created) {
    return {adminAlert: true, notifications: 0, fcmSent: 0};
  }

  const recipientIds = await privilegedRecipientUids(db);
  if (!recipientIds.length) {
    return {adminAlert: true, notifications: 0, fcmSent: 0};
  }

  const batch = db.batch();
  for (const recipientUid of recipientIds) {
    const ref = db.collection("notifications").doc();
    batch.set(ref, {
      ...privilegedAlertDoc({
        recipientUid,
        title,
        body,
        type: PAYMOB_SUPERSEDED_NOTIFICATION_TYPE,
        senderName: "Paymob",
        senderRole: "system",
        companyUID: opts.companyUID,
        organizationUID: opts.organizationUID,
        requestId: opts.requestId,
      }),
      attemptId: opts.attemptId,
      paymobTransactionId: opts.txId,
      amountCents: opts.amountCents,
      currency: opts.currency,
      needs_refund: true,
      createdAt: ts,
    });
  }
  await batch.commit();

  let fcmSent = 0;
  const messaging = opts.messaging ?? getMessaging();
  for (const recipientUid of recipientIds) {
    try {
      const sent = await sendFcmTokenPush(db, messaging, recipientUid, {
        title,
        body,
        type: PAYMOB_SUPERSEDED_NOTIFICATION_TYPE,
        organizationId: opts.organizationUID,
        companyId: opts.companyUID,
        requestId: opts.requestId,
        attemptId: opts.attemptId,
        txId: opts.txId,
      });
      if (sent) fcmSent += 1;
    } catch (err) {
      console.warn(JSON.stringify({
        event: "paymob_superseded_fcm_failed",
        recipientUid,
        txId: opts.txId,
      }));
    }
  }

  return {adminAlert: true, notifications: recipientIds.length, fcmSent};
}