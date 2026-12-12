/**
 * TAS-666 (user decision 2026-12-10): a supervisor's delete_delegate request
 * is decided on the server.
 *
 * onDeleteDelegateRequestCreated (delegate_requests onCreate): for a pending
 * delete_delegate request, finds the delegate's copies in the request's
 * company, writes the server-only deleteApproverOrgUids (their chains, base
 * chain left out) and deleteCheck ('ok' / 'not_in_company'), and alerts the
 * admin of each of those chains. The rules let a chain admin read the request
 * only through deleteApproverOrgUids (organizationUIDs is client-written).
 *
 * approveDelegateDeleteRequest (callable {requestId, approve, reason}):
 * super admin, technical support, or the admin of a chain that holds the
 * delegate. Reject: one transaction (pending -> rejected) and the supervisor
 * alert. Approve: one transaction claims the request (pending -> approved,
 * deleteReview.cleanupDone false, targets stored), then every copy in the
 * request's company (all chains), users/{uid} for a field role,
 * delegate_tracking/{uid} with its breadcrumbs, then cleanupDone true and the
 * supervisor alert (fixed id: sent once). A call on an approved request whose
 * cleanup did not finish finishes it. onDelegateLinkDeleted leaves an
 * approved delete_delegate request as it is.
 *
 * Deploy (named only, tashil-dev first, prod with the release):
 *   functions:tashil-mobile-notifications:onDeleteDelegateRequestCreated
 *   functions:tashil-mobile-notifications:approveDelegateDeleteRequest
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {
  DeleteApprover,
  approverOrgsFromCopies,
  chainAdminNotifications,
  copyInCompany,
  deleteApproverFromClaims,
  deleteCallerDenied,
  deleteReasonMessage,
  deleteRequestState,
  deleteTargetUid,
  isDeleteRequest,
  isOrgAdminRole,
  parseDecisionInput,
  requestCompanyUid,
  storedReview,
  supervisorDecisionNotification,
  usersDocDeletable,
  RequestNotification,
} from "./delete_delegate_request_logic";

if (admin.apps.length === 0) admin.initializeApp();

type Db = admin.firestore.Firestore;
const FieldValue = admin.firestore.FieldValue;

const CODE_FOR: Record<string, functions.https.FunctionsErrorCode> = {
  not_approver: "permission-denied",
  own_request: "permission-denied",
  org_not_approver: "permission-denied",
  request_not_found: "not-found",
};

function fail(reason: string): never {
  const code = CODE_FOR[reason] ?? "failed-precondition";
  throw new functions.https.HttpsError(code, deleteReasonMessage(reason), {reason});
}

/**
 * The delegate's copies in one company: a path lookup in every chain and the
 * top-level delegates/{uid} (both find older copies with no uid field) plus
 * the collection-group query by uid (copies outside the nested path), kept to
 * the company.
 */
export async function findCompanyDelegateCopies(
  db: Db,
  uid: string,
  companyUid: string,
): Promise<admin.firestore.DocumentReference[]> {
  if (!uid || !companyUid) return [];
  const found = new Map<string, admin.firestore.DocumentReference>();
  const orgs = await db.collection("organizations").select().get();
  const refs = orgs.docs.map((o) =>
    db.doc(`organizations/${o.id}/companies/${companyUid}/delegates/${uid}`));
  for (let i = 0; i < refs.length; i += 300) {
    const snaps = await db.getAll(...refs.slice(i, i + 300));
    for (const s of snaps) if (s.exists) found.set(s.ref.path, s.ref);
  }
  const top = await db.doc(`delegates/${uid}`).get();
  if (top.exists && copyInCompany(top.ref.path, top.data() || {}, companyUid)) found.set(top.ref.path, top.ref);
  try {
    const byUid = await db.collectionGroup("delegates").where("uid", "==", uid).get();
    for (const d of byUid.docs) {
      if (copyInCompany(d.ref.path, d.data() || {}, companyUid)) found.set(d.ref.path, d.ref);
    }
  } catch (e) {
    // The path lookups above already cover the company's nested copies.
    console.warn("findCompanyDelegateCopies: uid query failed", String((e as Error)?.message ?? e));
  }
  return [...found.values()];
}

