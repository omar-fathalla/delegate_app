/**
 * TAS-502: countBilledDelegateActivation, the one server counter of
 * organizations/{o}/companies/{c}.totalApprovedDelegates (user decision 30 Nov).
 *
 * Counts a web delegate once per period when it really moves into active
 * (new approval or coming back), whoever wrote it (web, app callables,
 * app batch). Same exemptions as the period reset (skipReasonForDelegate,
 * without the reset hold). Target: the company copy in a free chain
 * (config/subscriptions.freeChainOrgUids) when it exists, else its own.
 * Ledger billing_ledger/{companyId}_{uid} in the same transaction.
 *
 * TAS-519: it also charges the activation fee the web charged until now
 * (activationFee: only on a web approval write, deducted or back from a
 * reset), on the delegate's own company (not the Fathalla copy), in the
 * same transaction. Retried on failure (failurePolicy); an event older than
 * an hour writes nothing and logs the fee.
 *
 * OFF unless config/billing.serverCountsDelegates === true: then it writes
 * nothing (no ledger, no increment, no fee) and only logs, with the fee.
 * Turn it on in the same window as the web removes its own increments and
 * fees (TAS-519), after seed-billing-ledger.js.
 *
 * Deploy: functions:tashil-mobile-notifications:countBilledDelegateActivation
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {inferSource} from "./holds";
import {parseDelegatePath, periodCodeAt, skipReasonForDelegate} from "./billing_cycle";
import {isAppAddedRegistration} from "./subscription_logic";
import {billingCycleMarkerRef} from "./id_review_restore";
import {freeChainIds} from "./request_org_company_check";
import {inferPersonSourceNow} from "./stamp_delegate_source";
import {
  BILLING_CONFIG_DOC,
  BILLING_LEDGER,
  SERVER_COUNTS_FLAG,
  activationFee,
  eventTooOld,
  isRealActivation,
  lastResetMs,
  ledgerId,
  planBilledCount,
  withoutResetHold,
} from "./billing_counter_logic";

if (getApps().length === 0) initializeApp();

type Db = FirebaseFirestore.Firestore;
type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** The chain of the last count, from ledger.targetPath (organizations/{org}/companies/{c}). */
export function countedOrg(ledger: Data | null): string {
  const parts = str(ledger?.targetPath).split("/");
  return parts.length >= 2 && parts[0] === "organizations" ? parts[1] : "";
}

/** This write raised the doc's version (the web's own approval writes version + 1). */
export function versionRaised(before: Data | null, after: Data): boolean {
  const n = (v: unknown) => (typeof v === "number" ? v : typeof v === "string" && v.trim() ? Number(v) : NaN);
  const to = n(after.version);
  if (!Number.isFinite(to)) return false;
  const from = before ? n(before.version) : NaN;
  return !Number.isFinite(from) || to > from;
}

/**
 * A web create request exists for the uid. A failed query (index missing,
 * transient error) is "no evidence" (fail-closed) and never fails the
 * trigger, also while it is off (Grok 15:27 point 1).
 */
async function hasWebCreateRequest(db: Db, uid: string): Promise<boolean> {
  if (!uid) return false;
  try {
    const snap = await db.collectionGroup("requests")
      .where("targetDelegateId", "==", uid)
      .where("actionType", "==", "create")
      .limit(1).get();
    return !snap.empty;
  } catch (e) {
    functions.logger.warn("countBilledDelegateActivation web create query failed", {message: String(e)});
    return false;
  }
}

/** «دايماً في فتح الله»: the company copy in a free chain when it exists, else its own. */
export async function countTargetFor(db: Db, parsed: {orgId: string; companyId: string}):
  Promise<{target: FirebaseFirestore.DocumentReference; targetOrg: string}> {
  for (const f of [...await freeChainIds(db)].sort()) {
    const ref = db.doc(`organizations/${f}/companies/${parsed.companyId}`);
    if ((await ref.get()).exists) return {target: ref, targetOrg: f};
  }
  return {target: db.doc(`organizations/${parsed.orgId}/companies/${parsed.companyId}`), targetOrg: parsed.orgId};
}

/** Times of the web's reset audit rows for one chain. */
export async function webResetAuditAts(db: Db, org: string): Promise<unknown[]> {
  return (await db.collection("delegate_status_audit_logs")
    .where("type", "==", "billing_cycle_reset")
    .where("organizationUID", "==", org).get()).docs.map((d) => d.get("at"));
}

