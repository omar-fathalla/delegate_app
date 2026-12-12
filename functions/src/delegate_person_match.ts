/**
 * TAS-807: which delegate docs belong to one person, decided exactly as
 * delegateLoginV2 decides it (phone AND national ID together, never the uid):
 *
 *   findCandidates -> evaluateCandidates -> staff guard (TAS-22 / TAS-476)
 *   -> collidingIdsFor (TAS-541) -> profiles
 *
 * delegateLoginV2 and forceLogoutDelegatePerson both call matchDelegatePerson,
 * and TAS-772 / TAS-857 are meant to reuse it, so the matching lives in one
 * place. It takes a phone and a national ID and is not tied to any callable.
 * Firestore and Auth are parameters (default: the admin app) so the unit tests
 * run the real queries against an in-memory Firestore.
 */
import * as admin from "firebase-admin";
import {
  CandidateDecision,
  DelegateCandidate,
  DELEGATE_LOGIN_LOOKUP_PAGE_SIZE,
  candidateFromDelegateDoc,
  collidingDelegateIds,
  delegateAuthUids,
  delegateLookupPlan,
  stableDelegateAuthUid,
  evaluateCandidates,
  isStaffAccountRecord,
  normalizeNationalId,
  phoneQueryVariants,
  runDelegateLookups,
} from "./delegate_login_logic";
import {isDeletedDelegateStatus} from "./delegate_identity";

type Db = admin.firestore.Firestore;
type Auth = admin.auth.Auth;

export interface PersonMatchDeps {
  db: Db;
  auth: Auth;
}

function defaultDeps(): PersonMatchDeps {
  return {db: admin.firestore(), auth: admin.auth()};
}

/** The login (or lookup) a match is for: normalized phone and national ID. */
export interface PersonLogin {
  phone: string;
  nationalId: string;
}

export type PersonMatch =
  /** evaluateCandidates refused (not_found, wrong_*, inactive, deleted...). */
  | {outcome: "refused"; candidates: DelegateCandidate[]; decision: Exclude<CandidateDecision, {outcome: "ok"}>}
  /** The primary doc id is a staff account (TAS-22): never a delegate. */
  | {outcome: "staff"; candidates: DelegateCandidate[]; decision: Extract<CandidateDecision, {outcome: "ok"}>}
  /** The primary doc id is held by another person's live doc (TAS-541). */
  | {
      outcome: "collision";
      candidates: DelegateCandidate[];
      decision: Extract<CandidateDecision, {outcome: "ok"}>;
      colliding: string[];
    }
  | {
      outcome: "ok";
      candidates: DelegateCandidate[];
      decision: Extract<CandidateDecision, {outcome: "ok"}>;
      /** Non-primary ids dropped because they are staff uids. */
      staffIds: string[];
      /** Non-primary ids dropped because another person holds them. */
      colliding: string[];
      /** decision.ids minus staffIds and colliding. */
      ids: string[];
      /** The person's docs: candidates whose id is in ids. */
      profiles: DelegateCandidate[];
    };

/**
 * Every delegate doc of the person with this phone and national ID, after
 * the same refusals delegateLoginV2 applies. [primaryAuthUids] are the Auth
 * uids checked against staff accounts for the primary doc (delegateLoginV2
 * passes the legacy uid and, for dlg_ builds, the dlg_ uid; the default is
 * both). Lookup failures throw (TAS-486, fail closed).
 */
export async function matchDelegatePerson(
  login: PersonLogin,
  opts: {primaryAuthUids?: (primaryId: string) => string[]} = {},
  deps: PersonMatchDeps = defaultDeps(),
): Promise<PersonMatch> {
  const candidates = await findCandidates(login.phone, login.nationalId, deps.db);
  const decision = evaluateCandidates(candidates);
  if (decision.outcome !== "ok") return {outcome: "refused", candidates, decision};

  const primaryUids = (opts.primaryAuthUids ?? delegateAuthUids)(decision.primary.id);
  const checked = new Set<string>();
  for (const uid of primaryUids) {
    if (!uid || checked.has(uid)) continue;
    checked.add(uid);
    // Sequential, like delegateLoginV2: the second uid is read only when the
    // first is not staff.
    if (await isStaffAccount(uid, deps)) return {outcome: "staff", candidates, decision};
  }
  const staffIds: string[] = [];
  for (const id of decision.ids) {
    if (id !== decision.primary.id && await isStaffAccount(stableDelegateAuthUid(id), deps)) staffIds.push(id);
  }

  const colliding = await collidingIdsFor(decision.ids, candidates, login, deps.db);
  if (colliding.indexOf(decision.primary.id) !== -1) {
    return {outcome: "collision", candidates, decision, colliding};
  }
  const ids = decision.ids.filter(
    (id) => colliding.indexOf(id) === -1 && staffIds.indexOf(id) === -1,
  );
  const profiles = candidates.filter((candidate) => ids.indexOf(candidate.id) !== -1);
  return {outcome: "ok", candidates, decision, staffIds, colliding, ids, profiles};
}

export interface PersonDocsMatch {
  /** The person's docs (match only, any status). */
  profiles: DelegateCandidate[];
  /** Ids dropped because they are staff uids (TAS-22). */
  staffIds: string[];
  /** Ids dropped because another person holds them (TAS-541). */
  colliding: string[];
}

