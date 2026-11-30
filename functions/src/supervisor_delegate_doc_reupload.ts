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
 * Deploy: functions:tashil-mobile-notifications:supervisorReuploadDelegateDocument
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {FieldValue} from "firebase-admin/firestore";
import {
  SUPERVISOR_ID_REUPLOAD_REASON,
  decideSupervisorDocReupload,
  isKnownSupervisorReuploadDocType,
  mergeReuploadedDocument,
  reuploadSetsDelegatePending,
} from "./supervisor_delegate_doc_reupload_logic";
import {validateDelegateDocumentObjectPath} from "./privileged_delegate_doc_reupload_logic";
import {refFieldsForDocType, requestRefFields} from "./delegate_doc_ref_fields";
import {claimBackedCaller} from "./staff_claims";
import {
  DOC_REUPLOAD_REQUEST_TYPE,
  OPEN_DOC_REUPLOAD_FIELD,
  addDocKey,
} from "./doc_reupload_request_logic";
import {notifyDocReupload, readOpenDocReupload} from "./doc_reupload_request";

const opts = {timeoutSeconds: 60, memory: "256MB" as const};

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

async function loadCaller(uid: string, token: unknown) {
  const snap = await admin.firestore().collection("users").doc(uid).get();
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

    const caller = await loadCaller(ctx.auth.uid, ctx.auth.token);
    const callerOrg = str(caller.organizationUID);
    const callerCo = str(caller.companyUID);
    if (!callerOrg || !callerCo) {
      throw new functions.https.HttpsError("permission-denied", "out_of_scope");
    }

    const db = admin.firestore();
    const delegateRef = db
      .collection("organizations")
      .doc(callerOrg)
      .collection("companies")
      .doc(callerCo)
      .collection("delegates")
      .doc(delegateUid);
    const snap = await delegateRef.get();
    if (!snap.exists) {
      throw new functions.https.HttpsError("not-found", "delegate_not_found");
    }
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

    // TAS-534: one transaction writes the delegate, the activation request
    // and the delegate's one open doc_reupload request (created here or
    // extended), so two quick uploads (ID front, then back) never open two.
    const opened = await db.runTransaction(async (tx) => {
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
      const open = await readOpenDocReupload((r) => tx.get(r), db, cur);
      const documents = mergeReuploadedDocument(cur.documents, docType, newUrl, at, newPath);
      const openRef = open ? open.ref : db.collection("delegate_requests").doc();
      tx.update(delegateRef, {
        ...refFields,
        ...(toPending ? {status: "pending", statusReason: SUPERVISOR_ID_REUPLOAD_REASON} : {}),
        documents,
        [OPEN_DOC_REUPLOAD_FIELD]: openRef.id,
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
      const docTypes = (open && Array.isArray(open.data.docTypes)) ?
        open.data.docTypes.filter((t: unknown) => typeof t === "string") as string[] : [];
      const docKeys = addDocKey(open ? open.data.docKeys : [], docType);
      if (open) {
        tx.set(openRef, {
          // TAS-534 review (1): the reviewer sees the new file on the card.
          ...refFields,
          docKeys,
          docTypes: docTypes.includes(docType) ? docTypes : [...docTypes, docType],
          lastUploadAt: at,
          updatedAt: FieldValue.serverTimestamp(),
        }, {merge: true});
        return null;
      }
      const reqDoc: Record<string, unknown> = {
        id: openRef.id,
        requestType: DOC_REUPLOAD_REQUEST_TYPE,
        actionType: DOC_REUPLOAD_REQUEST_TYPE,
        status: "pending",
        paymentStatus: "not_required",
        paymentMethod: "not_required",
        supervisorUid: caller.uid,
        supervisorName: caller.name,
        companyUID: delegateCo || callerCo,
        companyName: str(cur.companyName),
        organizationUID: delegateOrg || callerOrg,
        organizationName: str(cur.organizationName),
        existingDelegateUid: delegateUid,
        fullName: str(cur.fullName) || str(cur.displayName) || str(cur.name),
        docKeys,
        docTypes: [docType],
        // TAS-534 review (1): the uploaded file's URL/path, so the request
        // card shows what the reviewer approves (no delete sentinels on create).
        ...requestRefFields(docType, newUrl, newPath),
        fee: 0,
        remainingMonths: 0,
        createdAt: at,
        lastUploadAt: at,
        updatedAt: FieldValue.serverTimestamp(),
      };
      tx.set(openRef, reqDoc);
      return {id: openRef.id, data: reqDoc};
    });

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