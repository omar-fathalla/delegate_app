/**
 * TAS-780: the one way the server reads delegate_requests.requestType, the
 * same as the rules (get('requestType', 'new_delegate')):
 * - the field is missing -> "new_delegate";
 * - a string -> as written (no trim, no case change; '' stays '');
 * - anything else (null, a number...) -> '' (no known type).
 *
 * No imports on purpose: subscription_logic, approve_delegate_documents_logic
 * and the rest import this file, so it must not import them back.
 */

/** The type of a field value already read (undefined = the field is missing). */
export function requestTypeValue(v: unknown): string {
  if (v === undefined) return "new_delegate";
  return typeof v === "string" ? v : "";
}

/** The type of a delegate_requests document (its data map). */
export function requestTypeOf(req: Record<string, unknown>): string {
  return requestTypeValue(req.requestType);
}

/** TAS-1074: the type names a self-registration (new delegate) request has had. */
const SELF_REGISTRATION_TYPES = new Set(["new_delegate", "new", "newDelegate"]);

/**
 * TAS-1074: a new-delegate (self-registration) request, a missing type
 * included (requestTypeOf). Its person is its own doc id: since TAS-1022 the
 * approval binds it to the request id, even when existingDelegateUid or
 * delegateUid name someone else.
 */
export function isSelfRegistrationRequest(req: Record<string, unknown>): boolean {
  return SELF_REGISTRATION_TYPES.has(requestTypeOf(req));
}

/**
 * TAS-1074: the delegate a delegate_requests document is about: the doc id
 * for a new-delegate request, otherwise existingDelegateUid / delegateUid /
 * uid (then the doc id).
 */
export function requestOwnerUid(req: Record<string, unknown>, docId: string): string {
  if (isSelfRegistrationRequest(req)) return docId;
  const str = (v: unknown) => (typeof v === "string" ? v.trim() : "");
  return str(req.existingDelegateUid) || str(req.delegateUid) || str(req.uid) || docId;
}
