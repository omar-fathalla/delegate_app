/**
 * TAS-586: Paymob auto-approval of a paid new_delegate (user decision
 * 29 Nov: «يبقى اكتف على طول»). A company_deduction request is never
 * touched: it stays a manual approval.
 *
 * Runs after applyPaidRequest (webhook, paid / already_paid) and from the
 * 15-minute sweep (reconcileSubscriptionPaymentsScheduled). Steps:
 * 1. checks that need no caller (checkRequestState), chains available,
 *    no active delegate with the same national ID from another request;
 * 2. targets from the request itself: its chains + the supervisor's chain
 *    copy. The company is registered in a chain it is not in, and a missing
 *    delegate doc is created as a 'pending' placeholder (what the technical
 *    support app does before the callable);
 * 3. approveRequestTx (the callable's own transaction, actor paymob);
 * 4. follow-ups the app did after the callable: profile merge, users/{uid},
 *    receipt code, delegatePublicId, notifications.
 * Any refusal leaves the request paid + pending with needsReview and
 * autoApproveBlocked: nothing is activated (no partial approval).
 *
 * TAS-711: steps 1-4 are shared with the super admin's company_deduction
 * approval (approveNewDelegateOnServer, company_deduction.ts), which bills the
 * company in the approval transaction instead of a Paymob payment.
 */
import {DocumentData, Firestore, Transaction} from "firebase-admin/firestore";
import {FieldValue} from "firebase-admin/firestore";
import {checkRequestState, planActivation, requestChains, requestUrlMap} from "./approve_delegate_documents_logic";
import {ApprovalActor, ApprovalError, ApprovalExtras, ApprovalResult, approveRequestTx} from "./delegate_approval_tx";
import {PAYMENT_METHOD_COMPANY_DEDUCTION, PAYMENT_METHOD_PAYMOB} from "./subscription_logic";
import {enforceSinglePublicId} from "./delegate_public_id";
import {
  Data,
  approvalNotifications,
  autoApproveReasonText,
  autoApproveRetryable,
  callableFollowUpFields,
  chainCompanyRecord,
  chainName,
  delegateUserRecord,
  fullDelegateData,
  isHiddenChain,
  pendingPlaceholderData,
  requestOrgUids,
  waitingForOrgCheck,
  canMarkReceiptApproved,
} from "./paymob_auto_approve_logic";
import {supervisorChainAllowed} from "./base_chain";
import {requestTypeOf} from "./request_type";

type Db = Firestore;

export const PAYMOB_REVIEWER = "Paymob";

/** How long a paid request waits for orgCompanyCheck before it is left to staff. */
export const ORG_CHECK_WAIT_MS = 60 * 60 * 1000;

export type AutoApproveOutcome =
  | {outcome: "skipped"}
  | {outcome: "approved"; activated: number}
  | {outcome: "already_approved"}
  | {outcome: "blocked"; reason: string};

export class Blocked extends Error {
  constructor(public readonly reason: string) {
    super(reason);
  }
}

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

async function block(db: Db, requestId: string, reason: string): Promise<AutoApproveOutcome> {
  await db.collection("delegate_requests").doc(requestId).update({
    needsReview: true,
    autoApproveBlocked: reason,
    autoApproveBlockedText: autoApproveReasonText(reason),
    // Only a late orgCompanyCheck stays queued for the sweep; any other
    // block is the staff's (Grok review 2 point 4: the queue never fills).
    autoApproveQueue: reason === "org_company_check_not_ok" ? "pending" : FieldValue.delete(),
    updatedAt: FieldValue.serverTimestamp(),
  });
  console.log(JSON.stringify({event: "paymob_auto_approve_blocked", requestId, reason}));
  return {outcome: "blocked", reason};
}

async function freeChainIds(db: Db): Promise<Set<string>> {
  const cfg = await db.doc("config/subscriptions").get();
  const raw = cfg.exists ? cfg.get("freeChainOrgUids") : null;
  return new Set(Array.isArray(raw) ? raw.map(str).filter(Boolean) : []);
}

