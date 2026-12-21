/**
 * TAS-807 (user decision 2026-12-10: «الإجباري طلعه من كل السلاسل»).
 *
 * forceLogoutDelegatePerson (callable {orgId, compId, delegateId, reason?}):
 * the super admin signs a delegate out of every chain. The role is read from
 * users/{callerUid}.role (super admin only, decision 2026-12-12). The doc the
 * admin sees must exist; its phone AND national ID find every doc of the same
 * person by matching only (matchDelegatePersonDocs: same phone + national ID,
 * not deleted, minus staff and TAS-541 collisions), whatever their status, so
 * a person whose sign-in is refused (suspended, pending) is still signed out
 * everywhere (TAS-857 Grok note 1). When the doc has no usable national ID,
 * or the match does not return that doc, only that doc is stamped
 * (matched: false). Each doc gets requireReLogin:
 * true + forceLogoutAt (server time) through update(), so a doc deleted
 * meanwhile is skipped, never re-created. Safe to call again. The audit entry
 * in security_audit_logs has no phone and no national ID.
 *
 * clearReLoginFlags: delegateLoginV2 calls it right after the custom token
 * is made, on the person's docs that carry requireReLogin == true.
 *
 * Deploy by name only (tashil-dev first, production with the user's approval,
 * before the app release that calls it):
 *   functions:tashil-mobile-notifications:forceLogoutDelegatePerson
 */
