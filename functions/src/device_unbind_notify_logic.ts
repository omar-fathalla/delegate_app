/**
 * TAS-367: a new device-change request tells the company's supervisors (and
 * company admins) at once, whoever wrote it (the app's submitUnbindRequest or
 * delegateLoginV2 on a device mismatch). One notification per request.
 */
import {SUPERVISOR_BROADCAST_PREFIX} from "./supervisor_broadcast_push";

type Doc = Record<string, unknown> | null | undefined;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/**
 * TAS-738: who may see and approve a device-change request. One key per
 * chain (`org:<id>`) and per company (`co:<id>`) of the delegate, sorted and
 * without repeats. A single array so a list query needs one array-contains.
 */
export function unbindScopeKeys(orgIds: unknown[], companyIds: unknown[]): string[] {
  const keys = new Set<string>();
  for (const o of orgIds || []) {
    const id = str(o);
    if (id) keys.add(`org:${id}`);
  }
  for (const c of companyIds || []) {
    const id = str(c);
    if (id) keys.add(`co:${id}`);
  }
  return Array.from(keys).sort();
}

/** The `scopeKeys` of a request doc (strings only); empty when missing. */
export function readScopeKeys(data: Doc): string[] {
  const raw = (data || {}).scopeKeys;
  if (!Array.isArray(raw)) return [];
  return raw.filter((k): k is string => typeof k === "string" && k !== "");
}

/**
 * TAS-367 / TAS-738: a new pending request tells the supervisors of every
 * company of the delegate. The request's own company keeps the old fixed id
 * (`unbind_request_<id>`); each other company gets `unbind_request_<id>_<co>`,
 * so a retried event sends nothing new.
 */
export function unbindRequestNotifications(requestId: string, data: Doc, scopeKeys: string[] = []):
  {id: string; doc: Record<string, unknown>}[] {
  const d = data || {};
  if (str(d.status) !== "pending") return [];
  const own = str(d.companyUID) || str(d.companyId);
  const companies: string[] = own ? [own] : [];
  for (const key of scopeKeys) {
    if (!key.startsWith("co:")) continue;
    const co = key.slice(3);
    if (co && companies.indexOf(co) === -1) companies.push(co);
  }
  const name = str(d.delegateName) || "مندوب";
  const model = str(d.requestedDeviceModel);
  return companies.map((companyUID) => ({
    // Fixed id: a retried or second write of the same request sends nothing new.
    id: companyUID === own ? `unbind_request_${requestId}` : `unbind_request_${requestId}_${companyUID}`,
    doc: {
      delegateUid: `${SUPERVISOR_BROADCAST_PREFIX}${companyUID}`,
      companyUID,
      companyId: companyUID,
      organizationUID: str(d.organizationUID) || str(d.organizationId),
      title: "طلب تغيير جهاز",
      body: `${name} طالب يدخل من جهاز جديد${model ? ` (${model})` : ""}. راجع الطلب من «فك ربط الأجهزة».`,
      type: "device_unbind_request",
      requestId,
      targetDelegateId: str(d.delegateUid),
      isRead: false,
    },
  }));
}

/** The request's own company only (kept for callers and tests of TAS-367). */
export function unbindRequestNotification(requestId: string, data: Doc):
  {id: string; doc: Record<string, unknown>} | null {
  return unbindRequestNotifications(requestId, data)[0] || null;
}