/** firstInvalidRequestChain: every chain exists; hidden only when the company is in it or it is the base chain. */
async function assertChainsAvailable(db: Db, companyUID: string, orgIds: string[]): Promise<void> {
  const free = await freeChainIds(db);
  for (const orgId of orgIds) {
    const org = await db.collection("organizations").doc(orgId).get();
    if (!org.exists) throw new Blocked("chain_unavailable");
    if (free.has(orgId)) continue;
    const name = str(org.get("name")) || str(org.get("title")) || orgId;
    if (!isHiddenChain(orgId, name)) continue;
    const inChain = (await org.ref.collection("companies").doc(companyUID).get()).exists;
    if (!inChain) throw new Blocked("chain_unavailable");
  }
}

/** No active delegate with this national ID bound to another request / uid. */
async function assertNoDuplicateNationalId(db: Db, requestId: string, nid: string): Promise<void> {
  if (!nid) return;
  const snap = await db.collectionGroup("delegates").where("nationalId", "==", nid).limit(25).get();
  for (const d of snap.docs) {
    if (!d.ref.path.startsWith("organizations/")) continue;
    const st = str(d.get("status")).toLowerCase();
    if (st !== "active") continue;
    const uid = str(d.get("uid")) || d.id;
    if (uid !== requestId) throw new Blocked("duplicate_national_id");
  }
}

/** _freeCompanyCode: the company's code from its other chain, if free in `orgId`. */
async function freeCompanyCode(db: Db, orgId: string, companyUID: string, code: string): Promise<string | null> {
  if (!code) return null;
  const snap = await db.collection("organizations").doc(orgId).collection("companies")
    .where("companyCodeInOrg", "==", code).limit(2).get();
  return snap.docs.some((d) => d.id !== companyUID) ? null : code;
}

/** ensureCompanyInChains (records only: approveRequestTx makes the supervisor an admin). */
async function ensureCompanyInChains(
  db: Db, req: Data, requestId: string, chains: Array<{orgId: string; orgName: string}>, preferred: string[],
): Promise<void> {
  const companyUID = str(req.companyUID);
  let template: Data | null = null;
  let templateOrgId = "";
  let searched = false;
  const findTemplate = async () => {
    if (searched) return;
    searched = true;
    const tried = new Set<string>();
    const tryOrg = async (orgId: string) => {
      if (!orgId || tried.has(orgId)) return false;
      tried.add(orgId);
      const s = await db.doc(`organizations/${orgId}/companies/${companyUID}`).get();
      if (!s.exists) return false;
      template = s.data() || {};
      templateOrgId = orgId;
      return true;
    };
    for (const id of [...preferred, ...chains.map((c) => c.orgId)]) if (await tryOrg(id)) return;
    const orgs = await db.collection("organizations").select().get();
    for (const o of orgs.docs) if (await tryOrg(o.id)) return;
  };
  for (const {orgId, orgName} of chains) {
    const ref = db.doc(`organizations/${orgId}/companies/${companyUID}`);
    if ((await ref.get()).exists) continue;
    await findTemplate();
    const org = (await db.collection("organizations").doc(orgId).get()).data() || {};
    const t = template as Data | null;
    const record = chainCompanyRecord({
      template: t,
      companyUID,
      companyName: str(req.companyName),
      orgId,
      orgName: orgName || str(org.name) || str(org.title) || orgId,
      orgCode: str(org.code) || str(org.organizationCode),
      companyCode: await freeCompanyCode(db, orgId, companyUID, str(t?.companyCodeInOrg)),
      templateOrgId,
      requestId,
    });
    await db.runTransaction(async (tx) => {
      if ((await tx.get(ref)).exists) return;
      tx.set(ref, {...record, createdAt: FieldValue.serverTimestamp(), updatedAt: FieldValue.serverTimestamp()});
    });
  }
}

interface Target {
  orgId: string;
  orgName: string;
  full: Data;
}

/**
 * The request's chains plus the supervisor's chain copy, with the full doc
 * for each. TAS-1189: no supervisor copy for a baseChainExcluded request.
 */
