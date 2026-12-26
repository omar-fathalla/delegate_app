/**
 * enforceSingleDelegatePublicId (TAS-246): keeps ONE delegatePublicId per
 * delegate on every copy and on users/{uid}. See delegate_public_id_logic.ts.
 *
 * Why on the server: a chain admin approving in the app can only read the
 * copies of its own chain, so the app's cross-chain lookup is denied and a
 * new code used to be allocated for every chain.
 *
 * Writes only delegatePublicId (Admin SDK). Its own writes trigger it again,
 * find every doc equal and stop.
 *
 * Deploy: functions:tashil-mobile-notifications:enforceSingleDelegatePublicId,
 *   functions:tashil-mobile-notifications:enforceSingleDelegatePublicIdOnUser
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {Firestore, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  Copy,
  Data,
  DELEGATE_COPY_PATH,
  PublicIdPlan,
  filterCopiesByIdentity,
  formatPublicId,
  planPublicId,
  publicIdCheckNeeded,
  userPublicIdCheckNeeded,
} from "./delegate_public_id_logic";
import {companyChains} from "./company_chain_autolink";

if (getApps().length === 0) initializeApp();

type Db = Firestore;

const companyOf = (path: string): string => path.split("/")[3] || "";

/**
 * TAS-501: everything the plan needs for one delegate, reads only.
 *  - copies with `uid == uid` (as before);
 *  - the same doc id (uid and docId) in every chain of the delegate's
 *    companies (opts.companyIds, the companies of the copies found, and
 *    users/{uid}.companyUID), like the autolink: copies with no `uid` field;
 *  - opts.extraPaths (the script's group, the trigger's own doc).
 * Only existing docs on organizations/{o}/companies/{c}/delegates/{id} are
 * kept (a set() on a missing path would create a doc with the code only),
 * then the identity check (filterCopiesByIdentity) drops other people.
 */
export async function loadPublicIdInputs(
  db: Db,
  uid: string,
  opts: {docId?: string; companyIds?: string[]; extraPaths?: string[]} = {},
): Promise<{copies: Copy[]; user: Copy | null; collisions: Array<{path: string; reason: string}>}> {
  const found = new Map<string, Data>();
  const snap = await db.collectionGroup("delegates").where("uid", "==", uid).get();
  for (const d of snap.docs) if (DELEGATE_COPY_PATH.test(d.ref.path)) found.set(d.ref.path, d.data() as Data);
  const userSnap = await db.doc(`users/${uid}`).get();
  const user = userSnap.exists ? {path: userSnap.ref.path, data: userSnap.data() as Data} : null;

  const extra = (opts.extraPaths || []).filter((p) => DELEGATE_COPY_PATH.test(p));
  const companies = new Set<string>([
    ...(opts.companyIds || []),
    ...Array.from(found.keys()).map(companyOf),
    ...extra.map(companyOf),
    typeof user?.data.companyUID === "string" ? user.data.companyUID.trim() : "",
  ].filter((c) => !!c));
  const ids = Array.from(new Set([uid, opts.docId || ""].filter((x) => !!x)));
  const wanted = new Set<string>(extra);
  for (const co of companies) {
    for (const chain of await companyChains(db, co)) {
      for (const id of ids) wanted.add(`organizations/${chain.id}/companies/${co}/delegates/${id}`);
    }
  }
  const paths = Array.from(wanted).filter((p) => DELEGATE_COPY_PATH.test(p) && !found.has(p));
  for (let i = 0; i < paths.length; i += 100) {
    const refs = paths.slice(i, i + 100).map((p) => db.doc(p));
    for (const s of await db.getAll(...refs)) if (s.exists) found.set(s.ref.path, s.data() as Data);
  }
  const all = Array.from(found.entries()).map(([path, data]) => ({path, data}));
  const f = filterCopiesByIdentity(uid, all, user);
  return {copies: f.copies, user, collisions: f.collisions};
}

/** Allocates when needed and writes the code on the plan's paths. */
export async function applyPublicIdPlan(db: Db, plan: PublicIdPlan): Promise<{code: string; written: number}> {
  if (!plan.paths.length) return {code: plan.canonical, written: 0};
  let code = plan.canonical;
  if (plan.allocate) {
    const counter = db.doc("counters/delegates");
    const n = await db.runTransaction(async (t) => {
      const c = await t.get(counter);
      const next = (Number(c.data()?.count) || 0) + 1;
      t.set(counter, {count: next}, {merge: true});
      return next;
    });
    code = formatPublicId(n);
  }
  if (!code) return {code: "", written: 0};

  const batch = db.batch();
  for (const p of plan.paths) batch.set(db.doc(p), {delegatePublicId: code}, {merge: true});
  await batch.commit();
  return {code, written: plan.paths.length};
}

/** Applies the plan for one delegate. Returns the code written, or "". */
export async function enforceSinglePublicId(
  db: Db,
  uid: string,
  opts: {docId?: string; companyIds?: string[]; extraPaths?: string[]} = {},
): Promise<{code: string; written: number; collisions: string[]}> {
  const inputs = await loadPublicIdInputs(db, uid, opts);
  const res = await applyPublicIdPlan(db, planPublicId(inputs.copies, inputs.user));
  return {...res, collisions: inputs.collisions.map((c) => c.path)};
}

export const enforceSingleDelegatePublicId = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB"})
  .firestore.document("organizations/{orgId}/companies/{companyId}/delegates/{uid}")
  .onWrite(async (change, context) => {
    const before = change.before.exists ? (change.before.data() as Data) : null;
    const after = change.after.exists ? (change.after.data() as Data) : null;
    if (!publicIdCheckNeeded(before, after)) return null;
    const docId = String(context.params.uid);
    const uid = (typeof after?.uid === "string" && after.uid.trim()) || docId;
    const res = await enforceSinglePublicId(getFirestore(), uid, {
      docId,
      companyIds: [String(context.params.companyId || "")],
      extraPaths: [change.after.ref.path],
    });
    if (res.written) functions.logger.info("enforceSingleDelegatePublicId", {uid, ...res});
    if (res.collisions.length) functions.logger.warn("enforceSingleDelegatePublicId collisions", {uid, paths: res.collisions});
    return null;
  });

/** Same rule when users/{uid} gets a code (written after the copies). */
export const enforceSingleDelegatePublicIdOnUser = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB"})
  .firestore.document("users/{uid}")
  .onWrite(async (change, context) => {
    const before = change.before.exists ? (change.before.data() as Data) : null;
    const after = change.after.exists ? (change.after.data() as Data) : null;
    if (!userPublicIdCheckNeeded(before, after)) return null;
    const uid = String(context.params.uid);
    // TAS-501: companyId comes from users/{uid}.companyUID inside the load.
    const res = await enforceSinglePublicId(getFirestore(), uid);
    if (res.written) functions.logger.info("enforceSingleDelegatePublicIdOnUser", {uid, ...res});
    if (res.collisions.length) functions.logger.warn("enforceSingleDelegatePublicIdOnUser collisions", {uid, paths: res.collisions});
    return null;
  });
