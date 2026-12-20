import {autoApproveReasonText} from "./paymob_auto_approve_logic";
import {isLiveDelegateCopy} from "./delegate_identity";
import {
  isOpenRequestStatus,
  planRequestOnDelegateDeleted,
  requestHoldsIdentity,
  requestOwnerUid,
} from "./check_delegate_duplicate_logic";
import {requestTypeValue} from "./request_type";

/**
 * TAS-914: the update onDelegateLinkDeleted writes on one of a deleted
 * delegate's requests, shared with the orphan-requests script so both write
 * the same fields. `now` / `remove` are FieldValue.serverTimestamp() and
 * FieldValue.delete() (passed in so this file stays pure).
 *  - cancel: closed, with the reason fields;
 *  - mark + approved: the marker only (status and payment history stay);
 *  - mark + paid open: leaves the Paymob auto-approval queue and waits for
 *    staff (refund); approvals refuse it (TAS-749).
 */
export function buildDeletedRequestUpdate(
  action: "cancel" | "mark",
  data: Record<string, unknown>,
  marker: Record<string, unknown>,
  sentinels: {now: unknown; remove: unknown},
): Record<string, unknown> {
  const {now, remove} = sentinels;
  if (action === "cancel") {
    return {
      ...marker,
      status: "cancelled",
      statusReason: "delegate_deleted",
      cancelledReason: "delegate_deleted",
      updatedAt: now,
    };
  }
  if (String(data.status || "") === "approved") return {...marker};
  return {
    ...marker,
    needsReview: true,
    autoApproveBlocked: "delegate_deleted",
    autoApproveBlockedText: autoApproveReasonText("delegate_deleted"),
    autoApproveQueue: remove,
    updatedAt: now,
  };
}

export type OrphanRequestCategory =
  | "not_open" // closed, already marked, or nothing to do
  | "no_owner" // names nobody: for information only
  | "info_new_delegate" // a pending new_delegate may have no copy yet (TAS-487)
  | "info_renewal" // billing: left to staff
  | "has_live_copy"
  | "dead_copies_only" // only ghosts / deleted copies: applied with an explicit flag
  | "orphan"; // owner has no copy at all: applied

/** Categories the script may write to; dead copies only with the flag. */
export function orphanCategoryApplies(category: OrphanRequestCategory, includeDeadCopies: boolean): boolean {
  return category === "orphan" || (includeDeadCopies && category === "dead_copies_only");
}

/**
 * TAS-914: one request vs. its owner's copies. `copies` are the owner's
 * delegate docs under organizations/{o}/companies/{c}/delegates (by doc id or
 * by `uid`), as read by the caller.
 */
export function classifyOrphanRequest(input: {
  data: Record<string, unknown>;
  docId: string;
  copies: Array<Record<string, unknown>>;
}): {category: OrphanRequestCategory; owner: string; action: "skip" | "cancel" | "mark"} {
  const {data, docId, copies} = input;
  const type = requestTypeValue(data.requestType);
  const status = String(data.status || "").trim().toLowerCase();
  const openDelete = type === "delete_delegate" && (status === "pending" || status === "action_required");
  const owner = requestOwnerUid(data, docId);
  if (data.delegateDeletedAt != null || !isOpenRequestStatus(data.status) ||
    (!requestHoldsIdentity(data) && !openDelete)) {
    return {category: "not_open", owner, action: "skip"};
  }
  if (!owner) return {category: "no_owner", owner, action: "skip"};
  if (type === "new_delegate" && status !== "approved") return {category: "info_new_delegate", owner, action: "skip"};
  if (type === "renewal") return {category: "info_renewal", owner, action: "skip"};
  const live = copies.filter((c) => isLiveDelegateCopy(c)).length;
  if (live > 0) return {category: "has_live_copy", owner, action: "skip"};
  const action = planRequestOnDelegateDeleted(data);
  if (action === "skip") return {category: "not_open", owner, action};
  return {category: copies.length > 0 ? "dead_copies_only" : "orphan", owner, action};
}
