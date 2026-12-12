import {normalizeRoleKey} from "./staff_phone_lookup_logic";
import {
  HOLD_BILLING_CYCLE_RESET,
  HOLDS_MODE_AUTHORITATIVE,
  deriveStatus,
  parseHolds,
  statusReasonFromHolds,
  type Holds,
} from "./holds";
import {parseDelegatePath, skipReasonForDelegate} from "./billing_cycle";

const SUPERVISOR = new Set(["supervisor", "company_supervisor"]);

/** Must match profile_screen doc types that supervisors may replace. */
export const SUPERVISOR_REUPLOAD_DOC_TYPES = new Set([
  "personalPhoto",
  "nationalIdFront",
  "nationalIdBack",
  "paymentReceipt",
]);

export function isKnownSupervisorReuploadDocType(docType: string): boolean {
  return SUPERVISOR_REUPLOAD_DOC_TYPES.has(docType);
}

export function documentKeyForDocType(docType: string): string {
  if (docType === "nationalIdFront" || docType === "nationalIdBack") return "nationalityId";
  return docType;
}

/**
 * TAS-331: sets the re-uploaded file on a documents[] entry. [newUrl] is the
 * legacy download URL ("" once write_legacy_storage_urls is off); [newPath]
 * the Storage object path, written as documentPath / secondaryPath. Without
 * a path the entry's previous path is removed, so a stale path never
 * outlives the file it pointed to (readers pick the path first).
 */
export function setEntryRef(
  base: Record<string, unknown>,
  docType: string,
  newUrl: string,
  newPath?: string,
): void {
  const path = String(newPath || "").trim();
  const set = (urlKey: string, pathKey: string) => {
    base[urlKey] = newUrl;
    if (path) base[pathKey] = path;
    else delete base[pathKey];
  };
  if (docType === "nationalIdFront") {
    set("documentURL", "documentPath");
    if (base.secondaryURL === undefined) base.secondaryURL = "";
  } else if (docType === "nationalIdBack") {
    set("secondaryURL", "secondaryPath");
    if (base.documentURL === undefined) base.documentURL = "";
  } else {
    set("documentURL", "documentPath");
  }
}

export function mergeReuploadedDocument(
  raw: unknown,
  docType: string,
  newUrl: string,
  at: string,
  newPath?: string,
): Record<string, unknown>[] {
  const key = documentKeyForDocType(docType);
  const docs: Record<string, unknown>[] = Array.isArray(raw)
    ? raw.filter((e): e is Record<string, unknown> => !!e && typeof e === "object")
    : [];
  const idx = docs.findIndex((d) => String(d.documentKey || "") === key);
  const base: Record<string, unknown> =
    idx >= 0 ? {...docs[idx]} : {documentKey: key};

  setEntryRef(base, docType, newUrl, newPath);
  base.uploadedAt = at;
  delete base.rejectionReason;
  base.documentStatus = "pending";
  delete base.reviewedBy;
  delete base.reviewedAt;

  if (idx >= 0) docs[idx] = base;
  else docs.push(base);
  return docs;
}

/**
 * TAS-331: top-level Storage path field for [docType]: the new path, or
 * null (= delete the field) when the caller sent only a URL, so an old
 * path never sits next to a newer URL.
 */
export function pathFieldsForDocType(
  docType: string,
  newPath: string,
): Record<string, string | null> {
  const v = String(newPath || "").trim() || null;
  switch (docType) {
    case "personalPhoto":
      return {profileImagePath: v};
    case "nationalIdFront":
      return {nationalIdFrontPath: v};
    case "nationalIdBack":
      return {nationalIdBackPath: v};
    case "paymentReceipt":
      return {receiptImagePath: v};
    default:
      return {};
  }
}

export function urlFieldsForDocType(
  docType: string,
  newUrl: string,
): Record<string, string> {
  if (!isKnownSupervisorReuploadDocType(docType)) return {};
  switch (docType) {
    case "personalPhoto":
      return {profileImageUrl: newUrl, personalPhotoURL: newUrl, photoURL: newUrl};
    case "nationalIdFront":
      return {nationalIdFrontUrl: newUrl};
    case "nationalIdBack":
      return {nationalIdBackUrl: newUrl};
    case "paymentReceipt":
      return {receiptImageUrl: newUrl};
    default:
      return {};
  }
}

export type SupervisorDocReuploadDecision =
  | {ok: true}
  | {ok: false; reason: string};