async function baseChainOrgs(db: Db): Promise<string[]> {
  const cfg = await db.doc("config/subscriptions").get();
  const raw = cfg.get("freeChainOrgUids");
  return Array.isArray(raw) ? raw.map((v) => String(v ?? "").trim()).filter(Boolean) : [];
}

/**
 * Org admins of a chain, by organizationUID only: the rules (users doc) and
 * the callable (orgId claim) accept that one chain, so an admin listed only
 * through organizationUIDs would get an alert it cannot act on.
 */
async function chainAdmins(db: Db, org: string): Promise<{uid: string; org: string}[]> {
  const byOrg = await db.collection("users").where("organizationUID", "==", org).get();
  const out = new Map<string, {uid: string; org: string}>();
  for (const d of byOrg.docs) {
    if (isOrgAdminRole(d.get("role"))) out.set(d.id, {uid: d.id, org});
  }
  return [...out.values()];
}

async function sendOnce(db: Db, n: RequestNotification | null): Promise<void> {
  if (!n) return;
  try {
    await db.collection("notifications").doc(n.id).create({...n.doc, createdAt: FieldValue.serverTimestamp()});
  } catch (e) {
    // ALREADY_EXISTS: sent by an earlier run.
    if ((e as {code?: number}).code !== 6) throw e;
  }
}

export const onDeleteDelegateRequestCreated = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB"})
  .firestore.document("delegate_requests/{requestId}")
  .onCreate(async (snap, context) => {
    const req = (snap.data() || {}) as Record<string, unknown>;
    if (!isDeleteRequest(req) || String(req.status ?? "") !== "pending") return null;
    if (req.deleteCheck != null) return null;
    const requestId = String(context.params.requestId);
    const db = admin.firestore();
    const uid = deleteTargetUid(req, requestId);
    const copies = await findCompanyDelegateCopies(db, uid, requestCompanyUid(req));
    const orgs = copies.length ? approverOrgsFromCopies(copies.map((r) => r.path), await baseChainOrgs(db)) : [];
    await snap.ref.update({
      deleteApproverOrgUids: orgs,
      deleteCheck: copies.length ? "ok" : "not_in_company",
      deleteCheckAt: FieldValue.serverTimestamp(),
    });
    functions.logger.info("onDeleteDelegateRequestCreated", {
      requestId, copies: copies.length, approverOrgs: orgs,
    });
    for (const org of orgs) {
      const admins = (await chainAdmins(db, org)).filter((a) => a.uid !== String(req.supervisorUid ?? ""));
      for (const n of chainAdminNotifications(requestId, req, admins)) await sendOnce(db, n);
    }
    return null;
  });

/**
 * Old requests with no company: the one company under the request's chain
 * that holds the delegate (as the old app code did). Two or more: unknown.
 */
async function companyFromChain(db: Db, org: string, uid: string): Promise<string> {
  if (!org || !uid) return "";
  const cos = await db.collection(`organizations/${org}/companies`).select().get();
  const refs = cos.docs.map((c) => db.doc(`organizations/${org}/companies/${c.id}/delegates/${uid}`));
  const hits: string[] = [];
  for (let i = 0; i < refs.length; i += 300) {
    const snaps = await db.getAll(...refs.slice(i, i + 300));
    for (const s of snaps) if (s.exists) hits.push(s.ref.path.split("/")[3]);
  }
  return hits.length === 1 ? hits[0] : "";
}

/**
 * The companies the delegate is known in: users/{uid} (companyUID /
 * companyId / companyIds) and the auth claims written at login (companyId /
 * companyIds). Used to find older copies that have no uid field.
 */
async function knownDelegateCompanies(db: Db, uid: string): Promise<string[]> {
  const out = new Set<string>();
  const add = (v: unknown) => {
    for (const x of Array.isArray(v) ? v : [v]) {
      const s = typeof x === "string" ? x.trim() : "";
      if (s && !s.includes("/")) out.add(s);
    }
  };
  const u = (await db.collection("users").doc(uid).get()).data() || {};
  add(u.companyUID); add(u.companyId); add(u.companyIds);
  try {
    const claims = (await admin.auth().getUser(uid)).customClaims || {};
    add(claims.companyId); add(claims.companyIds);
  } catch (e) {
    // No auth user (or no access): the users doc is enough.
  }
  return [...out];
}

