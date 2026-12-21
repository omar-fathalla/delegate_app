/**
 * onDelegateDirectDocWrite (TAS-543): a delegate document (photo, receipt,
 * ID card) written `pending` straight from a client (ProfileScreen,
 * UserProfileScreen, or the API: delegateFieldsSafe lets the delegate write
 * `documents`) opens or extends the delegate's one doc_reupload request and
 * alerts the super admin and technical support, like the supervisor callable
 * (TAS-534). The delegate's status is never written (user decision 10 Dec:
 * «يفضل اكتف عادي»).
 *
 * The delegate's own ID card (user decision 30 Nov) is not applied until
 * approved: this copy goes back to the old card (only if it still holds the
 * card the delegate wrote, and only the ID fields + the nationalityId entry),
 * and the new card waits on the request (proposed*). Each copy's own event
 * reverts that copy; the request is shared through the lock doc.
 *
 * Writes by servers (callables, reviews, autoLink, this revert) are skipped
 * (classifyWriter). Rollout switch DIRECT_DOC_REVIEW_MODE (functions env):
 *   log (default) — log authType / writer kind only (no uid, no numbers);
 *   request       — open requests and alert, no revert;
 *   full          — requests + the revert of the delegate's own ID card.
 *
 * Deploy: functions:tashil-mobile-notifications:onDelegateDirectDocWrite
 * (tashil-dev first, after scripts/backfill-doc-reupload-locks.js --apply).
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";
import {onDocumentUpdatedWithAuthContext} from "firebase-functions/v2/firestore";
import {
  DirectDocReviewMode,
  WriterKind,
  cardFieldsFromAfter,
  classifyWriter,
  directDocReviewMode,
  directPendingDocKeys,
  directWriteEligible,
  docTypesFor,
  idChanged,
  idRevertPatch,
  idSnapshot,
  proposedIdFields,
  uploaderRoleOf,
} from "./direct_doc_write_logic";
import {
  clearProposedIdFields,
  notifyDocReupload,
  readOpenDocReuploadTx,
  upsertOpenDocReuploadTx,
} from "./doc_reupload_request";
import {PROPOSED_ID_REJECTED} from "./doc_reupload_request_logic";

if (getApps().length === 0) initializeApp();

type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

export interface DirectDocWriteInput {
  orgId: string;
  companyId: string;
  delegateUid: string;
  before: Data;
  after: Data;
  authType: unknown;
  authId: unknown;
  mode?: DirectDocReviewMode;
}

export type DirectDocWriteResult =
  | {action: "skip"; why: string; writer?: WriterKind}
  | {action: "logged"; writer: WriterKind}
  | {action: "request"; writer: WriterKind; requestId: string; created: boolean; reverted: boolean};

/** The whole handler without the event wrapper (the emulator test calls it). */
export async function handleDirectDocWrite(
  db: FirebaseFirestore.Firestore,
  input: DirectDocWriteInput,
): Promise<DirectDocWriteResult> {
  const {before, after, delegateUid} = input;
  const keys = directPendingDocKeys(before.documents, after.documents);
  if (!keys.length) return {action: "skip", why: "no_pending_doc"};
  if (!directWriteEligible(after)) return {action: "skip", why: "not_eligible"};
  const writer = classifyWriter(input.authType, input.authId, delegateUid);
  const mode = input.mode ?? directDocReviewMode();
  logger.info("directDocWrite", {authType: String(input.authType || ""), writer, docKeys: keys, mode});
  if (writer === "server") return {action: "skip", why: "server", writer};
  if (mode === "log") return {action: "logged", writer};

  const idKey = keys.includes("nationalityId") && idChanged(before, after);
  const revertId = writer === "self" && idKey && mode === "full";
  let usersData: Data = {};
  if (writer === "client_other" && str(input.authId)) {
    try {
      usersData = (await db.collection("users").doc(str(input.authId)).get()).data() || {};
    } catch (err) {
      logger.warn("directDocWrite: writer users doc read failed", {err: String(err)});
    }
  }
  const role = uploaderRoleOf(writer, usersData.role);
  const name = writer === "self" ?
    str(after.fullName) || str(after.displayName) || str(after.name) :
    str(usersData.name) || str(usersData.fullName) || str(usersData.displayName);
  const docRef = db.collection("organizations").doc(input.orgId).collection("companies").doc(input.companyId)
    .collection("delegates").doc(delegateUid);
  const at = new Date().toISOString();
  const afterId = idSnapshot(after);

  const out = await db.runTransaction(async (tx) => {
    const curSnap = await tx.get(docRef);
    const state = await readOpenDocReuploadTx(tx, db, delegateUid);
    const cur = curSnap.data() || {};
    // Revert only while the copy still holds the card the delegate wrote: a
    // newer write (supervisor, super admin, another upload, or this same
    // event delivered again) is never undone, and then this card is not
    // proposed either.
    const reverted = revertId && curSnap.exists && idSnapshot(cur) === afterId;
    const reqKeys = revertId && !reverted ? keys.filter((k) => k !== "nationalityId") : keys;
    if (!reqKeys.length) return null;
    if (reverted) {
      const patch = idRevertPatch(cur, before);
      const top: Data = {};
      for (const [k, v] of Object.entries(patch.top)) top[k] = v === null ? FieldValue.delete() : v;
      tx.update(docRef, {...top, documents: patch.documents, updatedAt: FieldValue.serverTimestamp()});
    }
    const card = cardFieldsFromAfter(after, reqKeys);
    const proposal = reverted ? proposedIdFields(after) : {};
    const upsert = upsertOpenDocReuploadTx(tx, db, state, {
      delegateUid,
      docTypes: docTypesFor(reqKeys, before, after),
      at,
      create: {
        requestedByUid: writer === "self" ? delegateUid : str(input.authId),
        requestedByRole: role,
        requestedByName: name,
        requestSource: "direct_write",
        // The request card (app and web) shows supervisorName as «مقدم الطلب»,
        // so it carries the writer's name; supervisorUid only for a supervisor.
        supervisorName: name,
        ...(role === "supervisor" ? {supervisorUid: str(input.authId)} : {}),
        companyUID: input.companyId,
        companyName: str(after.companyName),
        organizationUID: input.orgId,
        organizationName: str(after.organizationName),
        fullName: str(after.fullName) || str(after.displayName) || str(after.name),
        ...card,
        ...proposal,
      },
      // Any newer ID card replaces an older proposal in full (the last card
      // wins, no field of the old one survives) and clears a rejection mark;
      // a card from someone else (not reverted) leaves no proposal at all.
      extend: {
        ...card,
        ...(reqKeys.includes("nationalityId") ?
          {...clearProposedIdFields(), [PROPOSED_ID_REJECTED]: FieldValue.delete()} : {}),
        ...proposal,
      },
    });
    return {upsert, reverted};
  });

  if (!out) return {action: "skip", why: "superseded", writer};
  if (out.upsert.created) {
    // An alert failure must not fail the trigger: the request is saved and
    // shows in the counter and the requests page.
    try {
      await notifyDocReupload(db, {kind: "new", requestId: out.upsert.id, req: out.upsert.data});
    } catch (err) {
      logger.error("directDocWrite: alert failed", {requestId: out.upsert.id, err: String(err)});
    }
  }
  return {
    action: "request",
    writer,
    requestId: out.upsert.id,
    created: out.upsert.created,
    reverted: out.reverted,
  };
}

export const onDelegateDirectDocWrite = onDocumentUpdatedWithAuthContext(
  {
    document: "organizations/{orgId}/companies/{companyId}/delegates/{delegateId}",
    region: "us-central1",
    memory: "256MiB",
    timeoutSeconds: 60,
    maxInstances: 20,
    retry: false,
  },
  async (event) => {
    const change = event.data;
    if (!change) return;
    try {
      await handleDirectDocWrite(getFirestore(), {
        orgId: event.params.orgId,
        companyId: event.params.companyId,
        delegateUid: event.params.delegateId,
        before: change.before.data() || {},
        after: change.after.data() || {},
        authType: event.authType,
        authId: event.authId,
      });
    } catch (err) {
      logger.error("directDocWrite failed", {id: event.id, err: String(err)});
    }
  },
);
