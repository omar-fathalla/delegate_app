/**
 * syncStaffClaimsOnUserWrite (TAS-23): keeps the staff role claims
 * (role, orgId, organizationId, companyId) in line with users/{uid} when its
 * role or organization/company changes, so the claim-reading callables follow
 * a promotion, demotion, move or removal without a manual script.
 *
 * Trust model: users/{uid} is never proof of a role on its own.
 *   - Only role/scope changes are looked at (scopeOf before != after); any
 *     other edit of the doc does nothing.
 *   - Removing or narrowing is always applied: the doc was deleted, or its
 *     role is no longer staff -> the staff claim keys are removed.
 *   - Granting or changing a claim needs a server-side membership that says
 *     the same thing: organizations/{org}/members/{uid} (org admin, marketing)
 *     or organizations/{org}/companies/{co}/members/{uid} (company roles).
 *     Those docs are written by claimInvite / createAdminUser (Admin SDK), or
 *     by the super admin / the chain's own org admin under the rules. When
 *     nothing confirms the new role or scope, a staff claim the account held
 *     is removed (fail closed) and nothing is granted.
 *   - Global roles (accountant) are never granted here; super-admin and
 *     technical_support claims are never touched (admin web flows own them).
 *   - Delegate claims (delegateLoginV2) are never touched.
 *   - Other claim keys (mfaGraceUntil, impersonation...) are kept.
 * The claims reach the user's ID token on its next refresh (<= 1 hour) or
 * sign-in. Writes only Auth, never Firestore, so it cannot loop.
 *
 * When a staff users doc is deleted, the Auth account left behind is deleted
 * too (deleteLeftoverStaffAuth), so the email can be used for a new admin.
 *
 * Deploy: functions:tashil-mobile-notifications:syncStaffClaimsOnUserWrite
 * Production: only after the users rules from dev (self-update cannot change
 * role/organizationUID/companyUID) are live, and after the backfill.
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {Auth, getAuth, UserRecord} from "firebase-admin/auth";
import {Firestore, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {
  Data,
  KeepAuthReason,
  currentStaffClaims,
  keepStaffAuthReason,
  membershipConfirms,
  membershipPaths,
  mergeStaffClaims,
  planStaffClaimSync,
  stripStaffClaims,
} from "./staff_claims_sync_logic";
import {normalizedEmails} from "./staff_accounts_logic";

if (getApps().length === 0) initializeApp();

export type SyncResult = "noop" | "granted" | "revoked" | "unverified";

/** Applies one users/{uid} write to the Auth claims. Returns what it did. */
export async function applyStaffClaimSync(
  db: Firestore,
  auth: Auth,
  uid: string,
  before: Data,
  after: Data,
): Promise<{result: SyncResult; reason: string}> {
  let user: UserRecord;
  try {
    user = await auth.getUser(uid);
  } catch (e) {
    if ((e as {code?: string}).code === "auth/user-not-found") return {result: "noop", reason: "no Auth user"};
    throw e;
  }
  const claims = user.customClaims || {};
  const plan = planStaffClaimSync(before, after, claims);
  if (plan.action === "noop") return {result: "noop", reason: plan.reason};
  if (plan.action === "revoke") {
    await auth.setCustomUserClaims(uid, stripStaffClaims(claims));
    return {result: "revoked", reason: plan.reason};
  }
  const paths = membershipPaths(uid, plan.want);
  const members = await Promise.all(paths.map(async (p) => {
    const s = await db.doc(p).get();
    return s.exists ? s.data() : null;
  }));
  if (members.some((m) => membershipConfirms(m, plan.want))) {
    // Re-read so a claim written meanwhile (e.g. by claimInvite) is merged, not lost.
    const fresh = (await auth.getUser(uid)).customClaims || {};
    await auth.setCustomUserClaims(uid, mergeStaffClaims(fresh, plan.want));
    return {result: "granted", reason: `membership ${paths.join(" or ")}`};
  }
  if (currentStaffClaims(claims)) {
    await auth.setCustomUserClaims(uid, stripStaffClaims(claims));
    return {result: "revoked", reason: "new role/scope not confirmed by a membership"};
  }
  return {result: "unverified", reason: "new role/scope not confirmed by a membership"};
}

/**
 * Deletes the Auth account of a staff users doc that was just deleted. The
 * app deletes users/{uid} only; the web's deleteUser removes both, so here
 * the account may already be gone. Every sign of a live or non-staff account
 * keeps it (keepStaffAuthReason).
 */
export async function deleteLeftoverStaffAuth(
  db: Firestore,
  auth: Auth,
  uid: string,
  deletedDoc: Data,
): Promise<{deleted: boolean; reason: KeepAuthReason | "no_auth_user" | ""}> {
  try {
    const user = await auth.getUser(uid);
    const emails = normalizedEmails(user.email);
    const [profile, sameEmail] = await Promise.all([
      db.collection("users").doc(uid).get(),
      emails.length ? db.collection("users").where("email", "in", emails).limit(1).get() : null,
    ]);
    const keep = keepStaffAuthReason({
      deletedDoc,
      claims: user.customClaims,
      providerIds: user.providerData.map((p) => p.providerId),
      phoneNumber: user.phoneNumber,
      profileExists: profile.exists,
      emailHasProfile: Boolean(sameEmail && !sameEmail.empty),
    });
    if (keep) return {deleted: false, reason: keep};
    await auth.deleteUser(uid);
    return {deleted: true, reason: ""};
  } catch (e) {
    if ((e as {code?: string}).code === "auth/user-not-found") return {deleted: false, reason: "no_auth_user"};
    throw e;
  }
}

export const syncStaffClaimsOnUserWrite = functions
  .region("us-central1")
  .runWith({memory: "256MB", timeoutSeconds: 60})
  .firestore.document("users/{uid}")
  .onWrite(async (change, ctx) => {
    const uid = String(ctx.params.uid);
    const before = change.before.exists ? change.before.data() : null;
    const after = change.after.exists ? change.after.data() : null;
    try {
      const r = await applyStaffClaimSync(getFirestore(), getAuth(), uid, before, after);
      if (r.result !== "noop") {
        functions.logger.info("staff claims sync", {event: "staff_claims_sync", uid, ...r});
      }
    } catch (e) {
      functions.logger.error("staff claims sync failed", {event: "staff_claims_sync_error", uid,
        code: (e as {code?: string})?.code ?? ""});
    }
    if (!before || after) return;
    // After the claims, so a failed delete still leaves no staff claim behind.
    try {
      const r = await deleteLeftoverStaffAuth(getFirestore(), getAuth(), uid, before);
      if (r.deleted || !["not_staff", "no_auth_user"].includes(r.reason)) {
        functions.logger.info("staff auth cleanup", {event: "staff_auth_cleanup", uid, ...r});
      }
    } catch (e) {
      functions.logger.error("staff auth cleanup failed", {event: "staff_auth_cleanup_error", uid,
        code: (e as {code?: string})?.code ?? ""});
    }
  });