export function decideSupervisorDocReupload(
  caller: {
    role: unknown;
    organizationUID?: unknown;
    companyUID?: unknown;
    uid: string;
  },
  target: {
    delegateUid: string;
    organizationUID: string;
    companyUID: string;
    status: unknown;
    statusReason?: unknown;
  },
  docType?: string,
): SupervisorDocReuploadDecision {
  const role = normalizeRoleKey(caller.role);
  if (!SUPERVISOR.has(role)) return {ok: false, reason: "caller_not_supervisor"};
  const callerOrg = String(caller.organizationUID || "").trim();
  const callerCo = String(caller.companyUID || "").trim();
  // Target org/company come from the stored delegate doc (server), never the client.
  const delegateOrg = String(target.organizationUID || "").trim();
  const delegateCo = String(target.companyUID || "").trim();
  if (!callerOrg || !callerCo || !delegateOrg || !delegateCo) {
    return {ok: false, reason: "out_of_scope"};
  }
  if (callerOrg !== delegateOrg || callerCo !== delegateCo) {
    return {ok: false, reason: "out_of_scope"};
  }
  const st = String(target.status || "").trim().toLowerCase();
  // TAS-534 (user decision 2026-11-29): while the delegate waits for the
  // review of an ID card this supervisor flow replaced, the supervisor may
  // replace the card again (front or back, or after a rejection). Photo and
  // receipt still need an active delegate.
  const idReuploadPending = st === "pending"
    && String(target.statusReason || "") === SUPERVISOR_ID_REUPLOAD_REASON
    && reuploadSetsDelegatePending(String(docType || ""));
  if (st !== "active" && !idReuploadPending) return {ok: false, reason: "delegate_not_active"};
  if (caller.uid === target.delegateUid) return {ok: false, reason: "self"};
  return {ok: true};
}
/**
 * TAS-373 (user decision 2026-11-27, replaces the 2026-11-15 rule): a
 * supervisor replacing the delegate's ID card sends the delegate back to
 * review (`pending` + this reason); a new personal photo or payment receipt
 * keeps the delegate `active` (the document itself is still `pending`).
 */
export const SUPERVISOR_ID_REUPLOAD_REASON = "supervisor_id_reupload";

export function reuploadSetsDelegatePending(docType: string): boolean {
  return docType === "nationalIdFront" || docType === "nationalIdBack";
}

// TAS-875: the sign-out code and text are in force_logout_logic.ts
// (ID_CARD_CHANGED_LOGOUT_CODE / ID_CARD_CHANGED_LOGOUT_MESSAGE).

/**
 * TAS-857 (Grok note 2): the upload really moves the delegate from `active`
 * to `pending` (the ID card changed on an active copy). A second side of the
 * card on a copy that is already `pending` does not sign the person out
 * again (each write wakes the delegate triggers on every copy).
 */
export function reuploadClosesSessions(currentStatus: unknown, docType: string): boolean {
  const status = typeof currentStatus === "string" ? currentStatus.trim().toLowerCase() : "";
  return status === "active" && reuploadSetsDelegatePending(docType);
}

/**
 * After a privileged review of a document: the delegate goes back to
 * `active` when it is `pending` only because a supervisor replaced the ID
 * card and that ID document is now approved.
 */
export function idReviewRestoresActive(
  delegate: Record<string, unknown> | null | undefined,
  documentsAfterReview: unknown,
): boolean {
  const d = delegate || {};
  if (String(d.status || "").trim().toLowerCase() !== "pending") return false;
  if (String(d.statusReason || "") !== SUPERVISOR_ID_REUPLOAD_REASON) return false;
  const docs = Array.isArray(documentsAfterReview) ? documentsAfterReview : [];
  const id = docs.find((e) => e && typeof e === "object" &&
    String((e as Record<string, unknown>).documentKey || "") === "nationalityId") as
    Record<string, unknown> | undefined;
  return !!id && String(id.documentStatus || "").trim().toLowerCase() === "approved";
}

/**
 * TAS-608: where the billing period's reset came from, for the ID-review
 * restore. "web" = the web «فترة جديدة» button (it writes status suspended
 * itself, also in shadow), "app" = an app startBillingCycle run, "" = none.
 */
export type IdReviewResetSource = "" | "app" | "web";

export interface IdReviewBillingCtx {
  /** organizations/{org}/companies/{co}/delegates/{uid} */
  path: string;
  periodCode: string;
  resetSource: IdReviewResetSource;
  cycleId?: string;
  /** delegate_requests/{uid} is an approved app new_delegate (isAppAddedRegistration). */
  appAddedRequest: boolean;
  /** subscription_coverage/{periodCode}_{uid} is paid. */
  paidCoverage: boolean;
  /** An app startBillingCycle run exists for the period (also when the web reset too). */
  hasAppRun?: boolean;
  mode: string;
  actor: string;
  at: string;
}

export interface IdReviewRestorePlan {
  /** status written on the delegate doc. */
  status: "active" | "suspended";
  /** statusReason written (null = delete it). */
  statusReason: string | null;
  holds: Holds;
  holdAdded: boolean;
  /** A billing_cycle_reset hold of another period is deleted. */
  holdRemoved: boolean;
  /** isPrinted: false (held for the new period). */
  unprint: boolean;
  statusVersion: number;
  history: Record<string, unknown>;
}

export const ID_REVIEW_RESTORE_SOURCE = "idReviewRestore";

