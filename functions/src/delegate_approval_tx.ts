/**
 * TAS-586: the approval transaction of a new_delegate / add_organization
 * request, shared by the staff callable (approveDelegateDocuments) and the
 * Paymob auto-approval (paymob_auto_approve.ts). It is the body that used to
 * live inside the callable, unchanged: the callable is now a wrapper around
 * auth and role, and the Paymob path has no caller.
 *
 * The actor decides only who is checked:
 * - staff: checkRequest (request state + own_request, TAS-23 role from claims);
 * - paymob: checkRequestState only (no caller to check). Every other check
 *   (orgAllowed, planActivation, subscriptionBound, document URLs, company
 *   in chain) is the same for both.
 * - company_deduction (TAS-711): the super admin's approval of a
 *   company_deduction request (approveCompanyDeductionRequest). The caller
 *   check (own_request) + checkRequestState: checkRequest refuses an unpaid
 *   company_deduction for every staff role (company_deduction_needs_decision),
 *   since this callable is the only way to approve one.
 *
 * beforeWrites (TAS-711): runs after every read and check above, before the
 * first write, in the same transaction. It may read (all its reads first) and
 * returns the extra writes plus fields for the request and the activated
 * delegate docs (the billing of a company_deduction approval).
 */
import {DocumentData, DocumentReference, Firestore, Transaction, UpdateData} from "firebase-admin/firestore";
import {FieldValue} from "firebase-admin/firestore";
import {
  ApproverRole,
  alreadyApplied,
  boundDelegateId,
  boundProfileFields,
  checkRequest,
  checkRequestState,
  checkStaffCaller,
  liveNationalId,
  orgAllowed,
  planActivation,
  requestChains,
  requestUrlMap,
  subscriptionAmountFix,
  subscriptionBound,
  supervisorAdminRecord,
  supervisorAdminSkip,
} from "./approve_delegate_documents_logic";
import {BASE_CHAIN_EXCLUDED, excludesBaseChain} from "./base_chain";
import {requestTypeOf} from "./request_type";

type Db = Firestore;

export type ApprovalActor =
  | {kind: "staff"; role: ApproverRole; uid: string}
  | {kind: "paymob"}
  | {kind: "company_deduction"; uid: string};

/** TAS-711: what beforeWrites adds to the approval (see the file header). */
export interface ApprovalExtras {
  write: () => void;
  requestFields: UpdateData<DocumentData>;
  delegateFields: UpdateData<DocumentData>;
}

/** A refused approval: reason (approve_delegate_documents_logic reasons) + context. */
export class ApprovalError extends Error {
  constructor(public readonly reason: string, public readonly extra: Record<string, unknown> = {}) {
    super(reason);
  }
}

export interface ApprovalResult {
  ok: true;
  alreadyApproved: boolean;
  activated: number;
  flipped: number;
  stamped: number;
  adminsCreated: number;
  adminSkipped?: string;
}

function fail(reason: string, extra: Record<string, unknown> = {}): never {
  throw new ApprovalError(reason, extra);
}

/**
 * Approves `requestId` and activates its delegate doc in every chain of
 * `organizationUIDs`, inside `tx`. Throws ApprovalError when refused (nothing
 * written then: every read happens before the first write).
 */
