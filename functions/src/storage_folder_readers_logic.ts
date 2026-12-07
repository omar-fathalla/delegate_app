/**
 * TAS-447 (TAS-338 phase c): who may READ a delegate's Storage folder
 * (delegate_documents/{id}, delegate_subscription_receipts/{id}) beyond the
 * single write company on storage_upload_intents/{id}.companyUID.
 *
 * Firestore lets chain admins / chain marketing read every copy of a
 * delegate in their chain, and company staff read the copy in their
 * company (firestore.rules canReadNestedDelegate). A delegate may have
 * copies in several companies and chains (TAS-242). storage.rules can read
 * only two Firestore docs, so the intent carries the lists:
 *
 *   readOrganizationUIDs:    chains of every delegate copy
 *   readCompanyUIDs:         companies of every delegate copy
 *   requestOrganizationUIDs: the request's chain unless it is a free chain
 *
 * The lists come from server data only (document paths and the request),
 * never from a client hint. They are read-only grants: writes stay on the
 * intent's single companyUID.
 */

export interface DelegateCopy {
  /** organizations/{org}/companies/{co}/delegates/{id} path segments. */
  organizationUID: string;
  companyUID: string;
  /** The copy's status; a pending copy is only a placeholder. */
  status?: unknown;
}

export interface RequestOwner {
  organizationUID?: unknown;
  /** Older requests; delegateRequestReadOk falls back to it. */
  organizationId?: unknown;
  companyUID?: unknown;
  companyId?: unknown;
}

export interface FolderReaders {
  /** Chains of the delegate's copies: chain admin + chain marketing. */
  readOrganizationUIDs: string[];
  /** Companies of the delegate's copies: that company's staff. */
  readCompanyUIDs: string[];
  /**
   * The request's own chain (organizationUID only, not the free chains):
   * chain admin, the same as delegateRequestReadOk. Marketing does not read
   * requests in Firestore, so it is a separate list.
   */
  requestOrganizationUIDs: string[];
}

/**
 * Cap so one folder can never carry an unbounded list (rules `in`).
 * 100, not 20 (TAS-447, user decision 2026-11-30): on production one
 * company is in all 39 chains, so its 24 delegates have 39 copies each
 * (company_chain autolink), and a cap of 20 would drop 19 chains.
 */
export const MAX_READERS = 100;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function validId(v: string): boolean {
  return v.length > 0 && v.length <= 128 && !v.includes("/");
}

function uniqSorted(values: string[]): string[] {
  return [...new Set(values.filter(validId))].sort().slice(0, MAX_READERS);
}

/**
 * firestore.rules delegateRequestReadOk: d.get('organizationUID',
 * d.get('organizationId', '')). The fallback applies only when the key is
 * absent; a present but empty / null / non-string value is no chain.
 */
export function requestChain(request: RequestOwner): string {
  if (Object.prototype.hasOwnProperty.call(request, "organizationUID")) return str(request.organizationUID);
  return str(request.organizationId);
}

function requestCompany(request: RequestOwner): string {
  if (Object.prototype.hasOwnProperty.call(request, "companyUID")) return str(request.companyUID);
  return str(request.companyId);
}

function isPlaceholder(status: unknown): boolean {
  const s = typeof status === "string" ? status.trim().toLowerCase() : "";
  return s === "pending" || s === "";
}

/**
 * Readers from the delegate's copies (path ids) and its request, if any.
 *
 * Codex review (TAS-447): company staff may create a pending placeholder
 * copy for any uid in their own company, so a pending (or status-less) copy
 * only counts when its company is the request's company (the normal
 * registration). A copy that is active / suspended / inactive / rejected
 * got there through an approval (Admin SDK or the approver rules) and
 * counts. A pending copy in the request's company under a SISTER chain of
 * that company counts too, on purpose: a delegate of a company is linked to
 * every chain of the company (TAS-254 autolink), and that chain's admin
 * reads the copy in Firestore (Grok review, TAS-447).
 * freeChainOrgUids (config/subscriptions) are left out of the
 * request list: Firestore does not let a free chain's admin read the request.
 */
export function computeFolderReaders(
  copies: DelegateCopy[],
  request: RequestOwner | null,
  freeChainOrgUids: string[] = [],
): FolderReaders {
  const reqCo = request ? requestCompany(request) : "";
  const orgs: string[] = [];
  const cos: string[] = [];
  for (const c of copies) {
    const co = str(c.companyUID);
    if (isPlaceholder(c.status) && (!reqCo || co !== reqCo)) continue;
    orgs.push(str(c.organizationUID));
    cos.push(co);
  }
  const reqOrg = request ? requestChain(request) : "";
  const free = new Set(freeChainOrgUids.map(str));
  return {
    readOrganizationUIDs: uniqSorted(orgs),
    readCompanyUIDs: uniqSorted(cos),
    requestOrganizationUIDs: reqOrg && !free.has(reqOrg) ? uniqSorted([reqOrg]) : [],
  };
}

/** Path of a nested delegate copy -> its ids, or null for any other path. */
export function copyFromPath(path: string): DelegateCopy | null {
  const p = path.split("/");
  if (p.length !== 6 || p[0] !== "organizations" || p[2] !== "companies" || p[4] !== "delegates") return null;
  if (!validId(p[1]) || !validId(p[3])) return null;
  return {organizationUID: p[1], companyUID: p[3]};
}

/** True when the stored lists already match (skip the write). */
export function sameReaders(stored: Record<string, unknown> | undefined, next: FolderReaders): boolean {
  const eq = (a: unknown, b: string[]) => Array.isArray(a) && a.length === b.length && a.every((v, i) => v === b[i]);
  return !!stored && eq(stored.readOrganizationUIDs, next.readOrganizationUIDs)
    && eq(stored.readCompanyUIDs, next.readCompanyUIDs)
    && eq(stored.requestOrganizationUIDs, next.requestOrganizationUIDs);
}