/**
 * True when the delegate still has a copy outside the deleted targets (another
 * company): then users/{uid} and the tracking doc stay. Two lookups, like
 * findCompanyDelegateCopies: the collection-group query by uid, and a path
 * lookup (every chain x every company the delegate is known in, plus the
 * top-level delegates/{uid}) for older copies with no uid field. A failed
 * lookup keeps them too.
 */
export async function hasOtherCopies(db: Db, uid: string, targets: string[]): Promise<boolean> {
  const gone = new Set(targets);
  try {
    const byUid = await db.collectionGroup("delegates").where("uid", "==", uid).get();
    if (byUid.docs.some((d) => !gone.has(d.ref.path))) return true;
  } catch (e) {
    console.warn("hasOtherCopies: uid query failed", String((e as Error)?.message ?? e));
    return true;
  }
  try {
    const companies = await knownDelegateCompanies(db, uid);
    const orgs = companies.length ? (await db.collection("organizations").select().get()).docs : [];
    const refs = [db.doc(`delegates/${uid}`)];
    for (const o of orgs) {
      for (const c of companies) refs.push(db.doc(`organizations/${o.id}/companies/${c}/delegates/${uid}`));
    }
    const left = refs.filter((r) => !gone.has(r.path));
    for (let i = 0; i < left.length; i += 300) {
      const snaps = await db.getAll(...left.slice(i, i + 300));
      if (snaps.some((s) => s.exists)) return true;
    }
    return false;
  } catch (e) {
    console.warn("hasOtherCopies: path lookup failed", String((e as Error)?.message ?? e));
    return true;
  }
}

async function deleteTracking(db: Db, uid: string): Promise<void> {
  const ref = db.collection("delegate_tracking").doc(uid);
  for (;;) {
    const crumbs = await ref.collection("breadcrumbs").limit(400).get();
    if (crumbs.empty) break;
    const b = db.batch();
    crumbs.docs.forEach((c) => b.delete(c.ref));
    await b.commit();
  }
  await ref.delete();
}

/**
 * Steps A, C, D. Every step is safe to run again. users/{uid} and the
 * tracking doc go only when no copy is left in another company.
 */
async function runCleanup(db: Db, uid: string, targets: string[]): Promise<void> {
  for (let i = 0; i < targets.length; i += 400) {
    const b = db.batch();
    targets.slice(i, i + 400).forEach((p) => b.delete(db.doc(p)));
    await b.commit();
  }
  if (await hasOtherCopies(db, uid, targets)) {
    functions.logger.info("approveDelegateDeleteRequest: copies left in another company, users doc kept", {uid});
    return;
  }
  await db.runTransaction(async (tx) => {
    const ref = db.collection("users").doc(uid);
    const cur = await tx.get(ref);
    if (cur.exists && usersDocDeletable(cur.get("role"))) tx.delete(ref);
  });
  await deleteTracking(db, uid);
}

function reviewFields(approver: DeleteApprover, callerUid: string) {
  return {byUid: callerUid, role: approver.kind, orgUid: approver.org};
}