import {getAuth} from "firebase-admin/auth";
import {FieldValue, Firestore, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {DelegateCandidate, validateLoginInput, extractNationalId, extractPhone} from "./delegate_login_logic";
import {PersonMatchDeps, matchDelegatePersonDocs} from "./delegate_person_match";
import {
  FORCE_LOGOUT_AUDIT_ACTION,
  canForceLogoutPerson,
  delegateDocPath,
  delegateIdOfPath,
  forceLogoutFields,
  forceLogoutTargets,
  parseForceLogoutInput,
  reLoginClearFields,
  reLoginClearPaths,
  writeEachIgnoringMissing,
} from "./force_logout_logic";

type Db = Firestore;

/** TAS-875: the real Firestore sentinels for forceLogoutFields. */
export const FIRESTORE_SENTINELS = {
  serverTimestamp: () => FieldValue.serverTimestamp(),
  deleteField: () => FieldValue.delete(),
};

const MESSAGES: Record<string, string> = {
  sign_in_required: "يجب تسجيل الدخول أولاً.",
  not_allowed: "الخروج الإجباري للمندوب من كل السلاسل للسوبر أدمن بس.",
  invalid_target: "بيانات المندوب ناقصة.",
  delegate_not_found: "المندوب مش موجود في الشركة دي.",
  unavailable: "تعذر تنفيذ الخروج الإجباري دلوقتي. حاول تاني.",
};

function fail(code: functions.https.FunctionsErrorCode, reason: string, extra: Record<string, unknown> = {}): never {
  throw new functions.https.HttpsError(code, MESSAGES[reason] ?? reason, {reason, ...extra});
}

export interface ForceLogoutResult {
  updated: number;
  skipped: number;
  matched: boolean;
  /**
   * Why only the admin's doc was stamped (matched false, Grok review 1):
   * `no_national_id` (no valid phone + national ID pair on that doc) or
   * `not_matched` (the match did not return that doc).
   */
  notMatchedReason?: "no_national_id" | "not_matched";
}

export interface ForceLogoutContext {
  auth?: {uid: string; token?: {firebase?: {sign_in_provider?: string}}} | null;
}

/**
 * TAS-857: signs out every other copy of the person of [target] (the doc at
 * [targetPath], already stamped by the caller). Match only
 * (matchDelegatePersonDocs), any status. A doc without a valid phone +
 * national ID pair has no other copies to find: nothing is written. Throws
 * on a failed lookup or write; the caller decides (best-effort there).
 */
export async function forceLogoutOtherCopies(
  target: Record<string, unknown>,
  targetPath: string,
  fields: Record<string, unknown>,
  deps: PersonMatchDeps = {db: getFirestore(), auth: getAuth()},
): Promise<{updated: number; skipped: number; matched: boolean}> {
  const login = validateLoginInput(extractPhone(target), extractNationalId(target));
  if (!login.ok) return {updated: 0, skipped: 0, matched: false};
  const match = await matchDelegatePersonDocs({phone: login.phone, nationalId: login.nationalId}, deps);
  const paths = Array.from(new Set(match.profiles
    .map((p) => p.path)
    .filter((p): p is string => !!p && p !== targetPath))).sort();
  const result = await writeEachIgnoringMissing(paths, (path) => deps.db.doc(path).update(fields));
  if (result.failed.length > 0) {
    throw new Error(`force logout write failed on ${result.failed.length} copies`);
  }
  return {updated: result.updated.length, skipped: result.skipped.length, matched: true};
}

/** The callable's body; deps are parameters so the unit tests use an in-memory Firestore. */
export async function handleForceLogoutDelegatePerson(
  data: unknown,
  ctx: ForceLogoutContext,
  deps: PersonMatchDeps = {db: getFirestore(), auth: getAuth()},
): Promise<ForceLogoutResult> {
  const auth = ctx.auth;
  if (!auth || !auth.uid || auth.token?.firebase?.sign_in_provider === "anonymous") {
    fail("unauthenticated", "sign_in_required");
  }
  const callerUid = auth.uid;
  const db = deps.db;

  const callerSnap = await db.collection("users").doc(callerUid).get();
  const caller = callerSnap.exists ? (callerSnap.data() || {}) : null;
  if (!canForceLogoutPerson(caller)) fail("permission-denied", "not_allowed");

  const input = parseForceLogoutInput(data);
  if (!input.ok) fail("invalid-argument", input.reason);

  const targetPath = delegateDocPath(input.orgId, input.compId, input.delegateId);
  const targetSnap = await db.doc(targetPath).get();
  if (!targetSnap.exists) fail("not-found", "delegate_not_found");
  const target = (targetSnap.data() || {}) as Record<string, unknown>;

  // Same phone + national ID rules as sign-in. A doc without a valid pair
  // is stamped alone (matched false).
  let profiles: DelegateCandidate[] | null = null;
  const login = validateLoginInput(extractPhone(target), extractNationalId(target));
  if (login.ok) {
    try {
      // Match only (TAS-857 Grok note 1): a refused sign-in (suspended,
      // pending, ID under review) still has copies with open sessions.
      const match = await matchDelegatePersonDocs({phone: login.phone, nationalId: login.nationalId}, deps);
      profiles = match.profiles;
    } catch (error) {
      // TAS-486: a failed lookup fails the call (the admin retries); it never
      // falls back to one doc silently. Code only, no phone / ID.
      console.error("forceLogoutDelegatePerson match failed", {
        delegateId: input.delegateId,
        code: String((error as {code?: unknown})?.code ?? ""),
      });
      fail("internal", "unavailable");
    }
  }
  const {paths, matched} = forceLogoutTargets(targetPath, profiles);

  // TAS-875: no code here, so an old forceLogoutCode (id_card_changed) is
  // deleted and the app shows this admin's reason.
  const fields = forceLogoutFields({reason: input.reason, by: callerUid}, FIRESTORE_SENTINELS);
  const result = await writeEachIgnoringMissing(paths, (path) => db.doc(path).update(fields));
  if (result.failed.length > 0) {
    console.error("forceLogoutDelegatePerson write failed", {
      delegateId: input.delegateId,
      failed: result.failed,
    });
    fail("internal", "unavailable", {updated: result.updated.length, skipped: result.skipped.length});
  }

  try {
    // Same collection and shape the app wrote, minus delegatePhone (TAS-807).
    await db.collection("security_audit_logs").add({
      actionType: FORCE_LOGOUT_AUDIT_ACTION,
      delegateUid: input.delegateId,
      delegateName: typeof target.fullName === "string" ? target.fullName : null,
      companyUID: input.compId,
      organizationUID: input.orgId,
      performedBy: callerUid,
      affectedCount: result.updated.length,
      skippedCount: result.skipped.length,
      matchedPerson: matched,
      reason: input.reason,
      timestamp: FieldValue.serverTimestamp(),
      status: "executed",
      source: "forceLogoutDelegatePerson",
    });
  } catch (error) {
    console.error("forceLogoutDelegatePerson audit write failed", {delegateId: input.delegateId});
  }

  console.log("forceLogoutDelegatePerson done", {
    delegateId: input.delegateId,
    updated: result.updated.length,
    skipped: result.skipped.length,
    matched,
  });
  return {
    updated: result.updated.length,
    skipped: result.skipped.length,
    matched,
    ...(matched ? {} : {notMatchedReason: login.ok ? "not_matched" as const : "no_national_id" as const}),
  };
}

export const forceLogoutDelegatePerson = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB"})
  .https.onCall(async (data, ctx) => {
    if (!ctx.app) console.warn("forceLogoutDelegatePerson: no App Check token (monitoring only)");
    return handleForceLogoutDelegatePerson(data, ctx as ForceLogoutContext);
  });

/**
 * TAS-807: after delegateLoginV2 made the custom token, clear the forced
 * sign-out flag on the person's docs that carry it (Grok note 1: only those;
 * a normal sign-in writes nothing). Best effort: never throws, so a failed
 * clear never fails the sign-in. update() so a doc deleted meanwhile stays
 * deleted. Logs the delegate id and path only (no phone, no national ID).
 */
export async function clearReLoginFlags(
  profiles: DelegateCandidate[],
  db: Db = getFirestore(),
): Promise<{cleared: number; skipped: number; failed: number}> {
  try {
    const paths = reLoginClearPaths(profiles);
    if (paths.length === 0) return {cleared: 0, skipped: 0, failed: 0};
    const fields = reLoginClearFields(FIRESTORE_SENTINELS);
    const result = await writeEachIgnoringMissing(paths, (path) => db.doc(path).update(fields));
    for (const path of result.skipped) {
      console.warn("delegateLoginV2 re-login clear skipped: link doc missing", {delegateId: delegateIdOfPath(path), path});
    }
    for (const path of result.failed) {
      console.error("delegateLoginV2 re-login clear failed", {delegateId: delegateIdOfPath(path), path});
    }
    return {cleared: result.updated.length, skipped: result.skipped.length, failed: result.failed.length};
  } catch (error) {
    console.error("delegateLoginV2 re-login clear failed");
    return {cleared: 0, skipped: 0, failed: profiles.length};
  }
}
