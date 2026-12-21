/**
 * TAS-48: recompute the live tracking verdict on the server.
 *
 * delegate_tracking/{delegateId} is written by the delegate's own app with
 * its own inside/outside verdict. This trigger loads the real branch
 * (organizations/{org}/branches/{id}, then root branches/{id}), computes
 * the distance from the delegate's last position, checks that the written
 * company/organization is the delegate's real membership, and stamps
 * server-only fields (verified*, statusMismatch, scopeMismatch). The rules
 * deny those fields to every client. Old app builds are unaffected.
 *
 * TAS-713: the same trigger sends the fake-GPS supervisor alert and audit
 * log when the app raises the flag with a new mockDetectedAt (see
 * delegate_tracking_mock_logic.ts). The two paths run one after the other,
 * each on its own: a failing mock path does not stop the verdict, and the
 * function throws afterwards so the event is retried (failurePolicy).
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:onDelegateTrackingWritten
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  TrackingInputs,
  isLiveMembership,
  needsVerification,
  sameInputs,
  trackingInputs,
  verifyTracking,
} from "./delegate_tracking_verify_logic";
import {
  MAX_RETRY_AGE_MS,
  MockAlertInput,
  branchNameOf,
  delegateNameOf,
  delegatePhoneOf,
  instantMs,
  mockAuditLog,
  mockNotification,
  newMockDetection,
  sameInstant,
  shouldAlert,
} from "./delegate_tracking_mock_logic";
import {zoneFor} from "./company_zone_logic";

if (getApps().length === 0) initializeApp();

// The ids come from the delegate's own write. One with "/" is not a doc id
// (.doc() would throw on every retry), so it matches nothing.
function docId(id: string): boolean {
  return id.length > 0 && !id.includes("/");
}

async function loadBranch(
  db: FirebaseFirestore.Firestore,
  inputs: TrackingInputs,
): Promise<Record<string, unknown> | null> {
  if (!docId(inputs.branchId)) return null;
  if (docId(inputs.organizationUID)) {
    const nested = await db.collection("organizations").doc(inputs.organizationUID)
      .collection("branches").doc(inputs.branchId).get();
    if (nested.exists) return nested.data() || {};
  }
  // Root branches are written by staff only (TAS-54), so they are trusted
  // whatever organization they carry (the app resolves them the same way).
  const root = await db.collection("branches").doc(inputs.branchId).get();
  return root.exists ? (root.data() || {}) : null;
}

async function loadMembership(
  db: FirebaseFirestore.Firestore,
  delegateId: string,
  inputs: TrackingInputs,
): Promise<Record<string, unknown> | null> {
  if (!docId(inputs.organizationUID) || !docId(inputs.companyUID)) return null;
  const snap = await db.collection("organizations").doc(inputs.organizationUID)
    .collection("companies").doc(inputs.companyUID)
    .collection("delegates").doc(delegateId).get();
  return snap.exists ? (snap.data() || {}) : null;
}

type Doc = Record<string, unknown> | null;

/** TAS-48: recompute the server verdict when an input changed. */
export async function applyTrackingVerification(
  db: FirebaseFirestore.Firestore,
  delegateId: string,
  ref: FirebaseFirestore.DocumentReference,
  before: Doc,
  after: Doc,
): Promise<void> {
  if (!needsVerification(before, after)) return;

  const inputs = trackingInputs(after);
  const [branch, membership] = await Promise.all([
    loadBranch(db, inputs),
    loadMembership(db, delegateId, inputs),
  ]);
  const verdict = verifyTracking({inputs, branch, membership});

  const written = await db.runTransaction(async (tx) => {
    const fresh = await tx.get(ref);
    // Deleted meanwhile, or a newer write changed the inputs: that newer
    // event computes its own verdict.
    if (!fresh.exists || !sameInputs(trackingInputs(fresh.data()), inputs)) return false;
    tx.update(ref, {
      ...verdict,
      verifiedAt: FieldValue.serverTimestamp(),
    });
    return true;
  });

  if (verdict.statusMismatch || verdict.scopeMismatch) {
    functions.logger.warn("onDelegateTrackingWritten: mismatch", {
      delegateId,
      clientStatus: inputs.clientStatus,
      verifiedStatus: verdict.verifiedStatus,
      verifiedDistanceMeters: verdict.verifiedDistanceMeters,
      reason: verdict.verifiedReason,
      statusMismatch: verdict.statusMismatch,
      scopeMismatch: verdict.scopeMismatch,
      written,
    });
  }
}

export type MockAlertResult =
  | "no_detection" | "not_member" | "superseded" | "already_alerted" | "sent";

/**
 * TAS-713: the fake-GPS alert. Nothing is read unless this event raised the
 * flag with a new mockDetectedAt. The company is the delegate's live
 * membership at the written path (the tracking doc's company fields are
 * written by the delegate); the day is the company's own day. The
 * notification, the audit log and mockNotifiedAt are one commit, with ids
 * from the event id (not guessable, stable on a retry of the same event).
 */
