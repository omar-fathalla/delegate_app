/**
 * TAS-534: pure helpers for the `doc_reupload` delegate request.
 *
 * A supervisor who replaces a document of a delegate opens (or extends) one
 * pending `delegate_requests` doc of this type, so the super admin and the
 * technical support see it in the existing requests page and counter, get an
 * alert, and get a reminder after DOC_REUPLOAD_SLA_MS (user decision
 * 2026-11-29: 24 hours). The request closes when none of its documents is
 * still pending on the delegate.
 */
import {documentKeyForDocType} from "./supervisor_delegate_doc_reupload_logic";

export const DOC_REUPLOAD_REQUEST_TYPE = "doc_reupload";
export const DOC_REUPLOAD_ALERT_TYPE = "delegate_doc_reupload_request";
/** Pointer on the delegate doc to its one open doc_reupload request. */
export const OPEN_DOC_REUPLOAD_FIELD = "openDocReuploadRequestId";
/** User decision 2026-11-29: remind after 24 hours without a review. */
export const DOC_REUPLOAD_SLA_MS = 24 * 60 * 60 * 1000;

const DOC_LABELS: Record<string, string> = {
  nationalityId: "البطاقة",
  personalPhoto: "الصورة الشخصية",
  paymentReceipt: "إيصال الدفع",
};

export function docLabel(docKey: string): string {
  return DOC_LABELS[docKey] || docKey;
}

export function isDocReuploadRequest(req: Record<string, unknown> | null | undefined): boolean {
  return String(req?.requestType || "") === DOC_REUPLOAD_REQUEST_TYPE;
}

/** Union of the request's document keys and the key of [docType]. */
export function addDocKey(existing: unknown, docType: string): string[] {
  const out = Array.isArray(existing) ? existing.filter((k): k is string => typeof k === "string") : [];
  const key = documentKeyForDocType(docType);
  return out.includes(key) ? out : [...out, key];
}

function entryFor(documents: unknown, key: string): Record<string, unknown> | undefined {
  const docs = Array.isArray(documents) ? documents : [];
  return docs.find((e) => e && typeof e === "object" &&
    String((e as Record<string, unknown>).documentKey || "") === key) as Record<string, unknown> | undefined;
}

function statusOf(e: Record<string, unknown> | undefined): string {
  return String(e?.documentStatus || "").trim().toLowerCase();
}

/**
 * State of a doc_reupload request from the delegate's documents: `pending`
 * while any of its keys is still pending, `rejected` when one was rejected,
 * otherwise `approved`.
 */
export function docReuploadOutcome(
  documents: unknown,
  docKeys: unknown,
): "pending" | "approved" | "rejected" {
  const keys = Array.isArray(docKeys) ? docKeys.filter((k): k is string => typeof k === "string") : [];
  if (!keys.length) return "approved";
  const states = keys.map((k) => statusOf(entryFor(documents, k)));
  if (states.some((s) => s === "pending")) return "pending";
  if (states.some((s) => s === "rejected")) return "rejected";
  return "approved";
}

/** Keys of the request that are still pending on the delegate. */
export function pendingDocKeys(documents: unknown, docKeys: unknown): string[] {
  const keys = Array.isArray(docKeys) ? docKeys.filter((k): k is string => typeof k === "string") : [];
  return keys.filter((k) => statusOf(entryFor(documents, k)) === "pending");
}

/** Any docType that maps to [key] (applyPrivilegedDocumentReview takes a docType). */
export function docTypeForKey(key: string): string {
  return key === "nationalityId" ? "nationalIdFront" : key;
}

/** Fixed alert id: one alert per recipient per request and kind (create()). */
export function docReuploadAlertId(
  requestId: string,
  recipientUid: string,
  kind: "new" | "reminder",
): string {
  return `doc_reupload_${kind === "reminder" ? "reminder_" : ""}${requestId}_${recipientUid}`;
}

export function docReuploadAlertText(opts: {
  kind: "new" | "reminder";
  delegateName: string;
  docKeys: string[];
  supervisorName: string;
}): {title: string; body: string} {
  const docs = opts.docKeys.map(docLabel).join(" و");
  const who = opts.delegateName || "مندوب";
  if (opts.kind === "reminder") {
    return {
      title: "تذكير: مستندات مستنية مراجعة",
      body: `${docs} للمندوب ${who} مستنية المراجعة من أكتر من 24 ساعة.`,
    };
  }
  return {
    title: "مستندات جديدة مستنية مراجعة",
    body: `${opts.supervisorName ? `المشرف ${opts.supervisorName}` : "المشرف"} غيّر ${docs} للمندوب ${who}.`,
  };
}

/** ISO createdAt older than the SLA and no reminder sent yet. */
export function docReuploadOverdue(req: Record<string, unknown>, nowMs: number): boolean {
  if (String(req.status || "") !== "pending" || !isDocReuploadRequest(req)) return false;
  if (req.reminderSentAt) return false;
  const created = Date.parse(String(req.createdAt || ""));
  if (!Number.isFinite(created)) return false;
  return nowMs - created >= DOC_REUPLOAD_SLA_MS;
}

/**
 * TAS-534 review (4): the supervisor who sent a rejected request gets one
 * alert (fixed id + create()), so they know to upload another document.
 */
export const DOC_REUPLOAD_REJECTED_ALERT_TYPE = "delegate_doc_reupload_rejected";

export function docReuploadRejectedAlertId(requestId: string): string {
  return `doc_reupload_rejected_${requestId}`;
}

export function docReuploadRejectedAlertText(opts: {
  delegateName: string;
  docKeys: string[];
  reason: string;
}): {title: string; body: string} {
  const docs = opts.docKeys.map(docLabel).join(" و") || "المستندات";
  const who = opts.delegateName || "المندوب";
  const why = opts.reason ? ` السبب: ${opts.reason}.` : "";
  return {
    title: "المستندات اترفضت",
    body: `${docs} اللي رفعتها للمندوب ${who} اترفضت.${why} ارفع نسخة جديدة علشان المندوب يرجع يشتغل.`,
  };
}
