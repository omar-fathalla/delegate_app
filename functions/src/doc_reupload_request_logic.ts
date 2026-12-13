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
/**
 * Legacy pointer on the delegate doc to its one open doc_reupload request
 * (TAS-534). TAS-543 replaced it with the lock doc below: nothing writes it
 * any more, the review paths only delete a leftover one.
 */
export const OPEN_DOC_REUPLOAD_FIELD = "openDocReuploadRequestId";
/**
 * TAS-543: doc_reupload_open/{delegateUid} = {requestId}. One fixed doc per
 * delegate, read and written (tx.set) inside every transaction that opens,
 * extends or closes the request, so two writers never open two requests.
 */
export const DOC_REUPLOAD_LOCKS = "doc_reupload_open";
/** TAS-543: the ID card a delegate wrote itself waits here until approved. */
export const PROPOSED_ID_TOP_FIELDS: Record<string, string> = {
  nationalIdFrontUrl: "proposedNationalIdFrontUrl",
  nationalIdFrontPath: "proposedNationalIdFrontPath",
  nationalIdBackUrl: "proposedNationalIdBackUrl",
  nationalIdBackPath: "proposedNationalIdBackPath",
};
export const PROPOSED_ID_ENTRY = "proposedNationalityIdEntry";
/** Set when a proposed ID card was rejected while other documents still wait. */
export const PROPOSED_ID_REJECTED = "proposedIdRejected";
/** User decision 2026-11-29: remind after 24 hours without a review. */
export const DOC_REUPLOAD_SLA_MS = 24 * 60 * 60 * 1000;

const DOC_LABELS: Record<string, string> = {
  nationalityId: "البطاقة",
  personalPhoto: "الصورة الشخصية",
  paymentReceipt: "إيصال الدفع",
};

/** TAS-543: the request carries an ID card that is not on the delegate yet. */
export function hasProposedId(req: Record<string, unknown> | null | undefined): boolean {
  const e = req?.[PROPOSED_ID_ENTRY];
  return !!e && typeof e === "object" && !Array.isArray(e);
}

/**
 * TAS-543: approving a proposed ID card: the documents with the proposed
 * nationalityId entry (approved) and the top-level card fields to write
 * (null = delete the field). Null when the request has no proposal.
 */
export function applyProposedId(
  documents: unknown,
  req: Record<string, unknown>,
  reviewerUid: string,
  at: string,
): {documents: Record<string, unknown>[]; top: Record<string, string | null>} | null {
  if (!hasProposedId(req)) return null;
  const docs: Record<string, unknown>[] = Array.isArray(documents) ?
    documents.filter((e): e is Record<string, unknown> => !!e && typeof e === "object").map((e) => ({...e})) :
    [];
  const entry: Record<string, unknown> = {
    ...(req[PROPOSED_ID_ENTRY] as Record<string, unknown>),
    documentKey: "nationalityId",
    documentStatus: "approved",
    reviewedBy: reviewerUid,
    reviewedAt: at,
  };
  delete entry.rejectionReason;
  const idx = docs.findIndex((e) => String(e.documentKey || "") === "nationalityId");
  if (idx >= 0) docs[idx] = entry;
  else docs.push(entry);
  const top: Record<string, string | null> = {};
  for (const [field, proposed] of Object.entries(PROPOSED_ID_TOP_FIELDS)) {
    const v = req[proposed];
    top[field] = typeof v === "string" && v.trim() ? v : null;
  }
  return {documents: docs, top};
}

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

const UPLOADER_LABELS: Record<string, string> = {
  supervisor: "المشرف",
  admin: "أدمن الشركة",
  orgAdmin: "أدمن السلسلة",
  marketing: "التسويق",
};

/** Arabic label of the role that wrote a document (TAS-543). */
export function uploaderLabel(role: string): string {
  return UPLOADER_LABELS[role] || "";
}

export function docReuploadAlertText(opts: {
  kind: "new" | "reminder";
  delegateName: string;
  docKeys: string[];
  supervisorName: string;
  /** TAS-543: who wrote the document ("delegate", "admin", ...); default supervisor. */
  uploaderRole?: string;
}): {title: string; body: string} {
  const docs = opts.docKeys.map(docLabel).join(" و");
  const who = opts.delegateName || "مندوب";
  if (opts.kind === "reminder") {
    return {
      title: "تذكير: مستندات مستنية مراجعة",
      body: `${docs} للمندوب ${who} مستنية المراجعة من أكتر من 24 ساعة.`,
    };
  }
  const role = opts.uploaderRole || "supervisor";
  if (role === "delegate") {
    return {title: "مستندات جديدة مستنية مراجعة", body: `المندوب ${who} غيّر ${docs} بنفسه.`};
  }
  const label = uploaderLabel(role) || "حد من الإدارة";
  return {
    title: "مستندات جديدة مستنية مراجعة",
    body: `${opts.supervisorName ? `${label} ${opts.supervisorName}` : label} غيّر ${docs} للمندوب ${who}.`,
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
  /** TAS-543: "supervisor" (default), "uploader" (other staff) or "delegate" (own upload). */
  audience?: "supervisor" | "uploader" | "delegate";
}): {title: string; body: string} {
  const docs = opts.docKeys.map(docLabel).join(" و") || "المستندات";
  const who = opts.delegateName || "المندوب";
  const why = opts.reason ? ` السبب: ${opts.reason}.` : "";
  if (opts.audience === "delegate") {
    return {title: "المستندات اترفضت", body: `${docs} اللي رفعتها اترفضت.${why} ارفع نسخة جديدة من البروفايل.`};
  }
  if (opts.audience === "uploader") {
    return {title: "المستندات اترفضت", body: `${docs} اللي رفعتها للمندوب ${who} اترفضت.${why} ارفع نسخة جديدة.`};
  }
  return {
    title: "المستندات اترفضت",
    body: `${docs} اللي رفعتها للمندوب ${who} اترفضت.${why} ارفع نسخة جديدة علشان المندوب يرجع يشتغل.`,
  };
}