export async function applyMockAlert(
  db: FirebaseFirestore.Firestore,
  delegateId: string,
  ref: FirebaseFirestore.DocumentReference,
  before: Doc,
  after: Doc,
  eventId: string,
): Promise<MockAlertResult> {
  const detectedMs = newMockDetection(before, after);
  if (detectedMs == null || !after) return "no_detection";

  const inputs = trackingInputs(after);
  const membership = await loadMembership(db, delegateId, inputs);
  if (!isLiveMembership(membership)) {
    functions.logger.warn("onDelegateTrackingWritten: mock alert skipped, no live membership", {delegateId});
    return "not_member";
  }
  const link = membership || {};
  const companyId = inputs.companyUID;
  const organizationId = inputs.organizationUID;
  const linkBranchId = typeof link.branchId === "string" ? link.branchId.trim() : "";
  const [configSnap, branch] = await Promise.all([
    db.collection("company_payroll_configs").doc(companyId).get(),
    loadBranch(db, {...inputs, branchId: linkBranchId || inputs.branchId}),
  ]);
  const zone = zoneFor(configSnap.exists ? configSnap.data() : null);

  const alert: MockAlertInput = {
    delegateId,
    organizationId,
    companyId,
    delegateName: delegateNameOf(link) || String(after.delegateName || "").trim(),
    delegatePhone: delegatePhoneOf(link),
    branchName: branchNameOf(branch, after.branchName),
  };
  const detectedAt = after.mockDetectedAt;
  const docId = `mock_${eventId}`;

  return db.runTransaction(async (tx) => {
    const fresh = await tx.get(ref);
    const f = fresh.exists ? (fresh.data() || {}) : null;
    // A newer detection (or a delete) is handled by its own event.
    if (!f || f.isMockLocationDetected !== true || !sameInstant(f.mockDetectedAt, detectedAt)) {
      return "superseded" as MockAlertResult;
    }
    // A parallel run or a retry after a successful commit.
    if (!shouldAlert(detectedMs, instantMs(f.mockNotifiedAt), zone)) {
      return "already_alerted" as MockAlertResult;
    }
    tx.set(db.collection("notifications").doc(docId),
      mockNotification(alert, FieldValue.serverTimestamp()));
    tx.set(db.collection("security_audit_logs").doc(docId), mockAuditLog(alert, {
      latitude: typeof after.lastLatitude === "number" ? after.lastLatitude : null,
      longitude: typeof after.lastLongitude === "number" ? after.lastLongitude : null,
    }, detectedAt));
    tx.update(ref, {mockNotifiedAt: detectedAt});
    return "sent" as MockAlertResult;
  });
}

/**
 * Both paths, one after the other (they transact on the same doc, so
 * running them together would only contend). Throws when one failed so the
 * event is retried, unless the event is already older than an hour.
 */
export async function handleTrackingWrite(
  db: FirebaseFirestore.Firestore,
  e: {delegateId: string; ref: FirebaseFirestore.DocumentReference; before: Doc; after: Doc;
    eventId: string; eventAgeMs: number},
): Promise<{mock: MockAlertResult | null}> {
  if (!e.after) return {mock: null};
  const errors: unknown[] = [];
  let mock: MockAlertResult | null = null;
  try {
    mock = await applyMockAlert(db, e.delegateId, e.ref, e.before, e.after, e.eventId);
  } catch (err) {
    errors.push(err);
    functions.logger.error("onDelegateTrackingWritten: mock alert failed", {
      delegateId: e.delegateId, message: String(err)});
  }
  try {
    await applyTrackingVerification(db, e.delegateId, e.ref, e.before, e.after);
  } catch (err) {
    errors.push(err);
    functions.logger.error("onDelegateTrackingWritten: verification failed", {
      delegateId: e.delegateId, message: String(err)});
  }
  if (errors.length === 0) return {mock};
  if (e.eventAgeMs > MAX_RETRY_AGE_MS) {
    functions.logger.error("onDelegateTrackingWritten: giving up on an old event", {
      delegateId: e.delegateId, eventAgeMs: e.eventAgeMs});
    return {mock};
  }
  throw errors[0];
}

// TAS-713: retried on failure; both paths are idempotent (sameInputs,
// mockNotifiedAt) and an event older than an hour is dropped.
export const onDelegateTrackingWritten = functions.runWith({failurePolicy: true}).firestore
  .document("delegate_tracking/{delegateId}")
  .onWrite(async (change, context) => {
    await handleTrackingWrite(getFirestore(), {
      delegateId: context.params.delegateId as string,
      ref: change.after.ref,
      before: change.before.exists ? (change.before.data() || {}) : null,
      after: change.after.exists ? (change.after.data() || {}) : null,
      eventId: context.eventId,
      eventAgeMs: Date.now() - Date.parse(context.timestamp),
    });
  });
