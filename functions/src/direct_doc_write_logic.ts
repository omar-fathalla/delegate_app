/**
 * TAS-543: pure helpers of onDelegateDirectDocWrite (the trigger on the
 * delegate copies that sees a document written `pending` straight from a
 * client, not through a callable).
 *
 * User decisions: 30 Nov (the delegate's own ID card waits for review and is
 * not applied until approved; super admin / technical support are alerted
 * for a photo or receipt) and 10 Dec («يفضل اكتف عادي»: a direct ID change by
 * anyone who is not the supervisor never changes the delegate's status).
 */
import {delegateAuthUids} from "./delegate_login_logic";
import {SUPERVISOR_ID_REUPLOAD_REASON} from "./supervisor_delegate_doc_reupload_logic";
import {PROPOSED_ID_ENTRY, PROPOSED_ID_TOP_FIELDS} from "./doc_reupload_request_logic";

type Data = Record<string, unknown>;

export type WriterKind = "self" | "client_other" | "server";

/**
 * Who wrote the delegate copy, from the event's auth context.
 * - self: a client write (api_key) by the delegate itself (its Auth uid is
 *   the doc id, or dlg_<sha256(doc id)> since TAS-541);
 * - client_other: any other client write (company / chain admin, marketing,
 *   supervisor while the delegate is not active);
 * - server: anything else (service_account, system, unknown (Admin SDK),
 *   unauthenticated), so callables, reviews, autoLink and this trigger's own
 *   revert are never treated as a direct upload.
 */
export function classifyWriter(authType: unknown, authId: unknown, delegateUid: string): WriterKind {
  if (authType !== "api_key") return "server";
  const id = typeof authId === "string" ? authId.trim() : "";
  if (!id) return "client_other";
  return delegateAuthUids(delegateUid).includes(id) ? "self" : "client_other";
}

/** Rollout switch (functions env DIRECT_DOC_REVIEW_MODE). Default `log`. */
export type DirectDocReviewMode = "log" | "request" | "full";

export function directDocReviewMode(env: NodeJS.Dict<string> = process.env): DirectDocReviewMode {
  const v = String(env.DIRECT_DOC_REVIEW_MODE || "").trim().toLowerCase();
  return v === "request" || v === "full" ? v : "log";
}

const WATCHED_ENTRY_FIELDS = ["documentURL", "documentPath", "secondaryURL", "secondaryPath", "uploadedAt"];

function entries(documents: unknown): Data[] {
  return Array.isArray(documents) ?
    documents.filter((e): e is Data => !!e && typeof e === "object" && !Array.isArray(e)) :
    [];
}

function entryFor(documents: unknown, key: string): Data | undefined {
  return entries(documents).find((e) => String(e.documentKey || "") === key);
}

function statusOf(e: Data | undefined): string {
  return String(e?.documentStatus || "").trim().toLowerCase();
}

function fileChanged(before: Data | undefined, after: Data | undefined): boolean {
  if (!after) return false;
  return WATCHED_ENTRY_FIELDS.some((f) => String(before?.[f] ?? "") !== String(after[f] ?? ""));
}

/**
 * Document keys whose file changed in this write (documentURL / Path,
 * secondaryURL / Path or uploadedAt) and that are `pending` after it. A
 * review (status only) or the trigger's revert (back to approved) is never
 * one of them.
 */
export function directPendingDocKeys(beforeDocs: unknown, afterDocs: unknown): string[] {
  const out: string[] = [];
  for (const a of entries(afterDocs)) {
    const key = String(a.documentKey || "").trim();
    if (!key || out.includes(key)) continue;
    if (statusOf(a) !== "pending") continue;
    if (fileChanged(entryFor(beforeDocs, key), a)) out.push(key);
  }
  return out;
}

/**
 * Only a working delegate (active) or one waiting for its supervisor's ID
 * card: registration and web approvals (other pending delegates) never open
 * a doc_reupload request.
 */
export function directWriteEligible(after: Data): boolean {
  const st = String(after.status || "").trim().toLowerCase();
  if (st === "active") return true;
  return st === "pending" && String(after.statusReason || "") === SUPERVISOR_ID_REUPLOAD_REASON;
}

export const ID_TOP_FIELDS = Object.keys(PROPOSED_ID_TOP_FIELDS);

function stable(v: unknown): string {
  if (Array.isArray(v)) return `[${v.map(stable).join(",")}]`;
  if (v && typeof v === "object") {
    const o = v as Data;
    return `{${Object.keys(o).sort().map((k) => `${JSON.stringify(k)}:${stable(o[k])}`).join(",")}}`;
  }
  return JSON.stringify(v ?? null);
}

