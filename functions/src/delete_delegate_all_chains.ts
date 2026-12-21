/**
 * TAS-1020 (user decision 2026-12-15, option (a)): deleteDelegateFromAllChains.
 *
 * A chain admin (or super admin / technical support) deleting a delegate
 * directly from the admin web removes it from the company in EVERY chain the
 * company is in, in one batch:
 *   - every copy organizations/{org}/companies/{co}/delegates/{uid};
 *   - the requests on it (targetDelegateId == uid) under each of those
 *     companies, except approved delete requests (kept for the audit trail,
 *     like onDeleteDelegate);
 *   - the company notification and the sent_notifications row of the
 *     caller's chain (the same text the web's client batch wrote).
 * Deleting one copy did not stick: reconcileCompanyChainLinks rebuilt it from
 * a copy in another chain. With no copy left there is no source to rebuild
 * from, and onDelegateLinkDeleted sees 0 live links and does the full cleanup
 * (device binding, sessions, delegate_requests). onDeleteDelegate (web) takes
 * 1 off `delegates` on each chain's company doc once.
 *
 * Input {organizationUID, companyUID, delegateId, reason}. The company must be
 * in organizationUID and the delegate must have a copy there.
 * Returns {deletedCopies, chains, deletedRequests}.
 *
 * Deploy (named only, tashil-dev first):
 *   functions:tashil-mobile-notifications:deleteDelegateFromAllChains
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {DocumentReference, DocumentSnapshot, FieldValue, Firestore, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  deleteAllChainsCaller,
  deleteAllChainsMessage,
  deletedDelegateMessage,
  notificationOrgName,
  parseDeleteAllChainsInput,
  requestDeleteBudget,
  requestToDelete,
} from "./delete_delegate_all_chains_logic";

if (getApps().length === 0) initializeApp();

type Db = Firestore;
type Ref = DocumentReference;
const GET_ALL_LIMIT = 300;

const CODE_FOR: Record<string, functions.https.FunctionsErrorCode> = {
  not_allowed: "permission-denied",
  company_not_in_chain: "not-found",
  delegate_not_found: "not-found",
  reason_required: "invalid-argument",
  invalid_ids: "invalid-argument",
};

function fail(reason: string): never {
  throw new functions.https.HttpsError(CODE_FOR[reason] ?? "failed-precondition",
    deleteAllChainsMessage(reason), {reason});
}

async function getAll(db: Db, refs: Ref[]): Promise<DocumentSnapshot[]> {
  const out: DocumentSnapshot[] = [];
  for (let i = 0; i < refs.length; i += GET_ALL_LIMIT) {
    const part = refs.slice(i, i + GET_ALL_LIMIT);
    if (part.length) out.push(...await db.getAll(...part));
  }
  return out;
}

/**
 * The delegate's copies in every chain of the company. Organizations are read
 * fresh (no cache), so a chain the company joined a moment ago is not missed:
 * a copy left there would be the source the reconcile rebuilds every other
 * copy from.
 */
export async function companyCopies(db: Db, companyUID: string, uid: string): Promise<{
  chains: string[];
  copies: Ref[];
}> {
  const orgs = (await db.collection("organizations").select().get()).docs.map((d) => d.id);
  const companies = await getAll(db, orgs.map((o) => db.doc(`organizations/${o}/companies/${companyUID}`)));
  const chains = orgs.filter((_, i) => companies[i].exists);
  const snaps = await getAll(db, chains.map((o) => db.doc(`organizations/${o}/companies/${companyUID}/delegates/${uid}`)));
  return {chains, copies: snaps.filter((s) => s.exists).map((s) => s.ref)};
}

export const deleteDelegateFromAllChains = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB"})
  .https.onCall(async (data, ctx) => {
    if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.", {reason: "sign_in_required"});
    }
    if (!ctx.app) console.warn("deleteDelegateFromAllChains: no App Check token (monitoring only)");
    const parsed = parseDeleteAllChainsInput(data);
    if (!parsed.ok) fail(parsed.reason);
    const {organizationUID, companyUID, delegateId, reason} = parsed.value;
    const caller = deleteAllChainsCaller(ctx.auth.token, organizationUID);
    if (!caller) fail("not_allowed");

    const db = getFirestore();
    const [orgSnap, companySnap, ownCopy] = await Promise.all([
      db.doc(`organizations/${organizationUID}`).get(),
      db.doc(`organizations/${organizationUID}/companies/${companyUID}`).get(),
      db.doc(`organizations/${organizationUID}/companies/${companyUID}/delegates/${delegateId}`).get(),
    ]);
    if (!companySnap.exists) fail("company_not_in_chain");
    if (!ownCopy.exists) fail("delegate_not_found");
    const delegate = ownCopy.data() || {};

    const {chains, copies} = await companyCopies(db, companyUID, delegateId);
    const batch = db.batch();
    copies.forEach((ref) => batch.delete(ref));

    let budget = requestDeleteBudget(copies.length);
    let deletedRequests = 0;
    let leftToTrigger = 0;
    const copyOrgs = copies.map((r) => r.path.split("/")[1]);
    const requestLists = await Promise.all(copyOrgs.map((org) =>
      db.collection(`organizations/${org}/companies/${companyUID}/requests`)
        .where("targetDelegateId", "==", delegateId).get()));
    for (const list of requestLists) {
      for (const d of list.docs) {
        if (!requestToDelete(d.data() || {})) continue;
        if (budget <= 0) {
          leftToTrigger++;
          continue;
        }
        batch.delete(d.ref);
        budget--;
        deletedRequests++;
      }
    }

    const callerDoc = (await db.doc(`users/${ctx.auth.uid}`).get()).data() || {};
    const callerName = callerDoc.displayName ?? callerDoc.fullName ?? callerDoc.name;
    const message = deletedDelegateMessage(
      String(delegate.fullName ?? "").trim(), String(delegate.delegatePublicId ?? "").trim(), reason);
    const ts = FieldValue.serverTimestamp();
    batch.set(db.collection(`organizations/${organizationUID}/companies/${companyUID}/notifications`).doc(), {
      message,
      organizationId: organizationUID,
      organizationName: notificationOrgName(orgSnap.get("name"), callerName),
      createdAt: ts,
      read: false,
    });
    batch.set(db.collection(`organizations/${organizationUID}/sent_notifications`).doc(), {
      message,
      targetCount: 1,
      createdAt: ts,
    });
    await batch.commit();

    functions.logger.info("deleteDelegateFromAllChains", {
      organizationUID, companyUID, delegateId, callerUid: ctx.auth.uid, role: caller.kind,
      companyChains: chains, deletedCopies: copies.length, copyChains: copyOrgs, deletedRequests, leftToTrigger,
    });
    return {deletedCopies: copies.length, chains: copyOrgs, deletedRequests};
  });
