/**
 * TAS-1158: the card print list (HR web) asks for isPrinted == false, which
 * never matches a missing field. App approvals, approveDelegateDocuments and
 * the Paymob auto-approval activate a delegate without writing it, so the
 * delegate trigger sets it once, when the doc becomes active.
 * Pure helper: no I/O.
 */
type Doc = Record<string, unknown> | undefined;

const isActive = (d: Doc) => typeof d?.status === "string" && d.status.trim().toLowerCase() === "active";

/** Only the write that activates the doc: older active docs stay as they are. */
export function needsPrintFlag(before: Doc, after: Doc): boolean {
  return !isActive(before) && isActive(after) && after?.isPrinted === undefined;
}
