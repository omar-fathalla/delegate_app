/**
 * TAS-1191: the supervisor hears what the base chain's admin (فتح الله)
 * decided about a delegate request that was sent from the app or the website:
 * approved, rejected, or sent back for changes. Before this only the request
 * itself changed, and a rejected new delegate is removed with its papers, so
 * the reason was nowhere in the app.
 *
 * The id holds the review time: a request can be sent back twice and each one
 * is announced, while a retried event writes nothing new.
 */
type Doc = Record<string, unknown> | null | undefined;

export type FathallaDecision = "approved" | "rejected" | "action_required";

const DECISIONS: readonly string[] = ["approved", "rejected", "action_required"];

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** What the admin just decided, or null when this change is not a decision. */
export function fathallaDecision(before: Doc, after: Doc): FathallaDecision | null {
  const was = str(before?.status);
  const now = str(after?.status);
  if (was === now || (was !== "pending" && was !== "action_required")) return null;
  return DECISIONS.includes(now) ? now as FathallaDecision : null;
}

/**
 * The delegate that an approval just moved into the base chain (`create`) or
 * out of it (`delete`), or null.
 */
export function baseChainMove(before: Doc, after: Doc): {uid: string; joined: boolean} | null {
  if (fathallaDecision(before, after) !== "approved") return null;
  const action = str(after?.actionType);
  const uid = str(after?.targetDelegateId);
  return uid && (action === "create" || action === "delete") ? {uid, joined: action === "create"} : null;
}

const ACTIONS: Record<string, string> = {
  create: "إضافة المندوب",
  update: "تعديل بيانات المندوب",
  suspend: "إيقاف المندوب",
  activate: "تفعيل المندوب",
  delete: "حذف المندوب",
  new_id: "كارنيه جديد للمندوب",
  lost_id: "بدل فاقد للمندوب",
};

const TEXT: Record<FathallaDecision, {title: string; type: string; done: string}> = {
  approved: {title: "فتح الله وافقت على طلبك", type: "fathalla_request_approved", done: "اتوافق عليه"},
  rejected: {title: "فتح الله رفضت طلبك", type: "fathalla_request_rejected", done: "اترفض"},
  action_required: {title: "فتح الله طلبت تعديل", type: "fathalla_request_changes", done: "محتاج تعديل"},
};

/** The general reason, else the reasons on the refused papers. */
function reasonOf(a: Record<string, unknown>): string {
  const general = str(a.rejectionReason);
  if (general) return general;
  const docs = (a.review as {documents?: unknown} | null | undefined)?.documents;
  if (!Array.isArray(docs)) return "";
  const reasons = docs
    .filter((d) => d && typeof d === "object" && d.status === "rejected")
    .map((d) => str(d.reason))
    .filter((r) => r !== "");
  return [...new Set(reasons)].join("، ");
}

function millis(v: unknown): number {
  const t = v as {toMillis?: () => number} | null | undefined;
  return typeof t?.toMillis === "function" ? t.toMillis() : 0;
}

/** The notification of this decision, or null. */
export function fathallaRequestNotification(
  ids: {orgId: string; companyId: string; requestId: string},
  before: Doc,
  after: Doc,
): {id: string; doc: Record<string, unknown> & {delegateUid: string}} | null {
  const status = fathallaDecision(before, after);
  if (!status) return null;
  const a = after || {};
  const to = str(a.requestedBy);
  if (!to) return null;
  const t = TEXT[status];
  const name = str(a.targetDelegateName);
  const what = `طلب ${ACTIONS[str(a.actionType)] ?? "المندوب"}${name ? ` «${name}»` : ""} ${t.done}`;
  const reason = status === "approved" ? "" : reasonOf(a);
  // `reviewedAt` stays from the first review when a later one does not write it.
  const at = Math.max(millis(a.reviewedAt), millis(a.updatedAt));
  return {
    id: `fathalla_req_${ids.requestId}_${status}_${at}`,
    doc: {
      delegateUid: to,
      // Both spellings: the app reads organizationUID, onNotificationCreated
      // reads organizationId.
      organizationUID: ids.orgId,
      organizationId: ids.orgId,
      companyUID: ids.companyId,
      companyId: ids.companyId,
      title: t.title,
      body: reason ? `${what}: ${reason}` : `${what}.`,
      type: t.type,
      requestId: ids.requestId,
      isRead: false,
      createdBy: "system",
    },
  };
}
