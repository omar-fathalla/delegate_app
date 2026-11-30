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
 * OFF unless config/billing.serverCountsDelegates === true: then it writes
 * nothing (no ledger, no increment) and only logs. Turn it on in the same
 * window as the web removes its own increments (TAS-519) and writes its
 * reset marker (TAS-563).
 *
 * Deploy: functions:tashil-mobile-notifications:countBilledDelegateActivation
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {FieldValue} from "firebase-admin/firestore";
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
  isRealActivation,
  lastResetMs,
  ledgerId,
  planBilledCount,
  withoutResetHold,
} from "./billing_counter_logic";

if (admin.apps.length === 0) admin.initializeApp();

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

export type CountOutcome =
  | "not_activation" | "off" | "not_web" | "exempt" | "no_target"
  | "already_counted" | "same_event" | "counted";

export interface CountArgs {
  path: string;
  before: Data | null;
  after: Data | null;
  eventId: string;
  now?: Date;
  /** Test hook; defaults to the stamp's evidence. */
  inferNow?: (path: string, id: string, data: Data) => Promise<{source: string; confidence: string}>;
}

export async function countBilledActivation(db: Db, a: CountArgs): Promise<{outcome: CountOutcome; targetPath?: string}> {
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
  // «دايماً في فتح الله»: the company copy in a free chain when it exists.
  let target = db.doc(`organizations/${parsed.orgId}/companies/${parsed.companyId}`);
  let targetOrg = parsed.orgId;
  for (const f of [...await freeChainIds(db)].sort()) {
    const ref = db.doc(`organizations/${f}/companies/${parsed.companyId}`);
    if ((await ref.get()).exists) {
      target = ref; targetOrg = f; break;
    }
  }
  if (!on) {
    functions.logger.info("countBilledDelegateActivation (off, would count)", {
      targetPath: target.path, eventId: a.eventId, periodCode,
    });
    return {outcome: "off", targetPath: target.path};
  }
  const ledgerRef = db.collection(BILLING_LEDGER).doc(ledgerId(parsed.companyId, uid));
  // Grok 14:36 point 1: a new count in the same period needs a reset of the
  // chain the person was counted in (ledger.targetPath), not of this event's
  // chain. Web resets write only an audit row until TAS-563.
  const auditAts = async (org: string) => (await db.collection("delegate_status_audit_logs")
    .where("type", "==", "billing_cycle_reset")
    .where("organizationUID", "==", org).get()).docs.map((d) => d.get("at"));
  const preLedger = await ledgerRef.get();
  const preOrg = countedOrg(preLedger.exists ? (preLedger.data() || {}) as Data : null) || targetOrg;
  const audits = new Map<string, unknown[]>([[preOrg, await auditAts(preOrg)]]);
  const outcome = await db.runTransaction(async (tx): Promise<CountOutcome> => {
    const ledger = await tx.get(ledgerRef);
    const ledgerData = ledger.exists ? (ledger.data() || {}) as Data : null;
    const resetOrg = countedOrg(ledgerData) || targetOrg;
    const [targetSnap, marker] = await Promise.all([
      tx.get(target), tx.get(billingCycleMarkerRef(db, resetOrg, periodCode)),
    ]);
    if (!targetSnap.exists) return "no_target";
    if (!audits.has(resetOrg)) audits.set(resetOrg, await auditAts(resetOrg));
    const decision = planBilledCount({
      ledger: ledgerData,
      periodCode,
      lastResetMs: lastResetMs(marker.exists ? (marker.data() || {}) as Data : null, audits.get(resetOrg) || []),
      eventId: a.eventId,
    });
    if (!decision.count) return decision.reason;
    tx.update(target, {totalApprovedDelegates: FieldValue.increment(1), updatedAt: FieldValue.serverTimestamp()});
    tx.set(ledgerRef, {
      uid, companyId: parsed.companyId, periodCode, targetPath: target.path,
      countedAt: now.toISOString(), lastEventId: a.eventId, sourcePath: a.path,
    });
    return "counted";
  });
  functions.logger.info("countBilledDelegateActivation", {targetPath: target.path, eventId: a.eventId, periodCode, outcome});
  return {outcome, targetPath: target.path};
}

export const countBilledDelegateActivation = functions.firestore
  .document("organizations/{orgId}/companies/{companyId}/delegates/{delegateId}")
  .onWrite(async (change, context) => {
    await countBilledActivation(admin.firestore(), {
      path: change.after.exists ? change.after.ref.path : change.before.ref.path,
      before: change.before.exists ? (change.before.data() || {}) : null,
      after: change.after.exists ? (change.after.data() || {}) : null,
      eventId: context.eventId,
    });
    return null;
  });
