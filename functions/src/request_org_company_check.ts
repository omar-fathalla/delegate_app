/**
 * Server-side check for every organizationUID on a delegate request:
 * each chain must exist and not be the hidden Fathalla chain (unless the
 * company is already in it). Product decision 2026-11-17: a chain the
 * company is not in yet is fine; approval registers the company there.
 * Logs the reason.
 *
 * Deploy: functions:tashil-mobile-notifications:auditDelegateRequestOrgs
 * Do not deploy suspendExpiredSubscriptions with this function.
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  chainAvailableForRequest,
  requestCompanyId,
  requestOrganizationIds,
  summarizeOrgCompanyCheck,
} from "./request_org_company";

if (getApps().length === 0) initializeApp();

/** Ids in config/subscriptions.freeChainOrgUids (the base chain). */
export async function freeChainIds(db: FirebaseFirestore.Firestore): Promise<Set<string>> {
  const cfg = await db.doc("config/subscriptions").get();
  const raw = cfg.exists ? cfg.get("freeChainOrgUids") : undefined;
  if (!Array.isArray(raw)) return new Set();
  return new Set(raw.map((v) => String(v ?? "").trim()).filter((v) => v.length > 0));
}

export async function unavailableOrgsForRequest(
  db: FirebaseFirestore.Firestore,
  companyUID: string,
  orgIds: string[],
): Promise<string[]> {
  const missing: string[] = [];
  if (orgIds.length === 0) return missing;
  // Two batched reads instead of 2 sequential reads per chain.
  const orgs = await db.getAll(...orgIds.map((id) => db.doc(`organizations/${id}`)));
  const cos = await db.getAll(...orgIds.map((id) => db.doc(`organizations/${id}/companies/${companyUID}`)));
  const freeChains = await freeChainIds(db);
  orgIds.forEach((orgId, i) => {
    const org = orgs[i];
    const name = org.exists ? (org.get("name") ?? org.get("title") ?? orgId) : orgId;
    const companyInChain = org.exists && cos[i].exists;
    const isBaseChain = freeChains.has(orgId);
    if (!chainAvailableForRequest({orgExists: org.exists, orgId, orgName: name, companyInChain, isBaseChain})) {
      missing.push(orgId);
    }
  });
  return missing;
}

export async function evaluateRequestOrgCompany(
  db: FirebaseFirestore.Firestore,
  data: Record<string, unknown>,
): Promise<ReturnType<typeof summarizeOrgCompanyCheck>> {
  const companyUID = requestCompanyId(data);
  const orgIds = requestOrganizationIds(data);
  const missing = companyUID ? await unavailableOrgsForRequest(db, companyUID, orgIds) : orgIds;
  return summarizeOrgCompanyCheck({companyUID, orgIds, missing});
}

export const auditDelegateRequestOrgs = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 30, memory: "256MB"})
  .firestore.document("delegate_requests/{requestId}")
  .onWrite(async (change, context) => {
    if (!change.after.exists) return null;
    const before = (change.before.exists ? change.before.data() : {}) as Record<string, unknown>;
    const after = (change.after.data() || {}) as Record<string, unknown>;
    const keys = ["organizationUIDs", "organizationUID", "organizationId", "companyUID", "companyId"];
    const changed = !change.before.exists ||
      keys.some((k) => JSON.stringify(before[k] ?? null) !== JSON.stringify(after[k] ?? null));
    const markMissing = typeof after.orgCompanyCheck !== "string" || after.orgCompanyCheck === "";
    if (!changed && !markMissing) return null;
    const result = await evaluateRequestOrgCompany(getFirestore(), after);
    if (!result.ok) {
      functions.logger.warn("delegate request org is not in company", {
        requestId: context.params.requestId,
        reason: result.reason,
        companyUID: result.companyUID,
        missing: result.missing,
      });
    } else {
      functions.logger.info("delegate request orgs belong to company", {
        requestId: context.params.requestId,
        reason: result.reason,
        companyUID: result.companyUID,
        orgIds: result.orgIds,
      });
    }
    const next = result.ok ? "ok" : "failed";
    if (after.orgCompanyCheck === next) return null;
    await change.after.ref.update({
      orgCompanyCheck: next,
      orgCompanyCheckReason: result.reason,
      orgCompanyCheckMissing: result.missing,
      orgCompanyCheckAt: FieldValue.serverTimestamp(),
    });
    return null;
  });

/**
 * If a client creates a nested delegate under a company that does not exist
 * in that organization, delete the doc and log. Admin SDK company creates
 * in the same batch are visible here after commit.
 *
 * Deploy: functions:tashil-mobile-notifications:auditDelegateCreateOrgs
 * Do not deploy suspendExpiredSubscriptions with this function.
 */
export const auditDelegateCreateOrgs = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 30, memory: "256MB"})
  .firestore.document("organizations/{orgId}/companies/{companyId}/delegates/{uid}")
  .onCreate(async (snap, context) => {
    const orgId = String(context.params.orgId || "");
    const companyId = String(context.params.companyId || "");
    const uid = String(context.params.uid || "");
    const parent = await snap.ref.parent.parent?.get();
    if (parent && parent.exists) return null;
    functions.logger.warn("delegate created under a company that is not in the organization", {
      orgId, companyId, uid, path: snap.ref.path, reason: "org_not_in_company",
    });
    await snap.ref.delete();
    return null;
  });