export type CountOutcome =
  | "not_activation" | "off" | "not_web" | "exempt" | "no_target"
  | "already_counted" | "same_event" | "counted" | "stale";

export interface CountArgs {
  path: string;
  before: Data | null;
  after: Data | null;
  eventId: string;
  /** The event's own time (context.timestamp); older than an hour writes nothing. */
  eventTime?: string;
  now?: Date;
  /** Test hook; defaults to the stamp's evidence. */
  inferNow?: (path: string, id: string, data: Data) => Promise<{source: string; confidence: string}>;
}

export async function countBilledActivation(db: Db, a: CountArgs):
  Promise<{outcome: CountOutcome; targetPath?: string; fee?: number; feeTargetPath?: string}> {
  if (!isRealActivation(a.before, a.after) || !a.after) return {outcome: "not_activation"};
  const parsed = parseDelegatePath(a.path);
  if (!parsed) return {outcome: "not_activation"};
  const after = a.after;
  const now = a.now || new Date();
  const periodCode = periodCodeAt(now);
  const cfg = await db.doc(BILLING_CONFIG_DOC).get();
  const on = cfg.exists && cfg.get(SERVER_COUNTS_FLAG) === true;
  // Web only, fail-closed.
  // - Stamped web (not rule 5): counted.
  // - Not stamped yet: the stamp's own evidence decides (web, high
  //   confidence), as stampDelegateSource would stamp it.
  // - A rule-5 stamp (web with no evidence, chainOrigin unknown): evidence
  //   of this write (the web raised the doc's version: approveUpdateRequest
  //   writes version + 1) or of the person's web origin (a web create
  //   request for the uid). Never statusReason or sibling copies: the reset
  //   itself writes billing_cycle_reset there (Grok 15:09). A web
  //   reactivation that writes no version (setDelegateAccountStatus) is
  //   not counted for a rule-5 doc: the rule-5 review decides those first.
  const stamped = inferSource(after.delegateSource, after.source);
  let source = stamped;
  if (stamped === "web" && !str(after.source) && str(after.chainOrigin) === "unknown") {
    source = versionRaised(a.before, after) || await hasWebCreateRequest(db, str(after.uid) || parsed.uid) ?
      "web" : "";
  } else if (!stamped) {
    const inferred = await (a.inferNow || inferPersonSourceNow)(a.path, parsed.uid, after);
    source = inferred.source === "web" && inferred.confidence === "high" ? "web" : "";
  }
  if (source !== "web") return {outcome: "not_web"};
  const uid = str(after.uid) || parsed.uid;
  const [req, cov] = await Promise.all([
    db.collection("delegate_requests").doc(uid).get(),
    db.collection("subscription_coverage").doc(`${periodCode}_${uid}`).get(),
  ]);
  const appAdded = req.exists && isAppAddedRegistration(req.id, (req.data() || {}) as Data);
  const covered = cov.exists && str(cov.get("status")) === "paid";
  const skip = skipReasonForDelegate(a.path, withoutResetHold(after), parsed.orgId, periodCode,
    new Set(appAdded ? [uid] : []), new Set(covered ? [uid] : []));
  if (skip) return {outcome: "exempt"};
  const {target, targetOrg} = await countTargetFor(db, parsed);
  // TAS-519 decision 2: the fee goes on the delegate's own company (what its
  // admin sees, what its chain's «فترة جديدة» zeroes), the count on target.
  const ownCompanyRef = db.doc(`organizations/${parsed.orgId}/companies/${parsed.companyId}`);
  const raised = versionRaised(a.before, after);
  const feeFor = (own: FirebaseFirestore.DocumentSnapshot | null): number => (own && own.exists ?
    activationFee({before: a.before, after, versionRaised: raised,
      companyType: str(own.get("type")) || str(after.companyType),
      at: Number.isNaN(Date.parse(a.eventTime || "")) ? now : new Date(a.eventTime as string)}) : 0);
  if (!on || eventTooOld(a.eventTime, now)) {
    const fee = raised ? feeFor(await ownCompanyRef.get()) : 0;
    if (!on) {
      functions.logger.info("countBilledDelegateActivation (off, would count)", {
        targetPath: target.path, eventId: a.eventId, periodCode, fee, feeTargetPath: ownCompanyRef.path,
      });
      return {outcome: "off", targetPath: target.path, fee, feeTargetPath: ownCompanyRef.path};
    }
    functions.logger.error("countBilledDelegateActivation event too old, not written (count by hand)", {
      targetPath: target.path, eventId: a.eventId, eventTime: a.eventTime, periodCode, fee,
      feeTargetPath: ownCompanyRef.path, sourcePath: a.path,
    });
    return {outcome: "stale", targetPath: target.path, fee, feeTargetPath: ownCompanyRef.path};
  }
  const ledgerRef = db.collection(BILLING_LEDGER).doc(ledgerId(parsed.companyId, uid));
  // Grok 14:36 point 1: a new count in the same period needs a reset of the
  // chain the person was counted in (ledger.targetPath), not of this event's
  // chain. Web resets write only an audit row until TAS-563.
  const auditAts = (org: string) => webResetAuditAts(db, org);
  const preLedger = await ledgerRef.get();
  const preOrg = countedOrg(preLedger.exists ? (preLedger.data() || {}) as Data : null) || targetOrg;
  const audits = new Map<string, unknown[]>([[preOrg, await auditAts(preOrg)]]);
  let fee = 0;
  const outcome = await db.runTransaction(async (tx): Promise<CountOutcome> => {
    fee = 0; // a retried transaction starts clean
    const ledger = await tx.get(ledgerRef);
    const ledgerData = ledger.exists ? (ledger.data() || {}) as Data : null;
    const resetOrg = countedOrg(ledgerData) || targetOrg;
    const sameCompany = ownCompanyRef.path === target.path;
    const [targetSnap, marker, ownRead] = await Promise.all([
      tx.get(target), tx.get(billingCycleMarkerRef(db, resetOrg, periodCode)),
      raised && !sameCompany ? tx.get(ownCompanyRef) : Promise.resolve(null),
    ]);
    if (!targetSnap.exists) return "no_target";
    const ownSnap = sameCompany ? targetSnap : ownRead;
    if (!audits.has(resetOrg)) audits.set(resetOrg, await auditAts(resetOrg));
    const decision = planBilledCount({
      ledger: ledgerData,
      periodCode,
      lastResetMs: lastResetMs(marker.exists ? (marker.data() || {}) as Data : null, audits.get(resetOrg) || []),
      eventId: a.eventId,
    });
    if (!decision.count) return decision.reason;
    if (raised && ownSnap && !ownSnap.exists) {
      functions.logger.warn("countBilledDelegateActivation own company missing: counted, no fee", {
        feeTargetPath: ownCompanyRef.path, eventId: a.eventId,
      });
    }
    fee = raised ? feeFor(ownSnap) : 0;
    const feeWrite = fee > 0 ? {deferredPayment: FieldValue.increment(fee), hasDeferredPayment: true} : {};
    tx.update(target, {
      totalApprovedDelegates: FieldValue.increment(1), updatedAt: FieldValue.serverTimestamp(),
      ...(sameCompany ? feeWrite : {}),
    });
    if (fee > 0 && !sameCompany) {
      tx.update(ownCompanyRef, {...feeWrite, updatedAt: FieldValue.serverTimestamp()});
    }
    tx.set(ledgerRef, {
      uid, companyId: parsed.companyId, periodCode, targetPath: target.path,
      countedAt: now.toISOString(), lastEventId: a.eventId, sourcePath: a.path,
      fee, feeTargetPath: fee > 0 ? ownCompanyRef.path : null,
    });
    return "counted";
  });
  functions.logger.info("countBilledDelegateActivation", {
    targetPath: target.path, eventId: a.eventId, periodCode, outcome, fee, feeTargetPath: ownCompanyRef.path,
  });
  return {outcome, targetPath: target.path, fee: outcome === "counted" ? fee : 0, feeTargetPath: ownCompanyRef.path};
}

// TAS-519 (Grok 23:20 point 2): retried on failure; the ledger's lastEventId
// makes a retry safe, and an event older than an hour writes nothing.
export const countBilledDelegateActivation = functions
  .runWith({failurePolicy: true})
  .firestore
  .document("organizations/{orgId}/companies/{companyId}/delegates/{delegateId}")
  .onWrite(async (change, context) => {
    await countBilledActivation(getFirestore(), {
      path: change.after.exists ? change.after.ref.path : change.before.ref.path,
      before: change.before.exists ? (change.before.data() || {}) : null,
      after: change.after.exists ? (change.after.data() || {}) : null,
      eventId: context.eventId,
      eventTime: context.timestamp,
    });
    return null;
  });
