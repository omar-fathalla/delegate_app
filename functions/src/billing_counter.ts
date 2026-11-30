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
  // Web only, fail-closed: stamped web, or web from strong evidence (rule 3).
  let source = inferSource(after.delegateSource, after.source);
  if (!source) {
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
  // Web resets write only an audit row until TAS-563 (Grok 09:32 point 2).
  const audits = await db.collection("delegate_status_audit_logs")
    .where("type", "==", "billing_cycle_reset")
    .where("organizationUID", "==", targetOrg).get();
  const auditAts = audits.docs.map((d) => d.get("at"));
  const ledgerRef = db.collection(BILLING_LEDGER).doc(ledgerId(parsed.companyId, uid));
  const outcome = await db.runTransaction(async (tx): Promise<CountOutcome> => {
    const [ledger, targetSnap, marker] = await Promise.all([
      tx.get(ledgerRef), tx.get(target), tx.get(billingCycleMarkerRef(db, targetOrg, periodCode)),
    ]);
    if (!targetSnap.exists) return "no_target";
    const decision = planBilledCount({
      ledger: ledger.exists ? (ledger.data() || {}) as Data : null,
      periodCode,
      lastResetMs: lastResetMs(marker.exists ? (marker.data() || {}) as Data : null, auditAts),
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