/**
 * TAS-857 (Grok note 1) / TAS-807: every doc of the person with this phone
 * and national ID, by matching only, never by the sign-in decision. A
 * forced sign-out must reach every copy even when sign-in is refused
 * (suspended, pending, ID card under review after TAS-772 (a)), where
 * evaluateCandidates returns no ids.
 *
 * A doc counts when: the national ID matches, it is on the login phone (a
 * copy found by national ID on another phone is not this login), it has an
 * identity (no ghost doc) and it is not deleted. Ids that are staff accounts
 * or that another person's live doc holds are dropped, as in sign-in.
 * Lookup failures throw (TAS-486, fail closed).
 */
export async function matchDelegatePersonDocs(
  login: PersonLogin,
  deps: PersonMatchDeps = defaultDeps(),
): Promise<PersonDocsMatch> {
  const candidates = await findCandidates(login.phone, login.nationalId, deps.db);
  const mine = candidates.filter((candidate) =>
    candidate.nationalIdMatches &&
    candidate.phoneMatchesLogin !== false &&
    candidate.hasIdentity !== false &&
    !isDeletedDelegateStatus(candidate.status));
  const ids = Array.from(new Set(mine.map((candidate) => candidate.id))).sort();
  const staffIds: string[] = [];
  for (const id of ids) {
    if (await isStaffAccount(stableDelegateAuthUid(id), deps)) staffIds.push(id);
  }
  const colliding = await collidingIdsFor(ids, candidates, login, deps.db);
  const profiles = mine.filter((candidate) =>
    staffIds.indexOf(candidate.id) === -1 && colliding.indexOf(candidate.id) === -1);
  return {profiles, staffIds, colliding};
}

export async function findCandidates(
  phone: string,
  nationalId: string,
  db: Db = admin.firestore(),
): Promise<DelegateCandidate[]> {
  const variants = phoneQueryVariants(phone);
  const docs = await queryDelegates(variants, nationalId, db);
  const candidates: DelegateCandidate[] = [];
  const seen = new Set<string>();

  for (const doc of docs) {
    if (seen.has(doc.ref.path)) continue;
    seen.add(doc.ref.path);
    // TAS-674: shared with scripts/backfill-delegate-claims.js.
    const candidate = candidateFromDelegateDoc(
      doc.ref.path,
      doc.id,
      doc.data() as Record<string, unknown>,
      {phone, nationalId},
    );
    if (candidate) candidates.push(candidate);
  }

  return candidates;
}

// TAS-486: any failed lookup throws DelegateLookupFailedError (fail closed).
// It is thrown inside findCandidates, before writeFailure, so a server fault
// never counts as a wrong attempt, and the catch in delegateLoginV2 answers
// internal + reason "unavailable" ("try again"), not bad_credentials.
async function queryDelegates(
  variants: string[],
  nationalId: string,
  db: Db,
): Promise<admin.firestore.QueryDocumentSnapshot[]> {
  const docs = await runDelegateLookups<admin.firestore.QueryDocumentSnapshot>(
    delegateLookupPlan(variants, normalizeNationalId(nationalId)),
    async (field, value, startAfter) => {
      let query: admin.firestore.Query = db.collectionGroup("delegates")
        .where(field, "==", value)
        .orderBy(admin.firestore.FieldPath.documentId())
        .limit(DELEGATE_LOGIN_LOOKUP_PAGE_SIZE);
      if (startAfter) query = query.startAfter(startAfter);
      return (await query.get()).docs;
    },
    DELEGATE_LOGIN_LOOKUP_PAGE_SIZE,
  );
  const byPath = new Map<string, admin.firestore.QueryDocumentSnapshot>();
  for (const doc of docs) byPath.set(doc.ref.path, doc);
  return Array.from(byPath.values());
}

/**
 * TAS-541: ids in this login that another live delegate doc (same doc id,
 * other path) holds for a different person. Found by the `uid` field
 * (collection-group index); a copy with no `uid` field is not seen until the
 * TAS-540 backfill.
 */
export async function collidingIdsFor(
  ids: string[],
  candidates: DelegateCandidate[],
  login: PersonLogin,
  db: Db = admin.firestore(),
): Promise<string[]> {
  if (ids.length === 0) return [];
  // Firestore "in" takes 10 values: query every id, in chunks (fail closed).
  const docs: admin.firestore.QueryDocumentSnapshot[] = [];
  for (let i = 0; i < ids.length; i += 10) {
    const part = await db.collectionGroup("delegates")
      .where("uid", "in", ids.slice(i, i + 10)).get();
    docs.push(...part.docs);
  }
  const others = docs
    .filter((doc) => ids.indexOf(doc.id) !== -1)
    .map((doc) => ({id: doc.id, path: doc.ref.path, data: doc.data() as Record<string, unknown>}));
  const ownPaths = new Set(candidates.map((c) => c.path).filter((p): p is string => !!p));
  return collidingDelegateIds(ids, others, ownPaths, login);
}

export async function isStaffAccount(
  uid: string,
  deps: PersonMatchDeps = defaultDeps(),
): Promise<boolean> {
  let record: admin.auth.UserRecord | null = null;
  try {
    record = await deps.auth.getUser(uid);
  } catch (error) {
    const code = (error as {code?: string}).code;
    if (code !== "auth/user-not-found") throw error;
  }
  const userDoc = await deps.db.collection("users").doc(uid).get();
  return isStaffAccountRecord({
    claimRole: record?.customClaims?.role,
    hasPassword: !!record?.providerData.some((p) => p.providerId === "password"),
    userDocRole: userDoc.exists ? userDoc.get("role") : "",
  });
}