async function planTargets(
  db: Db, req: Data, requestId: string, now: Date, reviewerName = PAYMOB_REVIEWER,
): Promise<{targets: Target[]; supOrg: string}> {
  const orgUids = requestOrgUids(req);
  const supUid = str(req.supervisorUid);
  const sup = supUid ? (await db.collection("users").doc(supUid).get()).data() || {} : {};
  const supOrg = str(sup.organizationUID);
  const supOrgName = str(sup.organizationName);
  const opts = {now, reviewerName};
  const targets: Target[] = orgUids.map((orgId) => {
    const orgName = chainName(req, orgId);
    return {orgId, orgName, full: fullDelegateData(req, requestId, orgId, orgName, opts)};
  });
  if (!orgUids.includes(supOrg) && supervisorChainAllowed(req, supOrg)) {
    const full = fullDelegateData(req, requestId, supOrg, supOrgName, {...opts, supervisorCopy: true});
    if (!supOrgName) full.organizationName = str(req.organizationName);
    targets.push({orgId: supOrg, orgName: supOrgName, full});
  }
  return {targets, supOrg};
}

/** planActivation dry run on the target docs that already exist. */
async function assertExistingTargetsApprovable(
  db: Db, req: Data, requestId: string, companyUID: string, targets: Target[], now: Date, reviewerName: string,
): Promise<void> {
  const urls = requestUrlMap(req);
  for (const t of targets) {
    const snap = await delegateRef(db, t.orgId, companyUID, requestId).get();
    if (!snap.exists) continue;
    const plan = planActivation(t.orgId, companyUID, requestId, snap.data() || {}, urls, reviewerName,
      now.toISOString());
    if (!plan.ok) throw new Blocked(plan.reason);
  }
}

function delegateRef(db: Db, orgId: string, companyUID: string, uid: string) {
  return db.doc(`organizations/${orgId}/companies/${companyUID}/delegates/${uid}`);
}

/** Missing delegate docs become 'pending' placeholders (never overwrites). */
async function createMissingPlaceholders(db: Db, companyUID: string, uid: string, targets: Target[]): Promise<void> {
  for (const t of targets) {
    const ref = delegateRef(db, t.orgId, companyUID, uid);
    if ((await ref.get()).exists) continue;
    try {
      await ref.create({...pendingPlaceholderData(t.full), createdAt: FieldValue.serverTimestamp(),
        updatedAt: FieldValue.serverTimestamp()});
    } catch (e) {
      // Created meanwhile (ALREADY_EXISTS): approveRequestTx checks it.
      if ((e as {code?: number}).code !== 6) throw e;
    }
  }
}

