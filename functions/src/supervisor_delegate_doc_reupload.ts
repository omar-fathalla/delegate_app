/**
 * Callable supervisorReuploadDelegateDocument: a supervisor replaces a
 * document of an active delegate in its company (server-side, budget).
 *
 * TAS-373 (user decision 2026-11-27, replaces 2026-11-15): only a new ID card
 * (nationalIdFront/Back) sends the delegate back to `pending`, with
 * statusReason `supervisor_id_reupload`; a privileged review that approves
 * the ID document restores `active`. A new personal photo or payment receipt
 * keeps the delegate `active`; the document itself waits for review.
 *
 * TAS-857: when the new ID card moves an `active` copy to `pending`, the open
 * sessions close: requireReLogin + forceLogoutAt on this copy in the same
 * transaction, then on every other copy of the person (match only, any
 * status, forceLogoutOtherCopies) best-effort. Deploy with TAS-807
 * (matchDelegatePersonDocs) on the same commit.
 *
 * Deploy: functions:tashil-mobile-notifications:supervisorReuploadDelegateDocument
 */
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  SUPERVISOR_ID_REUPLOAD_REASON,
  decideSupervisorDocReupload,
  documentKeyForDocType,
  isKnownSupervisorReuploadDocType,
  mergeReuploadedDocument,
  reuploadClosesSessions,
  reuploadSetsDelegatePending,
} from "./supervisor_delegate_doc_reupload_logic";
import {FIRESTORE_SENTINELS, forceLogoutOtherCopies} from "./force_logout_person";
import {
  ID_CARD_CHANGED_LOGOUT_CODE,
  ID_CARD_CHANGED_LOGOUT_MESSAGE,
  forceLogoutFields,
} from "./force_logout_logic";
import {validateDelegateDocumentObjectPath} from "./privileged_delegate_doc_reupload_logic";
import {refFieldsForDocType, requestRefFields} from "./delegate_doc_ref_fields";
import {claimBackedCaller} from "./staff_claims";
import {findCompanyDelegateCopy} from "./company_delegate_lookup";
import {OPEN_DOC_REUPLOAD_FIELD, PROPOSED_ID_REJECTED, hasProposedId} from "./doc_reupload_request_logic";
import {
  clearProposedIdFields,
  notifyDocReupload,
  readOpenDocReuploadTx,
  upsertOpenDocReuploadTx,
} from "./doc_reupload_request";

const opts = {timeoutSeconds: 60, memory: "256MB" as const};

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

async function loadCaller(uid: string, token: unknown) {
  const snap = await getFirestore().collection("users").doc(uid).get();
  if (!snap.exists) throw new functions.https.HttpsError("permission-denied", "caller_not_staff");
  // TAS-23: role and scope from the token claims, not the users doc.
  const d = claimBackedCaller(snap.data(), token);
  const raw = snap.data() || {};
  return {
    name: str(raw.name) || str(raw.fullName) || str(raw.displayName),
    uid,
    role: d.role,
    organizationUID: d.organizationUID,
    companyUID: d.companyUID,
  };
}

