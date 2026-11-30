/**
 * TAS-608: reads and writes of the ID-review restore (planIdReviewRestore),
 * inside the caller's transaction. Used by privilegedReuploadDelegateDocument
 * (review mode); every other path that brings a `supervisor_id_reupload`
 * delegate back to active (TAS-534 doc_reupload close, TAS-607 replace)
 * must go through the same two calls.
 *
 * The period's reset is known from billing_cycle_markers/{orgId}_{periodCode}:
 * startBillingCycle writes it (field `app`) in the same transaction that
 * claims the run, and the web «فترة جديدة» button writes it (field `web`,
 * TAS-563) before it reads the active delegates. The restore reads the
 * marker in its own transaction, so a reset that starts at the same moment
 * either sees the restored delegate (active: the reset holds it) or the
 * restore sees the marker (it holds it itself). Runs from before the marker
 * existed are found by a billing_cycles query (orgId + periodCode).
 */
import {FieldValue} from "firebase-admin/firestore";
import {
  BILLING_CYCLES,
  BILLING_PRIOR_SHARDS,
  BILLING_STATE_DONE,
  BILLING_STATE_RUNNING,
  billingRunId,
  parseDelegatePath,
  priorShardId,
} from "./billing_cycle";
import {HOLD_BILLING_CYCLE_RESET} from "./holds";
import {isAppAddedRegistration} from "./subscription_logic";
import {
  planIdReviewRestore,
  type IdReviewBillingCtx,
  type IdReviewResetSource,
  type IdReviewRestorePlan,
} from "./supervisor_delegate_doc_reupload_logic";

type Db = FirebaseFirestore.Firestore;
type Tx = FirebaseFirestore.Transaction;
type Data = Record<string, unknown>;

export const BILLING_CYCLE_MARKERS = "billing_cycle_markers";

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

export function billingCycleMarkerId(orgId: string, periodCode: string): string {
  return `${str(orgId)}_${str(periodCode)}`;
}

export function billingCycleMarkerRef(db: Db, orgId: string, periodCode: string) {
  return db.collection(BILLING_CYCLE_MARKERS).doc(billingCycleMarkerId(orgId, periodCode));
}

/** The app run's part of the marker (merge it, the web part stays). */
export function appMarkerFields(orgId: string, periodCode: string, cycleId: string, at: string): Data {
  return {
    orgId,
    periodCode,
    app: {runId: billingRunId(orgId, cycleId), cycleId, at},
    updatedAt: FieldValue.serverTimestamp(),
  };
}

export interface IdReviewBillingRead {
  resetSource: IdReviewResetSource;
  cycleId: string;
  runId: string;
  hasAppRun: boolean;
  appAddedRequest: boolean;
  paidCoverage: boolean;
}

/** Reads the restore's billing context. Call before any write in `tx`. */
export async function readIdReviewBillingTx(
  tx: Tx,
  db: Db,
  delegatePath: string,
  delegate: Data,
  periodCode: string,
  requestSnap?: FirebaseFirestore.DocumentSnapshot,
): Promise<IdReviewBillingRead> {
  const parsed = parseDelegatePath(delegatePath);
  const empty: IdReviewBillingRead = {
    resetSource: "", cycleId: "", runId: "", hasAppRun: false, appAddedRequest: false, paidCoverage: false,
  };
  if (!parsed || !periodCode) return empty;
  const uid = str(delegate.uid) || parsed.uid;
  const [marker, req, cov] = await Promise.all([
    tx.get(billingCycleMarkerRef(db, parsed.orgId, periodCode)),
    requestSnap ? Promise.resolve(requestSnap) : tx.get(db.collection("delegate_requests").doc(uid)),
    tx.get(db.collection("subscription_coverage").doc(`${periodCode}_${uid}`)),
  ]);
  const m = (marker.exists ? marker.data() : null) || {};
  const web = m.web && typeof m.web === "object";
  const app = (m.app && typeof m.app === "object") ? m.app as Data : null;
  // Grok #756 point 3: the app run's ids are kept also when the web reset too.
  let resetSource: IdReviewResetSource = web ? "web" : app ? "app" : "";
  let cycleId = app ? str(app.cycleId) : "";
  let runId = app ? str(app.runId) : "";
  if (!runId) {
    // Runs claimed before the marker existed.
    const runs = await tx.get(db.collection(BILLING_CYCLES)
      .where("orgId", "==", parsed.orgId)
      .where("periodCode", "==", periodCode));
    const run = runs.docs.find((r) => {
      const s = str(r.get("state"));
      return s === BILLING_STATE_RUNNING || s === BILLING_STATE_DONE;
    });
    if (run) {
      resetSource = web ? "web" : "app";
      cycleId = str(run.get("cycleId"));
      runId = run.id;
    }
  }
  return {
    resetSource,
    cycleId,
    runId,
    hasAppRun: runId !== "",
    appAddedRequest: req.exists && isAppAddedRegistration(req.id, (req.data() || {}) as Data),
    paidCoverage: cov.exists && str(cov.get("status")) === "paid",
  };
}

export function idReviewCtx(
  delegatePath: string,
  periodCode: string,
  read: IdReviewBillingRead,
  mode: string,
  actor: string,
  at: string,
): IdReviewBillingCtx {
  return {
    path: delegatePath,
    periodCode,
    resetSource: read.resetSource,
    hasAppRun: read.hasAppRun,
    ...(read.cycleId ? {cycleId: read.cycleId} : {}),
    appAddedRequest: read.appAddedRequest,
    paidCoverage: read.paidCoverage,
    mode,
    actor,
    at,
  };
}

/** The delegate fields a restore writes (merge into the caller's update). */
export function restoreDelegateFields(plan: IdReviewRestorePlan): Data {
  return {
    status: plan.status,
    statusReason: plan.statusReason === null ? FieldValue.delete() : plan.statusReason,
    // Only the reset hold is written: the others stay as stored.
    ...(plan.holdAdded ? {[`holds.${HOLD_BILLING_CYCLE_RESET}`]: plan.holds[HOLD_BILLING_CYCLE_RESET]} : {}),
    ...(plan.holdRemoved ? {[`holds.${HOLD_BILLING_CYCLE_RESET}`]: FieldValue.delete()} : {}),
    ...(plan.unprint ? {isPrinted: false} : {}),
    statusVersion: plan.statusVersion,
    holdsAuthorityAt: str(plan.history.at),
  };
}

/**
 * The restore's other writes: its statusHistory entry and, when it added
 * the hold of an app run, the delegate's prior on that run (the rollback
 * reads prior_shards like the run's own priors).
 */
export function writeIdReviewRestoreSideTx(
  tx: Tx,
  db: Db,
  delegateRef: FirebaseFirestore.DocumentReference,
  delegate: Data,
  plan: IdReviewRestorePlan,
  read: IdReviewBillingRead,
): void {
  tx.set(delegateRef.collection("statusHistory").doc(), {
    ...plan.history,
    writtenAt: FieldValue.serverTimestamp(),
  });
  if ((plan.holdAdded || plan.unprint) && read.runId) {
    const key = delegateRef.path;
    tx.set(db.collection(BILLING_CYCLES).doc(read.runId).collection(BILLING_PRIOR_SHARDS)
      .doc(priorShardId("delegate", key)), {
      kind: "delegate",
      key,
      prior: {
        isPrinted: Object.prototype.hasOwnProperty.call(delegate, "isPrinted") ? delegate.isPrinted : null,
      },
      addedBy: "idReviewRestore",
    }, {merge: true});
  }
}

export {planIdReviewRestore};