/** The ID card as stored on a copy: the 4 top-level fields + the entry. */
export function idSnapshot(data: Data): string {
  const top: Data = {};
  for (const f of ID_TOP_FIELDS) top[f] = data[f] ?? null;
  return stable({top, entry: entryFor(data.documents, "nationalityId") ?? null});
}

export function idChanged(before: Data, after: Data): boolean {
  return idSnapshot(before) !== idSnapshot(after);
}

/**
 * The revert of an ID card the delegate wrote itself: the 4 top-level
 * fields from [before] (null = delete) and the current documents with only
 * the nationalityId entry put back (another entry changed meanwhile stays).
 */
export function idRevertPatch(current: Data, before: Data): {top: Record<string, unknown>; documents: Data[]} {
  const top: Record<string, unknown> = {};
  for (const f of ID_TOP_FIELDS) top[f] = before[f] === undefined ? null : before[f];
  const old = entryFor(before.documents, "nationalityId");
  const docs = entries(current.documents).map((e) => ({...e}));
  const idx = docs.findIndex((e) => String(e.documentKey || "") === "nationalityId");
  if (old) {
    if (idx >= 0) docs[idx] = {...old};
    else docs.push({...old});
  } else if (idx >= 0) {
    docs.splice(idx, 1);
  }
  return {top, documents: docs};
}

/** The new ID card for the request (applied only when approved). */
export function proposedIdFields(after: Data): Data {
  const out: Data = {};
  for (const [field, proposed] of Object.entries(PROPOSED_ID_TOP_FIELDS)) {
    const v = after[field];
    if (typeof v === "string" && v.trim()) out[proposed] = v;
  }
  const entry = entryFor(after.documents, "nationalityId");
  out[PROPOSED_ID_ENTRY] = entry ? {...entry} : {documentKey: "nationalityId", documentStatus: "pending"};
  return out;
}

/** docTypes (the supervisor callable's names) of the changed keys. */
export function docTypesFor(keys: string[], before: Data, after: Data): string[] {
  const out: string[] = [];
  for (const k of keys) {
    if (k !== "nationalityId") {
      out.push(k);
      continue;
    }
    const b = entryFor(before.documents, k);
    const a = entryFor(after.documents, k);
    const front = String(b?.documentURL ?? "") !== String(a?.documentURL ?? "") ||
      String(b?.documentPath ?? "") !== String(a?.documentPath ?? "") ||
      String(before.nationalIdFrontUrl ?? "") !== String(after.nationalIdFrontUrl ?? "") ||
      String(before.nationalIdFrontPath ?? "") !== String(after.nationalIdFrontPath ?? "");
    const back = String(b?.secondaryURL ?? "") !== String(a?.secondaryURL ?? "") ||
      String(b?.secondaryPath ?? "") !== String(a?.secondaryPath ?? "") ||
      String(before.nationalIdBackUrl ?? "") !== String(after.nationalIdBackUrl ?? "") ||
      String(before.nationalIdBackPath ?? "") !== String(after.nationalIdBackPath ?? "");
    if (front || !back) out.push("nationalIdFront");
    if (back) out.push("nationalIdBack");
  }
  return out;
}

const CARD_FIELDS: Record<string, string[]> = {
  personalPhoto: ["profileImageUrl", "personalPhotoURL", "photoURL", "profileImagePath"],
  nationalityId: ID_TOP_FIELDS,
  paymentReceipt: ["receiptImageUrl", "receiptImagePath"],
};

/** The request card's file fields (what the reviewer sees) from the new copy. */
export function cardFieldsFromAfter(after: Data, keys: string[]): Record<string, string> {
  const out: Record<string, string> = {};
  for (const k of keys) {
    for (const f of CARD_FIELDS[k] || []) {
      const v = after[f];
      if (typeof v === "string" && v.trim()) out[f] = v;
    }
  }
  return out;
}

/** requestedByRole of a client writer, from its users doc role. */
export function uploaderRoleOf(writer: WriterKind, usersRole: unknown): string {
  if (writer === "self") return "delegate";
  const r = String(usersRole || "").trim().toLowerCase().replace(/[\s-]+/g, "_");
  if (r === "supervisor" || r === "company_supervisor") return "supervisor";
  if (r === "admin" || r === "company_admin" || r === "companyadmin") return "admin";
  if (["org_admin", "orgadmin", "organization_admin", "organizationadmin"].includes(r)) return "orgAdmin";
  if (r.includes("marketing")) return "marketing";
  return r || "staff";
}