export const approveDelegateDeleteRequest = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 120, memory: "256MB"})
  .https.onCall(async (data, ctx) => {
    if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
      throw new functions.https.HttpsError("unauthenticated", "يجب تسجيل الدخول أولاً.", {reason: "sign_in_required"});
    }
    if (!ctx.app) console.warn("approveDelegateDeleteRequest: no App Check token (monitoring only)");
    const approver = deleteApproverFromClaims(ctx.auth.token);
    if (!approver) fail("not_approver");
    const parsed = parseDecisionInput(data);
    if (!parsed.ok) {
      throw new functions.https.HttpsError("invalid-argument", deleteReasonMessage(parsed.reason),
        {reason: parsed.reason});
    }
    const {requestId, approve, reason} = parsed.value;
    const callerUid = ctx.auth.uid;
    const db = admin.firestore();
    const reqRef = db.collection("delegate_requests").doc(requestId);

    const snap = await reqRef.get();
    if (!snap.exists) fail("request_not_found");
    const req = (snap.data() || {}) as Record<string, unknown>;
    if (!isDeleteRequest(req)) fail("not_delete_request");
    const uid = deleteTargetUid(req, requestId);

    // The reviewer's name comes from their users doc, never from the client.
    const me = (await db.collection("users").doc(callerUid).get()).data() || {};
    const reviewerName = String(me.fullName ?? me.name ?? me.displayName ?? "").trim().slice(0, 120);

    const state = deleteRequestState(req);
    // A decided request takes no other decision; a repeated approval is a no-op.
    if (state === "closed" || (state !== "pending" && !approve)) fail("not_pending");
    if (state === "done") return {done: true, alreadyDone: true};

    let targets: string[];
    if (state === "resume") {
      const stored = storedReview(req);
      const denied = deleteCallerDenied(approver, req, callerUid, stored.approverOrgUids);
      if (denied) fail(denied);
      targets = stored.targets;
    } else {
      let company = requestCompanyUid(req);
      if (!company && approver.kind !== "org_admin") {
        // Old requests with no company (the 7 Nov stubs): the delegate's own.
        const u = await db.collection("users").doc(uid).get();
        company = String(u.get("companyUID") ?? "").trim();
      }
      if (!company) company = await companyFromChain(db, String(req.organizationUID ?? "").trim(), uid);
      const copies = await findCompanyDelegateCopies(db, uid, company);
      // Approve needs copies to delete. A reject still closes a stale request
      // (delegate already gone): the chains the trigger stored decide who.
      if (copies.length === 0 && approve) fail("not_in_company");
      const stored = Array.isArray(req.deleteApproverOrgUids) ?
        (req.deleteApproverOrgUids as unknown[]).map((v) => String(v ?? "")).filter(Boolean) : [];
      const orgs = copies.length ?
        approverOrgsFromCopies(copies.map((r) => r.path), await baseChainOrgs(db)) : stored;
      const denied = deleteCallerDenied(approver, req, callerUid, orgs);
      if (denied) fail(denied);
      targets = copies.map((r) => r.path);

      const claimed = await db.runTransaction(async (tx) => {
        const cur = await tx.get(reqRef);
        const now = (cur.data() || {}) as Record<string, unknown>;
        if (deleteRequestState(now) !== "pending") return false;
        const at = new Date().toISOString();
        tx.update(reqRef, approve ? {
          status: "approved",
          reviewedBy: reviewerName,
          reviewedAt: at,
          deleteReview: {
            decision: "approved", ...reviewFields(approver, callerUid), approverOrgUids: orgs,
            targets, cleanupDone: false, at: FieldValue.serverTimestamp(),
          },
        } : {
          status: "rejected",
          rejectionReason: reason,
          reviewedBy: reviewerName,
          reviewedAt: at,
          deleteReview: {decision: "rejected", ...reviewFields(approver, callerUid), at: FieldValue.serverTimestamp()},
        });
        return true;
      });
      if (!claimed) {
        // Someone decided meanwhile: a second approval finishes the cleanup.
        const again = ((await reqRef.get()).data() || {}) as Record<string, unknown>;
        const s = deleteRequestState(again);
        if (s === "done") return {done: true, alreadyDone: true};
        if (s !== "resume" || !approve) fail("not_pending");
        targets = storedReview(again).targets;
      }
    }

    if (!approve) {
      await sendOnce(db, supervisorDecisionNotification(requestId, req, false, reason, reviewerName, approver.kind));
      functions.logger.info("approveDelegateDeleteRequest rejected", {requestId, role: approver.kind});
      return {done: true, rejected: true};
    }

    await runCleanup(db, uid, targets);
    await reqRef.update({
      "deleteReview.cleanupDone": true,
      "deleteReview.cleanupAt": FieldValue.serverTimestamp(),
    });
    await sendOnce(db, supervisorDecisionNotification(requestId, req, true, "", reviewerName, approver.kind));
    functions.logger.info("approveDelegateDeleteRequest approved", {
      requestId, role: approver.kind, org: approver.org, deleted: targets.length,
    });
    return {done: true, approved: true, deleted: targets.length};
  });