/** Step 4: what the app's criticalFollowUps / 3a / 3b / 4 did. Idempotent. */
export async function runAutoApproveFollowUps(db: Db, requestId: string, now = new Date()): Promise<void> {
  const reqRef = db.collection("delegate_requests").doc(requestId);
  const req = (await reqRef.get()).data() || {};
  // Grok review 2 point 1: only a real Paymob auto-approval (the marks are
  // server-only in the rules too). TAS-711: or the super admin's
  // company_deduction approval (approveCompanyDeductionRequest).
  const kind = str(req.autoApprovedBy);
  if (req.status !== "approved") return;
  if (kind !== PAYMENT_METHOD_PAYMOB && kind !== PAYMENT_METHOD_COMPANY_DEDUCTION) return;
  if (str(req.paymentMethod) !== kind || str(req.paymentStatus) !== "paid") return;
  if (requestTypeOf(req) !== "new_delegate") return;
  if (kind === PAYMENT_METHOD_PAYMOB && str(req.reviewedBy) !== PAYMOB_REVIEWER) return;
  if (str(req.autoApproveFollowUps) === "done") return;
  const reviewer = str(req.reviewedBy) || PAYMOB_REVIEWER;
  const companyUID = str(req.companyUID);
  const {targets} = await planTargets(db, req, requestId, now, reviewer);
  for (const t of targets) {
    const ref = delegateRef(db, t.orgId, companyUID, requestId);
    const snap = await ref.get();
    if (!snap.exists || snap.get("approvedRequestId") !== requestId) continue;
    await ref.set({...callableFollowUpFields(t.full), updatedAt: FieldValue.serverTimestamp()}, {merge: true});
  }
  const user = delegateUserRecord(req, requestId);
  // Grok review 4 point 3: a refund may land meanwhile (suspension). The
  // login record turns active only while the request is still paid.
  const stillPaid = await db.runTransaction(async (tx) => {
    const now = (await tx.get(reqRef)).data() || {};
    if (str(now.paymentStatus) !== "paid" || now.status !== "approved") return false;
    tx.set(db.collection("users").doc(requestId), {
      ...user,
      organizationNames: FieldValue.arrayUnion(...(user.organizationNames as string[])),
      updatedAt: FieldValue.serverTimestamp(),
    }, {merge: true});
    return true;
  });
  if (!stillPaid) {
    await reqRef.update({autoApproveFollowUps: FieldValue.delete(), updatedAt: FieldValue.serverTimestamp()});
    return;
  }
  const receipt = str(req.receiptCode);
  if (receipt && !receipt.includes("/")) {
    // TAS-921: only this request's reservation (or a code no one holds yet)
    // turns approved; a code another request holds is left untouched.
    const codeRef = db.collection("used_receipt_codes").doc(receipt);
    const marked = await db.runTransaction(async (tx) => {
      const cur = await tx.get(codeRef);
      if (!canMarkReceiptApproved(cur.exists, cur.exists ? cur.get("requestId") : "", requestId)) return false;
      tx.set(codeRef, {
        receiptCode: receipt, requestId, delegateUID: requestId,
        status: "approved", approvedAt: FieldValue.serverTimestamp(), approvedBy: reviewer,
      }, {merge: true});
      return true;
    });
    if (!marked) {
      console.warn(JSON.stringify({event: "paymob_receipt_code_held_elsewhere", requestId, receipt}));
    }
  }
  await enforceSinglePublicId(db, requestId);
  // Notifications once: the flag below flips in the same batch.
  const batch = db.batch();
  const byCompany = kind === PAYMENT_METHOD_COMPANY_DEDUCTION;
  for (const n of approvalNotifications(req, requestId, {byCompany})) {
    batch.set(db.collection("notifications").doc(`${byCompany ? "company_deduction" : "paymob"}_approved_${requestId}_${str(n.delegateUid)}`),
      {...n, requestId, createdAt: FieldValue.serverTimestamp()});
  }
  batch.update(reqRef, {autoApproveFollowUps: "done", updatedAt: FieldValue.serverTimestamp()});
  await batch.commit();
}

/**
 * Auto-approves a paid Paymob new_delegate. Never throws for a refusal (it
 * marks the request for review); an unexpected error is rethrown so the
 * sweep logs it and tries again.
 */
export async function autoApprovePaidNewDelegate(db: Db, requestId: string, now = new Date()): Promise<AutoApproveOutcome> {
  const reqRef = db.collection("delegate_requests").doc(requestId);
  const snap = await reqRef.get();
  const req = snap.exists ? (snap.data() || {}) : null;
  if (req && req.status === "approved" && str(req.autoApprovedBy) === "paymob") {
    await runAutoApproveFollowUps(db, requestId, now);
    return {outcome: "already_approved"};
  }
  if (!autoApproveRetryable(req)) return {outcome: "skipped"};
  const r = req as Data;
  const state = checkRequestState(requestId, r);
  if (!state.ok) return block(db, requestId, state.reason);
  try {
    const result = await approveNewDelegateOnServer(db, requestId, r, now, {
      actor: {kind: "paymob"}, reviewerName: PAYMOB_REVIEWER,
    });
    console.log(JSON.stringify({event: "paymob_auto_approved", requestId, activated: result.activated,
      alreadyApproved: result.alreadyApproved, adminsCreated: result.adminsCreated}));
    await runAutoApproveFollowUps(db, requestId, now);
    return result.alreadyApproved ? {outcome: "already_approved"} : {outcome: "approved", activated: result.activated};
  } catch (e) {
    if (e instanceof Blocked) return block(db, requestId, e.reason);
    if (e instanceof ApprovalError) return block(db, requestId, e.reason);
    throw e;
  }
}

