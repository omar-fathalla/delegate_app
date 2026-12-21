/** Shared Firestore uniqueness scan used by check/edit/submit/review. */
import {
  decideDuplicate,
  DuplicateDecision,
  DuplicateField,
  DuplicateHit,
  duplicateHitFromDoc,
  isExistingDelegateStatus,
  isExcludableDelegateRecord,
  normalizeEgyptianPhone,
  normalizeIdDigits,
  phoneQueryVariants,
  publicDuplicateResult,
  requestHoldsIdentity,
} from "./check_delegate_duplicate_logic";

export type RequestIdentityField = "nationalId" | "nationalityID" | "phoneNumber";

/**
 * TAS-860: the delegate_requests queries for one identity value, shared by
 * findDuplicateDecision (checkDelegateDuplicate) and onDelegateLinkDeleted,
 * so the trigger marks every request the duplicate check can find. Each
 * company is matched on companyUID and on the legacy companyId; with no
 * company the query is unscoped (findDuplicateDecision only).
 */
export function requestIdentityQueries(
  db: FirebaseFirestore.Firestore,
  field: RequestIdentityField,
  value: string,
  companies: string[],
): FirebaseFirestore.Query[] {
  const col = db.collection("delegate_requests");
  const cos = [...new Set(companies.map((c) => String(c || "").trim()).filter(Boolean))];
  if (cos.length === 0) return [col.where(field, "==", value)];
  const out: FirebaseFirestore.Query[] = [];
  for (const co of cos) {
    out.push(
      col.where("companyUID", "==", co).where(field, "==", value),
      col.where("companyId", "==", co).where(field, "==", value),
    );
  }
  return out;
}

export interface RequestIdentityTerm {
  field: RequestIdentityField;
  value: string;
  kind: DuplicateField;
}

/**
 * TAS-860: every (field, value) pair to look up in delegate_requests for a
 * person's national IDs and phones, the same matrix findDuplicateDecision
 * uses: each national ID on nationalId and nationalityID, each phone in all
 * its phoneQueryVariants on phoneNumber. Values may be numbers on legacy
 * docs (String() first), are normalized, de-duplicated, and anything empty
 * after normalizing (a value of separators only), or a phone under 7 digits,
 * is dropped here, not only at the caller: `nationalId == ""` would match
 * every renewal request.
 */
export function requestIdentityTerms(identity: {
  nationalIds: unknown[];
  phones: unknown[];
}): RequestIdentityTerm[] {
  const out: RequestIdentityTerm[] = [];
  const seen = new Set<string>();
  const add = (field: RequestIdentityField, value: string, kind: DuplicateField) => {
    if (!value) return;
    const key = `${field}|${value}`;
    if (seen.has(key)) return;
    seen.add(key);
    out.push({field, value, kind});
  };
  const asText = (v: unknown) =>
    typeof v === "string" || (typeof v === "number" && Number.isFinite(v)) ? String(v) : "";
  for (const raw of identity.nationalIds) {
    const id = normalizeIdDigits(asText(raw));
    add("nationalId", id, "nationalId");
    add("nationalityID", id, "nationalId");
  }
  for (const raw of identity.phones) {
    const text = asText(raw);
    // A real phone has at least 7 digits; "0" or a stray digit would match
    // unrelated requests.
    if (normalizeEgyptianPhone(text).length < 7) continue;
    for (const v of phoneQueryVariants(text)) add("phoneNumber", v, "phoneNumber");
  }
  return out;
}

export interface FindDuplicateOpts {
  nationalId?: string;
  phoneNumber?: string;
  companyUID: string;
  excludeDelegateUid?: string;
}

export async function findDuplicateDecision(
  db: FirebaseFirestore.Firestore,
  opts: FindDuplicateOpts,
): Promise<DuplicateDecision> {
  const hits: DuplicateHit[] = [];
  const seen = new Set<string>();
  const addHit = (data: FirebaseFirestore.DocumentData, kind: DuplicateField) => {
    const hit = duplicateHitFromDoc(data, kind);
    const key = `${hit.companyUID}|${hit.field}`;
    if (seen.has(key)) return;
    seen.add(key);
    hits.push(hit);
  };

  // TAS-860: every scan starts at once (Promise.all), and the hits are
  // added in the same order as the old sequential loop, so the decision
  // (first same-company hit, or first other-company hit) is unchanged.
  type Scan = Promise<() => void>;
  const scanRequests = (field: RequestIdentityField, value: string, kind: DuplicateField): Scan =>
    Promise.all(
      requestIdentityQueries(db, field, value, [opts.companyUID]).map((q) => q.get()),
    ).then((results) => () => {
      for (const snap of results) {
        for (const doc of snap.docs) {
          if (isExcludableDelegateRecord(doc.data(), doc.id, opts.excludeDelegateUid, opts.companyUID, "request")) continue;
          if (!requestHoldsIdentity(doc.data())) continue;
          addHit(doc.data(), kind);
        }
      }
    });

  const scanDelegates = (field: RequestIdentityField, value: string, kind: DuplicateField): Scan =>
    db.collectionGroup("delegates").where(field, "==", value).get().then((snap) => () => {
      for (const doc of snap.docs) {
        if (isExcludableDelegateRecord(doc.data(), doc.id, opts.excludeDelegateUid, opts.companyUID, "delegate")) continue;
        if (!isExistingDelegateStatus(doc.data().status)) continue;
        addHit(doc.data(), kind);
      }
    });

  const scans: Scan[] = [];
  if (opts.nationalId) {
    scans.push(
      scanRequests("nationalId", opts.nationalId, "nationalId"),
      scanRequests("nationalityID", opts.nationalId, "nationalId"),
      scanDelegates("nationalId", opts.nationalId, "nationalId"),
      scanDelegates("nationalityID", opts.nationalId, "nationalId"),
    );
  }
  const phoneLocal = opts.phoneNumber ? normalizeEgyptianPhone(opts.phoneNumber) : "";
  if (phoneLocal) {
    for (const v of phoneQueryVariants(opts.phoneNumber as string)) {
      scans.push(scanRequests("phoneNumber", v, "phoneNumber"), scanDelegates("phoneNumber", v, "phoneNumber"));
    }
  }
  for (const apply of await Promise.all(scans)) apply();

  return decideDuplicate(opts.companyUID, hits);
}

export async function findDuplicatePublic(
  db: FirebaseFirestore.Firestore,
  opts: FindDuplicateOpts,
) {
  return publicDuplicateResult(await findDuplicateDecision(db, opts));
}
