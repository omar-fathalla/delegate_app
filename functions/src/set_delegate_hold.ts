/**
 * Callable setDelegateHold. Super-admin, technical support, org-admin,
 * and company admin / company supervisor (one role) only.
 * TAS-721: the org-admin lifts admin_suspend in their own chain (not a seeded
 * unknown-reason one); org-admin / technical support lift billing_cycle_reset
 * only in a chain of config/subscriptions.freeChainOrgUids, or (TAS-877) in a
 * paid chain when the delegate is paid for the current period.
 * Flutter has no App Check yet, so this callable does not enforce it.
 *
 * Deploy: functions:tashil-mobile-notifications:setDelegateHold
 * Mode is process.env.HOLDS_AUTHORITY_MODE (default shadow). Flip or roll
 * back on tashil-dev with scripts/holds_authority_mode.sh — do not upload
 * source and do not deploy suspendExpiredSubscriptions with this function
 * or with a mode flip.
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {applyHoldChange, HoldApplyError} from "./holds_apply";
import {
  HOLD_BILLING_CYCLE_RESET,
  decideSetDelegateHold,
  holdsMode,
  isHoldKey,
  isHoldOp,
  isOrgAdminRole,
  type HoldsCaller,
} from "./holds";
import {loadPaidForPeriod, needsPaidForPeriodRead} from "./billing_reset_paid";
import {freeChainIds} from "./request_org_company_check";
import {claimBackedCaller} from "./staff_claims";

if (getApps().length === 0) initializeApp();

const opts = {timeoutSeconds: 30, memory: "256MB" as const};

function fail(code: functions.https.FunctionsErrorCode, reason: string): never {
  throw new functions.https.HttpsError(code, reason, {reason});
}

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

async function loadCaller(ctx: functions.https.CallableContext): Promise<HoldsCaller> {
  if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
    fail("unauthenticated", "sign_in_required");
  }
  const snap = await getFirestore().collection("users").doc(ctx.auth.uid).get();
  if (!snap.exists) fail("permission-denied", "caller_not_staff");
  // TAS-23: role and scope from the token claims, not the users doc.
  const d = claimBackedCaller(snap.data(), ctx.auth.token);
  return {
    uid: ctx.auth.uid,
    role: d.role,
    organizationUID: d.organizationUID,
    companyUID: d.companyUID,
    isActive: d.isActive,
  };
}

export const setDelegateHold = functions.region("us-central1").runWith(opts).https.onCall(
  async (data, ctx) => {
    try {
      const caller = await loadCaller(ctx);
      const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
      const orgId = str(p.orgId) || str(p.organizationUID);
      const companyId = str(p.companyId) || str(p.companyUID);
      const uid = str(p.uid);
      const hold = p.hold;
      const op = p.op;
      const note = str(p.note);
      const requestId = str(p.requestId);
      // TAS-721: a billing_cycle_reset remove needs the free-chain list
      // (config/subscriptions.freeChainOrgUids only, no subscriptionExempt,
      // same as firestore.rules freeChainOrg). Read outside the hold
      // transaction: the list rarely changes. A missing config or a failed
      // read = paid (refused with hold_not_allowed, not a generic error).
      let freeChain = false;
      if (hold === HOLD_BILLING_CYCLE_RESET && op === "remove" && orgId !== "") {
        try {
          freeChain = (await freeChainIds(getFirestore())).has(orgId);
        } catch (e) {
          functions.logger.warn("setDelegateHold: freeChainOrgUids read failed", {message: String(e)});
        }
      }
      // TAS-877: in a paid chain, a non-super caller may still lift it when
      // the delegate is paid for the current period (the web's TAS-821 rule).
      // Read outside the hold transaction, like the free-chain list; a failed
      // read = not paid (hold_not_allowed).
      let paidForPeriod = false;
      if (needsPaidForPeriodRead({hold, op, freeChain, uid, callerRole: caller.role})) {
        paidForPeriod = await loadPaidForPeriod(
          getFirestore(), uid, new Date(),
          (msg, meta) => functions.logger.warn(msg, meta),
        );
      }
      const decision = decideSetDelegateHold(
        caller, {orgId, companyId}, hold, op, note, {freeChain, paidForPeriod},
      );
      if (!decision.ok) {
        const code = decision.reason === "invalid_hold" ||
          decision.reason === "invalid_op" ||
          decision.reason === "invalid_target" ||
          decision.reason === "note_required" ?
          "invalid-argument" : "permission-denied";
        fail(code, decision.reason);
      }
      if (!isHoldKey(hold) || !isHoldOp(op)) fail("invalid-argument", "invalid_hold");
      const plan = await applyHoldChange(getFirestore(), {
        orgId, companyId, uid, op, hold,
        actor: caller.uid,
        note: note || undefined,
        requestId: requestId || undefined,
        source: "setDelegateHold",
        // TAS-721: a chain admin may not lift a seeded unknown-reason suspension.
        restrictSeededAdminSuspendRemove: isOrgAdminRole(caller.role),
      });
      return {
        ok: true,
        unchanged: !!plan.unchanged,
        reason: plan.reason || null,
        mode: plan.mode || holdsMode(),
        holds: plan.nextHolds,
        derivedStatus: plan.derivedStatus,
        statusVersion: plan.statusVersion,
      };
    } catch (e) {
      if (e instanceof functions.https.HttpsError) throw e;
      if (e instanceof HoldApplyError) {
        fail(e.httpCode, e.reason);
      }
      functions.logger.error("setDelegateHold failed", {message: String(e)});
      fail("internal", "unavailable");
    }
  },
);