/**
 * Steps 1-3 for a new_delegate request (see the file header): throws Blocked
 * or ApprovalError when refused, before anything is activated. A transient
 * error is thrown as is (the Paymob sweep tries again; the super admin
 * presses the button again).
 */
export async function approveNewDelegateOnServer(
  db: Db, requestId: string, r: Data, now: Date,
  opts: {
    actor: ApprovalActor;
    reviewerName: string;
    beforeWrites?: (tx: Transaction, req: DocumentData) => Promise<ApprovalExtras>;
  },
): Promise<ApprovalResult> {
  const companyUID = str(r.companyUID);
  await assertChainsAvailable(db, companyUID, requestChains(r));
  await assertNoDuplicateNationalId(db, requestId, str(r.nationalId));
  const {targets, supOrg} = await planTargets(db, r, requestId, now, opts.reviewerName);
  // Grok review 2 point 5: refuse what the transaction would refuse on the
  // docs that already exist BEFORE registering the company in new chains.
  await assertExistingTargetsApprovable(db, r, requestId, companyUID, targets, now, opts.reviewerName);
  await ensureCompanyInChains(db, r, requestId, targets, supOrg ? [supOrg] : []);
  await createMissingPlaceholders(db, companyUID, requestId, targets);
  return db.runTransaction((tx) => approveRequestTx(db, tx, {
    requestId,
    organizationUIDs: targets.map((t) => t.orgId),
    reviewerName: opts.reviewerName,
    actor: opts.actor,
    beforeWrites: opts.beforeWrites,
  }));
}

/**
 * 15-minute sweep: paid Paymob new_delegate requests still pending (crash
 * after payment, orgCompanyCheck that turned ok later), and approvals whose
 * follow-ups did not finish.
 */
export async function sweepPaymobAutoApprovals(db: Db, now = new Date()): Promise<{tried: number; followUps: number}> {
  // Only queued requests (a clean payment, or a block the sweep may retry):
  // blocked ones leave the queue, so it never fills up.
  const pending = await db.collection("delegate_requests")
    .where("autoApproveQueue", "==", "pending").limit(100).get();
  let tried = 0;
  for (const d of pending.docs) {
    const data = d.data();
    if (!autoApproveRetryable(data) && !waitingForOrgCheck(data)) {
      // Grok review 3 point 4: rejected / approved by hand / paymentError /
      // refunded: out of the queue so it never fills up.
      await d.ref.update({autoApproveQueue: FieldValue.delete()});
      continue;
    }
    if (waitingForOrgCheck(data)) {
      // A late orgCompanyCheck gets an hour after the payment, then it is staff's.
      const paidAt = data.paidAt && typeof data.paidAt.toDate === "function" ? data.paidAt.toDate() as Date : null;
      if (!paidAt || now.getTime() - paidAt.getTime() > ORG_CHECK_WAIT_MS) {
        await d.ref.update({autoApproveQueue: FieldValue.delete()});
      }
      continue;
    }
    tried++;
    try {
      await autoApprovePaidNewDelegate(db, d.id, now);
    } catch (e) {
      console.error(JSON.stringify({event: "paymob_auto_approve_sweep_error", requestId: d.id,
        error: e instanceof Error ? e.message : String(e)}));
    }
  }
  // TAS-711: the follow-ups of a company_deduction approval finish here too.
  const unfinishedByKind = await Promise.all([PAYMENT_METHOD_PAYMOB, PAYMENT_METHOD_COMPANY_DEDUCTION].map((k) =>
    db.collection("delegate_requests")
      .where("autoApprovedBy", "==", k).where("autoApproveFollowUps", "==", "pending").limit(100).get()));
  const unfinished = {docs: unfinishedByKind.flatMap((q) => q.docs),
    size: unfinishedByKind.reduce((n, q) => n + q.size, 0)};
  for (const d of unfinished.docs) {
    try {
      await runAutoApproveFollowUps(db, d.id, now);
    } catch (e) {
      console.error(JSON.stringify({event: "paymob_auto_approve_followups_error", requestId: d.id,
        error: e instanceof Error ? e.message : String(e)}));
    }
  }
  return {tried, followUps: unfinished.size};
}
