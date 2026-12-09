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
