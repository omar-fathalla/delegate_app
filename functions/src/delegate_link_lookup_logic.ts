/**
 * TAS-540: pure helpers for onDelegateLinkDeleted's search for other live
 * copies of a delegate (same doc id, another company).
 */
import {DELEGATE_NATIONAL_ID_FIELDS, DELEGATE_PHONE_FIELDS} from "./delegate_identity";

/**
 * Phone fields with a COLLECTION_GROUP index on `delegates`
 * (firestore.indexes.json fieldOverrides). `mobile` / `mobileNumber` have
 * none, so a query on them would fail; the path scan covers them.
 */
export const PHONE_QUERY_FIELDS = ["phoneNumber", "phone"];
/** All six national ID fields have a COLLECTION_GROUP index. */
export const NATIONAL_ID_QUERY_FIELDS = [...DELEGATE_NATIONAL_ID_FIELDS];

export interface IdentityLookup {
  field: string;
  value: string | number;
}

function lookupValue(v: unknown): string | number | null {
  if (typeof v === "string") return v.trim() || null;
  if (typeof v === "number" && Number.isFinite(v)) return v;
  return null;
}

function valuesOf(data: Record<string, unknown>, fields: string[]): Array<string | number> {
  const out: Array<string | number> = [];
  for (const f of fields) {
    const v = lookupValue(data[f]);
    if (v !== null && !out.some((o) => o === v)) out.push(v);
  }
  return out;
}

/**
 * Equality queries to run on collectionGroup("delegates"): every phone value
 * of the deleted doc (any of the 4 phone fields) on each indexed phone field,
 * and every national ID value (any of the 6 fields) on each of the 6 fields.
 */
export function identityLookups(deleted: Record<string, unknown>): IdentityLookup[] {
  const out: IdentityLookup[] = [];
  for (const value of valuesOf(deleted, DELEGATE_PHONE_FIELDS)) {
    for (const field of PHONE_QUERY_FIELDS) out.push({field, value});
  }
  for (const value of valuesOf(deleted, DELEGATE_NATIONAL_ID_FIELDS)) {
    for (const field of NATIONAL_ID_QUERY_FIELDS) out.push({field, value});
  }
  return out;
}

/**
 * Every place a copy with this doc id can live: one path per company doc
 * (full path from the company doc, not its id), only under organizations/,
 * without the path that was just deleted.
 */
export function sameIdCopyPaths(companyPaths: string[], delegateId: string, deletedPath: string): string[] {
  const out = new Set<string>();
  if (!delegateId || delegateId.includes("/")) return [];
  for (const p of companyPaths) {
    const s = p.split("/");
    if (s.length !== 4 || s[0] !== "organizations" || s[2] !== "companies" || !s[1] || !s[3]) continue;
    const path = `${p}/delegates/${delegateId}`;
    if (path !== deletedPath) out.add(path);
  }
  return Array.from(out);
}