export const supervisorReuploadDelegateDocument = functions
  .region("us-central1")
  .runWith(opts)
  .https.onCall(async (data, ctx) => {
    if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
      throw new functions.https.HttpsError("unauthenticated", "sign_in_required");
    }
    const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
    const delegateUid = str(p.uid);
    const docType = str(p.docType);
    const newUrl = str(p.newUrl);
    // TAS-331: the Storage path of the uploaded file (new clients); it must
    // be inside this delegate's own delegate_documents folder.
    const newPath = str(p.newPath);
    if (!delegateUid || !docType || (!newUrl && !newPath)) {
      throw new functions.https.HttpsError("invalid-argument", "missing_fields");
    }
    if (newPath && (/^[a-z]+:/i.test(newPath) ||
        !validateDelegateDocumentObjectPath(newPath, delegateUid).ok)) {
      throw new functions.https.HttpsError("invalid-argument", "invalid_storage_path");
    }
    if (!isKnownSupervisorReuploadDocType(docType)) {
      throw new functions.https.HttpsError("invalid-argument", "unknown_doc_type");
    }

    const staff = await loadCaller(ctx.auth.uid, ctx.auth.token);
    const callerCo = str(staff.companyUID);
    if (!str(staff.organizationUID) || !callerCo || callerCo.includes("/") || delegateUid.includes("/")) {
      throw new functions.https.HttpsError("permission-denied", "out_of_scope");
    }

    const db = getFirestore();
    const copy = await findCompanyDelegateCopy(db, str(staff.organizationUID), callerCo, delegateUid);
    if (!copy) {
      throw new functions.https.HttpsError("not-found", "delegate_not_found");
    }
    // TAS-1189: the supervisor acts in the chain of the delegate's copy, which
    // is another chain of the same company for a «الشركات العامة» delegate.
    const callerOrg = copy.organizationUID;
    const caller = {...staff, organizationUID: callerOrg};
    const delegateRef = copy.ref;
    const snap = copy.snap;
    const delegateData = snap.data() || {};
    const delegateOrg = str(delegateData.organizationUID ?? delegateData.organizationId);
    const delegateCo = str(delegateData.companyUID ?? delegateData.companyId);
    const decision = decideSupervisorDocReupload(caller, {
      delegateUid,
      organizationUID: delegateOrg || callerOrg,
      companyUID: delegateCo || callerCo,
      status: delegateData.status,
      statusReason: delegateData.statusReason,
    }, docType);
    if (!decision.ok) {
      throw new functions.https.HttpsError("permission-denied", decision.reason);
    }

    const at = new Date().toISOString();
    const refFields = refFieldsForDocType(docType, newUrl, newPath);
    const toPending = reuploadSetsDelegatePending(docType);
    const reqRef = db.collection("delegate_requests").doc(delegateUid);
    // TAS-857: same fields as forceLogoutDelegatePerson (TAS-807).
    // TAS-875: the reason is text the delegate reads (old app builds show
    // it as written); the code is in forceLogoutCode for the new app.
    const logoutFields = forceLogoutFields({
      reason: ID_CARD_CHANGED_LOGOUT_MESSAGE,
      code: ID_CARD_CHANGED_LOGOUT_CODE,
      by: caller.uid,
    }, FIRESTORE_SENTINELS);

    // TAS-534: one transaction writes the delegate, the activation request
    // and the delegate's one open doc_reupload request (created here or
    // extended), so two quick uploads (ID front, then back) never open two.
    const txOut = await db.runTransaction(async (tx) => {
      const fresh = await tx.get(delegateRef);
      const cur = fresh.data() || {};
      // TAS-534 review (2): decide again on the transaction's read, so a
      // delegate suspended (or changed) after the first read is not moved
      // to pending by this upload (and later restored past the suspension).
      const again = decideSupervisorDocReupload(caller, {
        delegateUid,
        organizationUID: str(cur.organizationUID ?? cur.organizationId) || callerOrg,
        companyUID: str(cur.companyUID ?? cur.companyId) || callerCo,
        status: cur.status,
        statusReason: cur.statusReason,
      }, docType);
      if (!fresh.exists || !again.ok) {
        throw new functions.https.HttpsError(
          "permission-denied",
          fresh.exists && !again.ok ? again.reason : "delegate_not_found",
        );
      }
      const reqSnap = await tx.get(reqRef);
      // TAS-543: the open request comes from the lock doc
      // doc_reupload_open/{uid}, shared with the direct-write trigger; no
      // pointer is written on the delegate copy any more.
      const state = await readOpenDocReuploadTx(tx, db, delegateUid);
      const documents = mergeReuploadedDocument(cur.documents, docType, newUrl, at, newPath);
      // TAS-857: an active copy whose ID card changes closes the open
      // session in the same write (Grok note 3), so this copy is always
      // signed out even if the other copies below fail.
      const closes = reuploadClosesSessions(cur.status, docType);
      tx.update(delegateRef, {
        ...refFields,
        ...(toPending ? {status: "pending", statusReason: SUPERVISOR_ID_REUPLOAD_REASON} : {}),
        ...(closes ? {...logoutFields} : {}),
        documents,
        ...(cur[OPEN_DOC_REUPLOAD_FIELD] !== undefined ? {[OPEN_DOC_REUPLOAD_FIELD]: FieldValue.delete()} : {}),
        updatedAt: FieldValue.serverTimestamp(),
      });
      if (reqSnap.exists) {
        const reqDocs = mergeReuploadedDocument(reqSnap.data()?.documents, docType, newUrl, at, newPath);
        tx.set(reqRef, {
          ...refFields,
          documents: reqDocs,
          updatedAt: FieldValue.serverTimestamp(),
        }, {merge: true});
      }
      const upsert = upsertOpenDocReuploadTx(tx, db, state, {
        delegateUid,
        docTypes: [docType],
        at,
        create: {
          supervisorUid: caller.uid,
          supervisorName: caller.name,
          requestedByUid: caller.uid,
          requestedByRole: "supervisor",
          requestedByName: caller.name,
          requestSource: "supervisor_callable",
          companyUID: delegateCo || callerCo,
          companyName: str(cur.companyName),
          organizationUID: delegateOrg || callerOrg,
          organizationName: str(cur.organizationName),
          fullName: str(cur.fullName) || str(cur.displayName) || str(cur.name),
          // TAS-534 review (1): the uploaded file's URL/path, so the request
          // card shows what the reviewer approves (no delete sentinels on create).
          ...requestRefFields(docType, newUrl, newPath),
        },
        // TAS-534 review (1): the reviewer sees the new file on the card.
        // TAS-543: a newer ID card from the supervisor replaces an ID card the
        // delegate proposed (and an earlier rejection of that proposal).
        extend: {
          ...refFields,
          ...(documentKeyForDocType(docType) === "nationalityId" &&
            (hasProposedId(state.open?.data) || state.open?.data?.[PROPOSED_ID_REJECTED] !== undefined) ?
            {...clearProposedIdFields(), [PROPOSED_ID_REJECTED]: FieldValue.delete()} : {}),
        },
      });
      return {
        opened: upsert.created ? {id: upsert.id, data: upsert.data} : null,
        closes,
        person: closes ? cur : null,
      };
    });
    const opened = txOut.opened;

    if (txOut.closes && txOut.person) {
      // TAS-857: the other copies of the person (every chain, any status,
      // match only). Best-effort: the upload is saved and this copy is
      // already signed out; TAS-772 (a) blocks a new sign-in anyway.
      try {
        const out = await forceLogoutOtherCopies(txOut.person, delegateRef.path, logoutFields);
        functions.logger.info("id card change: other copies signed out", {
          delegateId: delegateUid, updated: out.updated, skipped: out.skipped, matched: out.matched,
        });
      } catch (err) {
        functions.logger.error("id card change: signing out other copies failed", {
          delegateId: delegateUid, code: String((err as {code?: unknown})?.code ?? ""),
        });
      }
    }

    if (docType === "personalPhoto") {
      await db.collection("users").doc(delegateUid).set(
        {
          photoURL: newUrl,
          profileImageUrl: newUrl,
          profileImagePath: newPath || FieldValue.delete(),
          updatedAt: FieldValue.serverTimestamp(),
        },
        {merge: true},
      );
    }
    if (opened) {
      // An alert failure must not fail the upload: the request is saved and
      // already shows in the super admin counter and requests page.
      try {
        await notifyDocReupload(db, {kind: "new", requestId: opened.id, req: opened.data});
      } catch (err) {
        functions.logger.error("doc_reupload alert failed", {requestId: opened.id, err: String(err)});
      }
    }
    return {ok: true, status: toPending ? "pending" : "active"};
  });