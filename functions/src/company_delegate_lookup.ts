import {DocumentReference, DocumentSnapshot, Firestore} from "firebase-admin/firestore";

const INACTIVE = ["deleted", "rejected", "removed", "archived"];

export interface CompanyDelegateCopy {
  /** The chain the copy is in: the caller's own one when there is a copy there. */
  organizationUID: string;
  ref: DocumentReference;
  snap: DocumentSnapshot;
}

/**
 * TAS-1189: the copy of a delegate of [companyUID], for company staff whose
 * own chain is [ownOrg]. A «الشركات العامة» delegate has no copy in the base
 * chain, so when the own chain has none, the company's other chains are read
 * (in id order, a live copy first). Always inside the given company: the
 * caller must take [companyUID] from the staff account, never the request.
 */
export async function findCompanyDelegateCopy(
  db: Firestore, ownOrg: string, companyUID: string, delegateUid: string,
): Promise<CompanyDelegateCopy | null> {
  const refIn = (org: string) =>
    db.doc(`organizations/${org}/companies/${companyUID}/delegates/${delegateUid}`);
  const own = await refIn(ownOrg).get();
  if (own.exists) return {organizationUID: ownOrg, ref: own.ref, snap: own};
  const orgs = (await db.collection("organizations").select().get()).docs
    .map((d) => d.id).filter((id) => id !== ownOrg).sort();
  if (orgs.length === 0) return null;
  const snaps = await db.getAll(...orgs.map(refIn));
  const found = orgs
    .map((organizationUID, i) => ({organizationUID, ref: snaps[i].ref, snap: snaps[i]}))
    .filter((c) => c.snap.exists);
  const live = found.find((c) => !INACTIVE.includes(String(c.snap.get("status") ?? "").trim().toLowerCase()));
  return live ?? found[0] ?? null;
}