/**
 * TAS-608 (user decision 30 Nov, option 1): the delegate whose ID card a
 * supervisor replaced was `pending` while a billing period reset ran, so the
 * reset skipped it. When the card is approved it does not simply go back to
 * `active`: the same skip rules as the reset (skipReasonForDelegate on the
 * delegate as if it were active) decide whether it gets the
 * billing_cycle_reset hold. App delegates (source app, app new_delegate,
 * paid coverage, paid subscription) are never held here.
 *
 * Written status: derived from the holds (deriveStatus("active", holds)).
 * In shadow mode an app reset only adds the shadow hold (like the reset
 * itself, which does not write status in shadow); a web reset writes
 * `suspended` + `billing_cycle_reset` in every mode, as the web button does.
 * Returns null when the review does not restore (idReviewRestoresActive).
 */
export function planIdReviewRestore(
  delegate: Record<string, unknown> | null | undefined,
  documentsAfterReview: unknown,
  ctx: IdReviewBillingCtx,
): IdReviewRestorePlan | null {
  if (!idReviewRestoresActive(delegate, documentsAfterReview)) return null;
  const d = delegate || {};
  const authoritative = ctx.mode === HOLDS_MODE_AUTHORITATIVE;
  const hasAppRun = ctx.hasAppRun ?? ctx.resetSource === "app";
  const current = parseHolds(d.holds);
  // The reset hold never decides who is exempt: skipReasonForDelegate checks
  // already_held before source_app / paid_*, so a paid or app delegate with
  // a reset hold would be held again (Grok #756 review 10:11). The skip runs
  // on the holds without it; a reset hold of another period is stale (Grok
  // #756 point 2: nothing removes it after the delegate paid).
  const existing = current[HOLD_BILLING_CYCLE_RESET];
  const base: Holds = {...current};
  delete base[HOLD_BILLING_CYCLE_RESET];
  let needsReset = false;
  const parsed = parseDelegatePath(ctx.path);
  if (ctx.resetSource && parsed && ctx.periodCode) {
    const uid = String(d.uid || "").trim() || parsed.uid;
    const skip = skipReasonForDelegate(
      ctx.path,
      {...d, status: "active", holds: base},
      parsed.orgId,
      ctx.periodCode,
      new Set(ctx.appAddedRequest ? [uid] : []),
      new Set(ctx.paidCoverage ? [uid] : []),
    );
    needsReset = skip === null;
  }
  const keepCurrent = needsReset && !!existing && String(existing.periodCode || "") === ctx.periodCode;
  // The hold is written where a hold drives the status (authoritative) or
  // where the app run keeps its shadow holds. After a web reset in shadow
  // only status / statusReason are written, like the web button: the web
  // brings the delegate back when it pays and never touches holds.
  const holdAdded = needsReset && !keepCurrent && (authoritative || hasAppRun);
  const next: Holds = {...base};
  if (keepCurrent && existing) next[HOLD_BILLING_CYCLE_RESET] = existing;
  if (holdAdded) {
    next[HOLD_BILLING_CYCLE_RESET] = {
      at: ctx.at,
      by: ctx.actor,
      source: ID_REVIEW_RESTORE_SOURCE,
      periodCode: ctx.periodCode,
      ...(ctx.cycleId ? {cycleId: ctx.cycleId} : {}),
    };
  }
  // A reset hold that does not apply (exempt: paid / app delegate, no reset
  // this period, or a stale one) is removed in both modes: nothing else ever
  // removes it, and in shadow it would turn into a wrong suspension at the
  // authoritative flip.
  const holdRemoved = !!existing && !keepCurrent && !holdAdded;
  const stored: Holds = authoritative || holdAdded || holdRemoved ? next : current;
  const derived = deriveStatus("active", next);
  let status: "active" | "suspended" = "active";
  let statusReason: string | null = null;
  if (authoritative) {
    status = derived === "suspended" ? "suspended" : "active";
    statusReason = status === "suspended" ? statusReasonFromHolds(next) : null;
  } else if (needsReset && ctx.resetSource === "web") {
    status = "suspended";
    statusReason = HOLD_BILLING_CYCLE_RESET;
  }
  // Grok #756 point 1: held for the new period = out of the card print
  // queue, like the web button and the authoritative run.
  const unprint = status === "suspended" && needsReset;
  const statusVersion = (Number(d.statusVersion) || 0) + 1;
  return {
    status,
    statusReason,
    holds: stored,
    holdAdded,
    holdRemoved,
    unprint,
    statusVersion,
    history: {
      from: String(d.status || "") || null,
      to: status,
      derivedStatus: derived,
      holdAdded: holdAdded ? HOLD_BILLING_CYCLE_RESET : null,
      holdRemoved: holdRemoved ? HOLD_BILLING_CYCLE_RESET : null,
      by: ctx.actor,
      source: ID_REVIEW_RESTORE_SOURCE,
      at: ctx.at,
      mode: ctx.mode,
      periodCode: ctx.periodCode || null,
      resetSource: ctx.resetSource || null,
      ...(ctx.cycleId ? {cycleId: ctx.cycleId} : {}),
    },
  };
}
