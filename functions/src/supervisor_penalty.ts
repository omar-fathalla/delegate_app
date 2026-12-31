import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {readCompanyCurrency} from "./company_currency";
import {findCompanyDelegateCopy} from "./company_delegate_lookup";
import {personName} from "./supervisor_cards_logic";
import {
  buildPenaltyDoc,
  isActiveDelegate,
  isIssuerDenial,
  isSameSupervisorPenalty,
  issuerScope,
  parsePenaltyInput,
  parseRequestId,
  penaltyDocIdFor,
  REQUEST_CONFLICT_MESSAGE,
} from "./supervisor_penalty_logic";

/**
 * createSupervisorPenalty (TAS-320, reworked in TAS-424)
 *
 * The company supervisor (= the company's HR admin; user decision
 * 2026-11-28) records a penalty on a delegate of its own company. Any
 * delegate token is refused, whatever its `position`: there is no
 * "supervisor delegate". The penalty is ISSUED at once and the HR payroll
 * deducts it in the month it was created; the client cannot write ISSUED
 * itself (TAS-421), so the server does it.
 * onPenaltyCreated notifies the organization's managers and the delegate (TAS-365).
 *
 * Request: { organizationUID?, companyUID?, targetDelegateId, title, category,
 *            incidentDescription?, fineAmount, branchId?, branchName?, requestId? }
 * Response: { ok: true, penaltyId, already? }
 *
 * TAS-580: with `requestId` the penalty is written once at
 * `penalties/sp_<requestId>`; a retry of the same request returns the same
 * penaltyId (`already: true`), a different one refuses `request_conflict`.
 * Without it (old app) the id stays random.
 *
 *   firebase deploy --project <id> --only functions:tashil-mobile-notifications:createSupervisorPenalty
 */
export const createSupervisorPenalty = functions
  .region("us-central1")
  .https.onCall(async (data: unknown, context) => {
    const token = context.auth?.token as Record<string, unknown> | undefined;
    const uid = context.auth?.uid ?? "";
    const db = getFirestore();
    // A delegate token is refused before any read.
    const userSnap = uid && token && String(token.role ?? "").toLowerCase() !== "delegate" ?
      await db.collection("users").doc(uid).get() : undefined;
    const user = userSnap?.exists ? userSnap.data() : undefined;
    const scope = issuerScope(data, token, user);
    if (isIssuerDenial(scope)) {
      throw new functions.https.HttpsError(scope.code, scope.message, {reason: scope.reason});
    }
    const input = parsePenaltyInput(data);
    if ("error" in input) {
      throw new functions.https.HttpsError("invalid-argument", input.error);
    }
    const request = parseRequestId(data);
    if ("error" in request) {
      throw new functions.https.HttpsError("invalid-argument", request.error, {reason: "bad_request_id"});
    }
    const supervisor = {id: uid, data: user as Record<string, unknown>};
    const ids = [uid];
    if (ids.includes(input.targetDelegateId)) {
      throw new functions.https.HttpsError("invalid-argument", "ماينفعش تضيف جزاء على نفسك.",
        {reason: "self"});
    }
    // TAS-1189: a «الشركات العامة» delegate may be only in another chain of
    // the caller's company; the penalty then belongs to that chain.
    const copy = await findCompanyDelegateCopy(db, scope.organizationUID, scope.companyUID, input.targetDelegateId);
    const target = copy?.snap.data();
    if (!copy || !target || !isActiveDelegate(target)) {
      throw new functions.https.HttpsError("not-found", "المندوب مش موجود في شركتك.",
        {reason: "target_not_in_company"});
    }
    const [companySnap, currency] = await Promise.all([
      db.doc(`organizations/${copy.organizationUID}/companies/${scope.companyUID}`).get(),
      // TAS-767: the company's currency (AED or EGP), read once.
      readCompanyCurrency(db, scope.companyUID),
    ]);
    const company = companySnap.data() || {};

    const doc = buildPenaltyDoc({
      input,
      organizationUID: copy.organizationUID,
      companyUID: scope.companyUID,
      companyName: String(company.name || target.companyName || ""),
      supervisorId: supervisor.id,
      supervisorName: personName(supervisor.data),
      supervisorPhone: String(supervisor.data.phoneNumber || supervisor.data.phone || ""),
      targetName: personName(target),
      currency,
    });
    const ref = request.requestId ?
      db.collection("penalties").doc(penaltyDocIdFor(request.requestId)) :
      db.collection("penalties").doc();
    const now = FieldValue.serverTimestamp();
    // notifyByServerAt == updatedAt: onPenaltyCreated notifies the delegate
    // at once (TAS-365), no old-app notification to wait for.
    const full = {...doc, penaltyId: ref.id, createdAt: now, updatedAt: now, issuedAt: now,
      notifyByServerAt: now};
    let already = false;
    if (request.requestId) {
      // A transaction: two calls racing on the same requestId write one doc,
      // the other sees it and answers like a retry.
      already = await db.runTransaction(async (tx) => {
        const existing = await tx.get(ref);
        if (existing.exists) {
          if (!isSameSupervisorPenalty(existing.data() || {}, doc)) {
            throw new functions.https.HttpsError("failed-precondition", REQUEST_CONFLICT_MESSAGE,
              {reason: "request_conflict"});
          }
          return true;
        }
        tx.create(ref, full);
        return false;
      });
    } else {
      await ref.set(full);
    }
    functions.logger.info("createSupervisorPenalty", {
      penaltyId: ref.id, companyUID: scope.companyUID, supervisorId: supervisor.id,
      targetDelegateId: input.targetDelegateId, fineAmount: input.fineAmount,
      requestId: request.requestId, already,
    });
    return {ok: true, penaltyId: ref.id, ...(already ? {already: true} : {})};
  });