export async function approveRequestTx(
  db: Db,
  tx: Transaction,
  input: {
    requestId: string;
    organizationUIDs: string[];
    reviewerName: string;
    actor: ApprovalActor;
    beforeWrites?: (tx: Transaction, req: DocumentData) => Promise<ApprovalExtras>;
  },
): Promise<ApprovalResult> {
  const {requestId, organizationUIDs, reviewerName, actor} = input;
  const reqRef = db.collection("delegate_requests").doc(requestId);
  const reqSnap = await tx.get(reqRef);
  if (!reqSnap.exists) fail("request_not_found");
  const req = reqSnap.data() || {};
  const delegateId = boundDelegateId(requestId, req);
  const companyUID = typeof req.companyUID === "string" ? req.companyUID.trim() : "";
  if (!delegateId || !companyUID) fail("no_bound_delegate");

  const refs = organizationUIDs.map((org) => db
    .collection("organizations").doc(org)
    .collection("companies").doc(companyUID)
    .collection("delegates").doc(delegateId));
  const supUid = typeof req.supervisorUid === "string" ? req.supervisorUid.trim() : "";
  const isAddOrg = requestTypeOf(req) === "add_organization";
  // TAS-492: every read happens here, before alreadyApplied and before any write.
  const chains = requestChains(req);
  const companyRef = (org: string) => db
    .collection("organizations").doc(org).collection("companies").doc(companyUID);
  const [docSnaps, supSnap, ownSnap, chainSnaps] = await Promise.all([
    Promise.all(refs.map((r) => tx.get(r))),
    supUid ? tx.get(db.collection("users").doc(supUid)) : Promise.resolve(null),
    isAddOrg
      ? tx.get(db.collectionGroup("delegates").where("uid", "==", delegateId).limit(25))
      : Promise.resolve(null),
    Promise.all(chains.map(async (org) => {
      const [company, adminDoc] = await Promise.all([
        tx.get(companyRef(org)),
        supUid ? tx.get(companyRef(org).collection("admins").doc(supUid)) : Promise.resolve(null),
      ]);
      return {org, companyExists: company.exists, adminExists: adminDoc?.exists === true};
    })),
  ]);
  const docs = docSnaps.map((s) => (s.exists ? (s.data() || {}) : null));

  if (alreadyApplied(requestId, req, docs)) {
    return {ok: true, alreadyApproved: true, activated: 0, flipped: 0, stamped: 0, adminsCreated: 0};
  }
  if (actor.kind === "company_deduction") {
    const caller = checkStaffCaller("super_admin", actor.uid, requestId, req);
    if (!caller.ok) fail(caller.reason);
  }
  const reqOk = actor.kind === "staff"
    ? checkRequest(actor.role, actor.uid, requestId, req)
    : checkRequestState(requestId, req, {companyDeductionBilling: actor.kind === "company_deduction"});
  if (!reqOk.ok) fail(reqOk.reason);
  for (const c of chainSnaps) {
    if (!c.companyExists) fail("company_not_in_chain", {organizationUID: c.org});
  }

  const supOrg = String(supSnap?.data()?.organizationUID ?? "").trim();
  const urls = requestUrlMap(req);
  const reviewedAt = new Date().toISOString();
  const targetPaths = new Set(refs.map((r) => r.path));
  const requestNid = typeof req.nationalId === "string" ? req.nationalId.trim() : "";
  const nationalId = isAddOrg
    ? liveNationalId(
      (ownSnap?.docs ?? []).filter((d) => !targetPaths.has(d.ref.path)).map((d) => d.data() || {}),
      requestNid)
    : requestNid;
  const updates: Array<[DocumentReference, UpdateData<DocumentData>]> = [];
  let flipped = 0;
  let stamped = 0;
  const stampPaths = new Set<string>();
  for (let i = 0; i < refs.length; i++) {
    const org = organizationUIDs[i];
    if (!orgAllowed(org, req, supOrg)) fail("org_not_in_request", {organizationUID: org});
    const d = docs[i];
    if (!d) fail("delegate_not_found", {organizationUID: org});
    const plan = planActivation(org, companyUID, requestId, d, urls, reviewerName, reviewedAt,
      {addOrganization: isAddOrg});
    if (!plan.ok) fail(plan.reason, {organizationUID: org, documentKey: plan.documentKey ?? null});
    if ("skip" in plan) continue;
    if ("stamp" in plan) {
      stampPaths.add(refs[i].path);
      updates.push([refs[i], {...plan.stamp, updatedAt: FieldValue.serverTimestamp()}]);
      stamped++;
      continue;
    }
    if (!subscriptionBound(requestId, req, d)) fail("subscription_mismatch", {organizationUID: org});
    flipped += plan.flipped;
    const bound = boundProfileFields(req, nationalId, d, urls);
    const u: UpdateData<DocumentData> = {
      ...bound.set,
      ...plan.update,
      // TAS-1189: a pending copy made by an older staff app has no mark.
      ...(excludesBaseChain(req) ? {[BASE_CHAIN_EXCLUDED]: true} : {}),
      updatedAt: FieldValue.serverTimestamp(),
    };
    for (const f of bound.del) u[f] = FieldValue.delete();
    const amount = subscriptionAmountFix(req, d);
    if (amount !== null) u["subscription.amountDue"] = amount;
    updates.push([refs[i], u]);
  }
  // TAS-492: the supervisor becomes an admin where it is not one (never overwritten).
  const missingAdmins = chainSnaps.filter((c) => !c.adminExists).map((c) => c.org);
  const adminSkipped = missingAdmins.length > 0
    ? supervisorAdminSkip(supUid, supSnap?.exists ? (supSnap.data() || {}) : null, companyUID)
    : "";
  const adminsCreated = adminSkipped ? 0 : missingAdmins.length;
  // TAS-711: the last reads (billing, coverage) happen here, before any write.
  const extras = input.beforeWrites ? await input.beforeWrites(tx, req) : null;
  for (const [ref, u] of updates) {
    // Activated docs only: a stamp-only (autoLinked) target is not activated.
    tx.update(ref, extras && !stampPaths.has(ref.path) ? {...u, ...extras.delegateFields} : u);
  }
  extras?.write();
  if (!adminSkipped) {
    for (const org of missingAdmins) {
      tx.set(companyRef(org).collection("admins").doc(supUid), {
        ...supervisorAdminRecord(req, org, supUid, companyUID),
        updatedAt: FieldValue.serverTimestamp(),
      });
    }
  }
  tx.update(reqRef, {
    status: "approved",
    reviewedBy: reviewerName,
    reviewedAt,
    // N-9: the live national ID the add_organization approval used.
    ...(isAddOrg && nationalId ? {nationalId, nationalityID: nationalId} : {}),
    // Grok review 3 point 4: any approval takes the request out of the
    // Paymob auto-approval queue (a manual one too).
    autoApproveQueue: FieldValue.delete(),
    ...(actor.kind === "company_deduction" ? {
      autoApprovedBy: "company_deduction",
      autoApproveFollowUps: "pending",
    } : {}),
    ...(extras ? extras.requestFields : {}),
    ...(actor.kind === "paymob" ? {
      autoApprovedBy: "paymob",
      // The server follow-ups (users/{uid}, profile merge, notifications)
      // run after the transaction; the sweep finishes a "pending" one.
      autoApproveFollowUps: "pending",
      autoApproveBlocked: FieldValue.delete(),
      autoApproveBlockedText: FieldValue.delete(),
      // Grok review 2 point 3: the only needsReview a paymob approval can meet
      // is its own retryable block (autoApproveRetryable refuses any other).
      needsReview: FieldValue.delete(),
    } : {}),
    updatedAt: FieldValue.serverTimestamp(),
  });
  // TAS-491: autoLinked targets only get the binding stamped (not activated).
  const activated = updates.length - stamped;
  return {ok: true, alreadyApproved: false, activated, flipped, stamped, adminsCreated,
    ...(adminSkipped ? {adminSkipped} : {})};
}
