/**
 * TAS-938: delegate_memberships/{primaryId} (chains, companies and ids of a
 * sign-in) is written by delegateLoginV2 only. After a link doc is deleted,
 * onDelegateLinkDeleted rebuilds every membership that lists the deleted id
 * from the link docs that are still live, instead of subtracting (Grok note
 * 2: the lists are not tied to a profile, so a subtraction could drop a
 * chain another live profile still has). Pure helpers, no Firestore.
 */
import {hasDelegateIdentity, isDeletedDelegateStatus} from "./delegate_identity";

export type MembershipLists = {delegateIds: string[]; orgIds: string[]; companyIds: string[]};
export type LinkDocView = {path: string; id: string; data: Record<string, unknown> | undefined};

function strings(v: unknown): string[] {
  if (!Array.isArray(v)) return [];
  return v.filter((x): x is string => typeof x === "string" && x.trim() !== "").map((x) => x.trim());
}

const uniqSorted = (values: string[]) => Array.from(new Set(values)).sort();

/** The three lists of a stored membership doc, cleaned. */
export function readMembershipLists(data: Record<string, unknown> | undefined): MembershipLists {
  return {
    delegateIds: uniqSorted(strings(data?.delegateIds)),
    orgIds: uniqSorted(strings(data?.orgIds)),
    companyIds: uniqSorted(strings(data?.companyIds)),
  };
}

/**
 * Link doc paths a membership can still point at with no `uid` field
 * (TAS-540 copies): every stored chain x company x id. Small sets, read by
 * path with getAll.
 */
export function membershipCandidatePaths(m: MembershipLists, max = 300): string[] {
  const out: string[] = [];
  for (const org of m.orgIds) {
    for (const co of m.companyIds) {
      for (const id of m.delegateIds) {
        out.push(`organizations/${org}/companies/${co}/delegates/${id}`);
        if (out.length >= max) return out;
      }
    }
  }
  return out;
}

/** organizations/{org}/companies/{co}/delegates/{id} -> {org, co}, else null. */
export function scopeOfLinkPath(path: string): {orgId: string; companyId: string} | null {
  const s = path.split("/");
  if (s.length !== 6 || s[0] !== "organizations" || s[2] !== "companies" || s[4] !== "delegates") return null;
  if (!s[1] || !s[3] || !s[5]) return null;
  return {orgId: s[1], companyId: s[3]};
}

/** A live link of one of [ids]: real identity, not deleted, not [deletedPath]. */
export function isLiveLink(doc: LinkDocView, ids: Set<string>, deletedPath: string): boolean {
  if (doc.path === deletedPath || !ids.has(doc.id)) return false;
  if (!scopeOfLinkPath(doc.path)) return false;
  if (!hasDelegateIdentity(doc.data)) return false;
  return !isDeletedDelegateStatus(doc.data?.status);
}

/**
 * The membership rebuilt from the live link docs of the stored ids. Ids with
 * no live link drop out with their chains / companies. null = no live link
 * left for any id (the doc is deleted).
 */
export function rebuildMembership(
  stored: MembershipLists,
  docs: LinkDocView[],
  deletedPath: string,
): MembershipLists | null {
  const ids = new Set(stored.delegateIds);
  const live = new Map<string, LinkDocView>();
  for (const d of docs) if (isLiveLink(d, ids, deletedPath)) live.set(d.path, d);
  if (live.size === 0) return null;
  const delegateIds: string[] = [];
  const orgIds: string[] = [];
  const companyIds: string[] = [];
  for (const d of live.values()) {
    const scope = scopeOfLinkPath(d.path);
    if (!scope) continue;
    delegateIds.push(d.id);
    orgIds.push(scope.orgId);
    companyIds.push(scope.companyId);
  }
  return {delegateIds: uniqSorted(delegateIds), orgIds: uniqSorted(orgIds), companyIds: uniqSorted(companyIds)};
}

export function sameMembership(a: MembershipLists, b: MembershipLists): boolean {
  const eq = (x: string[], y: string[]) => x.length === y.length && x.every((v, i) => v === y[i]);
  return eq(a.delegateIds, b.delegateIds) && eq(a.orgIds, b.orgIds) && eq(a.companyIds, b.companyIds);
}

/**
 * TAS-938 (Grok note 4): device_unbind_notify reads the membership by doc id
 * first; with no doc there, the newest of the docs that list the id (an old
 * primary's doc can still list it). `updatedAtMs` 0 when missing.
 */
export function pickNewestMembership<T extends {updatedAtMs: number}>(docs: T[]): T | null {
  let best: T | null = null;
  for (const d of docs) if (!best || d.updatedAtMs > best.updatedAtMs) best = d;
  return best;
}

/** Text a person can read for the forced sign-in (forceLogoutReason). */
export const MEMBERSHIP_CHANGED_REASON = "تم تحديث السلاسل المرتبطة بحسابك. سجّل الدخول مرة أخرى.";
export const MEMBERSHIP_CHANGED_CODE = "membership_changed";

/**
 * TAS-938 (Grok 20 Dec note 1): every live link of the rebuilt membership's
 * ids is asked to sign in again, not only the primary's own id: the app
 * checks requireReLogin on the copy of the chain it is open on, which can be
 * another id.
 */
export function reloginPaths(next: MembershipLists, docs: LinkDocView[], deletedPath: string): string[] {
  const ids = new Set(next.delegateIds);
  return Array.from(new Set(docs.filter((d) => isLiveLink(d, ids, deletedPath)).map((d) => d.path))).sort();
}

/** How many chain x company x id paths a membership spans (before the cap). */
export function membershipCandidateCount(m: MembershipLists): number {
  return m.orgIds.length * m.companyIds.length * m.delegateIds.length;
}
