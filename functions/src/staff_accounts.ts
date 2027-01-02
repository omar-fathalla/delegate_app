import {getAuth, UserRecord} from "firebase-admin/auth";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {normalizePhone} from "./delegate_login_logic";
import {
  Caller, decideClaim, decideInviteRegistration, decideStaffCreate, isValidEmail,
  normalizeEmail, setupEmail, staffCreateEnabled, isSuperRole, adminCounterPath, scopeBlockReason,
  inviteScope, orphanRefusalReason, storedStaffRole, inviteWasClaimed, memberDocPaths, normalizedEmails,
  inviteLoginEmail,
} from "./staff_accounts_logic";
import {inviteChannel, inviteMobile, isPhoneInvite, PHONE_CODE_COLLECTION} from "./phone_invite_logic";
import {checkPhoneCode, inviteCodeKey, phoneTaken, recordVerifiedUid} from "./phone_invites";
import {claimBackedCaller, staffClaimsFor} from "./staff_claims";
import {takeStaffRate as takeRate} from "./staff_rate";

/**
 * Staff (admin) accounts only. Delegate login and delegate account creation
 * are not touched by this file.
 *
 * Flutter has no App Check yet, so createStaffUser / resendStaffSetupLink do
 * not enforce it (flagged in the plan). claimInvite (Angular) does.
 */
const opts = {timeoutSeconds: 30, memory: "256MB" as const};

function fail(code: functions.https.FunctionsErrorCode, reason: string): never {
  throw new functions.https.HttpsError(code, reason, {reason});
}

function wrap<T>(name: string, fn: (d: unknown, c: functions.https.CallableContext) => Promise<T>) {
  return async (data: unknown, ctx: functions.https.CallableContext): Promise<T> => {
    try {
      return await fn(data, ctx);
    } catch (e) {
      if (e instanceof functions.https.HttpsError) throw e;
      console.error(`${name} failed`, (e as {code?: string})?.code ?? "");
      throw new functions.https.HttpsError("internal", "unavailable", {reason: "unavailable"});
    }
  };
}

async function loadCaller(ctx: functions.https.CallableContext): Promise<Caller> {
  if (!ctx.auth || ctx.auth.token.firebase?.sign_in_provider === "anonymous") {
    fail("unauthenticated", "sign_in_required");
  }
  const snap = await getFirestore().collection("users").doc(ctx.auth.uid).get();
  if (!snap.exists) fail("permission-denied", "caller_not_staff");
  // TAS-23: role and scope from the token claims, not the users doc.
  return claimBackedCaller(snap.data(), ctx.auth.token) as unknown as Caller;
}

function requireEnabled(): void {
  if (!staffCreateEnabled(process.env)) fail("failed-precondition", "staff_create_disabled");
}


async function queueSetupEmail(email: string, displayName: string): Promise<void> {
  // Firebase reset links expire in about 1 hour (see plan §createStaffUser).
  const link = await getAuth().generatePasswordResetLink(email);
  await getFirestore().collection("mail").add({to: [email], message: setupEmail(displayName, link)});
}

export const createStaffUser = functions.region("us-central1").runWith(opts).https.onCall(
  wrap("createStaffUser", async (data, ctx) => {
    const caller = await loadCaller(ctx);
    requireEnabled();
    // Rate first: phone_taken / email_taken must not be an unmetered oracle.
    await takeRate(ctx.auth!.uid);
    const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
    const email = normalizeEmail(p.email);
    const phone = normalizePhone(typeof p.phoneNumber === "string" ? p.phoneNumber : "");
    const displayName = typeof p.displayName === "string" ? p.displayName.trim().slice(0, 120) : "";
    const target = {
      role: typeof p.role === "string" ? p.role.trim() : "",
      organizationUID: typeof p.organizationUID === "string" ? p.organizationUID.trim() : "",
      companyUID: typeof p.companyUID === "string" ? p.companyUID.trim() : "",
    };
    if (!isValidEmail(email)) fail("invalid-argument", "invalid_email");
    if (!/^\d{10,15}$/.test(phone)) fail("invalid-argument", "invalid_phone");
    if (!displayName) fail("invalid-argument", "invalid_name");
    const d = decideStaffCreate(caller, target);
    if (!d.ok) fail("permission-denied", d.reason);

    const db = getFirestore();
    if (target.organizationUID) {
      const org = await db.doc(`organizations/${target.organizationUID}`).get();
      if (!org.exists) fail("invalid-argument", "org_not_found");
    }
    if (target.companyUID) {
      const co = await db.doc(`organizations/${target.organizationUID}/companies/${target.companyUID}`).get();
      if (!co.exists) fail("invalid-argument", "company_not_found");
    }
    const taken = async (get: (q: FirebaseFirestore.Query) => Promise<FirebaseFirestore.QuerySnapshot>) => {
      const [byPhone, byEmail] = await Promise.all([
        get(db.collection("users").where("phoneNumber", "==", phone).limit(1)),
        get(db.collection("users").where("email", "==", email).limit(1)),
      ]);
      if (!byPhone.empty) fail("already-exists", "phone_taken");
      if (!byEmail.empty) fail("already-exists", "email_taken");
    };
    await taken((q) => q.get());

    let user: UserRecord;
    try {
      user = await getAuth().createUser({email, displayName, emailVerified: false, disabled: false});
    } catch (e) {
      if ((e as {code?: string}).code === "auth/email-already-exists") fail("already-exists", "email_taken");
      throw e;
    }
    const str = (v: unknown) => (typeof v === "string" ? v.trim() : "");
    const userDoc = {
      uid: user.uid,
      email,
      phoneNumber: phone,
      displayName,
      role: storedStaffRole(target.role),
      organizationUID: target.organizationUID,
      companyUID: target.companyUID,
      ...(str(p.companyName) ? {companyName: str(p.companyName).slice(0, 200)} : {}),
      ...(str(p.jobTitle) ? {jobTitle: str(p.jobTitle).slice(0, 120)} : {}),
      isActive: true,
      createdAt: FieldValue.serverTimestamp(),
      createdBy: ctx.auth!.uid,
    };
    try {
      // TAS-23: the staff callables read the role and scope from claims, so the
      // new account gets them now (Admin SDK only), before its profile exists.
      const claims = staffClaimsFor(target.role, target.organizationUID, target.companyUID);
      if (claims) await getAuth().setCustomUserClaims(user.uid, {...claims});
      // Uniqueness re-checked inside the transaction; create() never overwrites.
      // TAS-471: an organization / company admin adds one to that scope's
      // `admins` counter in the same transaction (cleanupUserData removes it
      // on delete). A scope document that is gone is left alone.
      // TAS-471 (review): the organization / company is re-read inside the
      // transaction, and an account is never created in one being deleted
      // (status "deleting"): the deletion sweep may already have passed its
      // users. The catch below removes the new Auth account.
      const counterPath = adminCounterPath(target);
      const scopePaths = [
        target.organizationUID ? `organizations/${target.organizationUID}` : "",
        target.companyUID ? `organizations/${target.organizationUID}/companies/${target.companyUID}` : "",
      ].filter(Boolean);
      await db.runTransaction(async (tx) => {
        await taken((q) => tx.get(q));
        const snaps = [];
        for (const path of scopePaths) {
          const snap = await tx.get(db.doc(path));
          snaps.push({exists: snap.exists, status: snap.get("status")});
        }
        const blocked = scopeBlockReason(snaps);
        if (blocked) fail("failed-precondition", blocked);
        const scope = counterPath ? await tx.get(db.doc(counterPath)) : null;
        tx.create(db.collection("users").doc(user.uid), userDoc);
        if (scope?.exists) {
          tx.update(scope.ref, {admins: FieldValue.increment(1),
            updatedAt: FieldValue.serverTimestamp()});
        }
      });
    } catch (e) {
      // No orphaned Auth user when the profile write fails.
      await getAuth().deleteUser(user.uid).catch(() => undefined);
      throw e;
    }
    await queueSetupEmail(email, displayName);
    return {uid: user.uid};
  }));

export const resendStaffSetupLink = functions.region("us-central1").runWith(opts).https.onCall(
  wrap("resendStaffSetupLink", async (data, ctx) => {
    const caller = await loadCaller(ctx);
    requireEnabled();
    await takeRate(ctx.auth!.uid);
    const uid = data && typeof data === "object" ? (data as Record<string, unknown>).uid : undefined;
    if (typeof uid !== "string" || !uid) fail("invalid-argument", "invalid_uid");
    const snap = await getFirestore().collection("users").doc(uid).get();
    // Only a global caller learns that a uid does not exist; everyone else
    // gets the same out_of_scope answer for missing and foreign accounts.
    if (!snap.exists) {
      if (isSuperRole(caller.role) && caller.isActive !== false) fail("not-found", "not_found");
      fail("permission-denied", "out_of_scope");
    }
    const t = snap.data() as Record<string, unknown>;
    const d = decideStaffCreate(caller, {
      role: String(t.role ?? ""),
      organizationUID: String(t.organizationUID ?? ""),
      companyUID: String(t.companyUID ?? ""),
    });
    if (!d.ok) fail("permission-denied", d.reason);
    const email = normalizeEmail(t.email);
    if (!isValidEmail(email)) fail("failed-precondition", "no_email");
    await queueSetupEmail(email, String(t.displayName ?? ""));
    return {queued: true};
  }));

export const claimInvite = functions.region("us-central1")
  .runWith({...opts, enforceAppCheck: true})
  .https.onCall(wrap("claimInvite", async (data, ctx) => {
    if (!ctx.auth) fail("unauthenticated", "sign_in_required");
    const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
    const inviteId = typeof p.inviteId === "string" ? p.inviteId : "";
    const displayName = typeof p.displayName === "string" ? p.displayName.trim().slice(0, 120) : "";
    if (!inviteId || !displayName) fail("invalid-argument", "invalid_input");
    const uid = ctx.auth.uid;
    await takeRate(`claim_${uid}`);
    // TAS-686: the ID token of an account registerInvitedAdmin just replaced
    // stays valid for up to an hour. Claiming for that deleted uid would close
    // the invite on an account that no longer exists, so it is refused and the
    // page signs in again.
    try {
      await getAuth().getUser(uid);
    } catch (e) {
      if ((e as {code?: string})?.code === "auth/user-not-found") fail("unauthenticated", "account_gone");
      throw e;
    }
    const email = normalizeEmail(ctx.auth.token.email);
    const db = getFirestore();
    const ts = FieldValue.serverTimestamp();
    const result = await db.runTransaction(async (tx) => {
      const ref = db.collection("invites").doc(inviteId);
      const s = await tx.get(ref);
      const inv = s.data() as Record<string, unknown> | undefined;
      // Safe retry: the same caller re-claiming an invite it already claimed
      // gets the original result and nothing is written again.
      if (inv && inv.status === "claimed" && inv.claimedByUid === uid) {
        const co0 = typeof inv.companyId === "string" ? inv.companyId : "";
        return {
          inviteId, status: "claimed", roleToAssign: inv.roleToAssign,
          organizationId: String(inv.organizationId ?? ""), companyId: co0 || null,
          isFirstAdmin: inv.isFirstAdmin === true,
        };
      }
      const exp = inv?.expiresAt as {toMillis?: () => number} | undefined;
      const d = decideClaim(inv, {email, emailVerified: ctx.auth!.token.email_verified === true},
        Date.now(), typeof exp?.toMillis === "function" ? exp.toMillis() : null, inviteId);
      if (!d.ok) fail("failed-precondition", d.reason);
      const i = inv as Record<string, unknown>;
      // TAS-1192: an invite with a channel signs in to the app by phone, so its
      // number must be free; a WhatsApp / SMS one also needs the account that
      // registerInvitedAdmin made after the code (not one made in a browser).
      const channel = inviteChannel(i);
      const byPhone = isPhoneInvite(i);
      if (byPhone) {
        const proof = await tx.get(db.collection(PHONE_CODE_COLLECTION).doc(inviteCodeKey(inviteId)));
        if (proof.get("verifiedUid") !== uid) fail("failed-precondition", "code_required");
      }
      if (channel && await phoneTaken(inviteMobile(i), uid, tx)) fail("failed-precondition", "phone_taken");
      const org = String(i.organizationId);
      const co = typeof i.companyId === "string" ? i.companyId : "";
      const isOrg = i.roleToAssign === "org-admin";
      const orgRef = db.doc(`organizations/${org}`);
      const scopeRef = isOrg ? orgRef : db.doc(`organizations/${org}/companies/${co}`);
      // TAS-511: the organization is checked for a company invite too:
      // deleteOrganization marks only the organization "deleting" and removes
      // its companies first. All reads happen before the writes.
      const orgSnap = await tx.get(orgRef);
      const scope = isOrg ? orgSnap : await tx.get(scopeRef);
      const blocked = scopeBlockReason([
        {exists: orgSnap.exists, status: orgSnap.get("status")},
        ...(isOrg ? [] : [{exists: scope.exists, status: scope.get("status")}]),
      ]);
      if (blocked) fail("failed-precondition", blocked);
      const existing = await tx.get(db.collection("users").doc(uid));
      if (existing.exists && existing.data()?.role) fail("failed-precondition", "account_has_role");
      tx.set(scopeRef.collection("members").doc(uid), {
        role: i.roleToAssign, status: "active", displayName, createdAt: ts, invitedBy: i.invitedByUid ?? null,
      });
      tx.set(db.collection("users").doc(uid), {
        uid, email, displayName,
        phoneNumber: channel ? inviteMobile(i) : typeof i.phoneNumber === "string" ? i.phoneNumber : null,
        ...(byPhone ? {phoneLogin: true, phoneVerifiedAt: ts, messageChannel: channel} : {}),
        role: isOrg ? "organization-admin" : "company-admin",
        emailVerified: true,
        organizationUID: org,
        organizationName: i.organizationName ?? "",
        ...(isOrg ? {} : {companyUID: co, companyName: i.companyName ?? ""}),
        status: "Approved", createdAt: ts, updatedAt: ts,
      });
      tx.update(scopeRef, {admins: FieldValue.increment(1), updatedAt: ts});
      tx.update(ref, {status: "claimed", claimedAt: ts, claimedByUid: uid, claimedByEmail: email, updatedAt: ts});
      return {
        inviteId, status: "claimed", roleToAssign: i.roleToAssign, organizationId: org,
        companyId: co || null, isFirstAdmin: i.isFirstAdmin === true,
      };
    });
    // TAS-68: the claim proved the email; record it, and give the admin the
    // role claims the approval callables read (TAS-23). Best effort: the
    // Firestore claim above is the source of truth.
    try {
      const user = await getAuth().getUser(uid);
      const isOrgAdmin = result.roleToAssign === "org-admin";
      await getAuth().setCustomUserClaims(uid, {
        ...(user.customClaims || {}),
        role: isOrgAdmin ? "organization-admin" : "company-admin",
        orgId: result.organizationId,
        ...(isOrgAdmin || !result.companyId ? {} : {companyId: result.companyId}),
      });
      if (!user.emailVerified) await getAuth().updateUser(uid, {emailVerified: true});
    } catch (error) {
      console.warn("claimInvite auth update skipped", {uid});
    }
    return result;
  }));

/**
 * TAS-686: signs that an Auth account with no claims and no users/{uid} is
 * still a real admin of the old web flow, so registerInvitedAdmin never
 * replaces it: a claimed invite for its email or uid, a members doc for its
 * uid in the scope of any invite of its email (and of this invite), or a
 * users doc under another id with its email. Reads only.
 */
async function accountLinks(
  uid: string, rawEmail: unknown,
  scope: {organizationId: string; companyId: string | null},
): Promise<{hasMembership: boolean; emailHasProfile: boolean}> {
  const db = getFirestore();
  const emails = normalizedEmails(rawEmail);
  const [byEmail, byUid, profiles] = await Promise.all([
    db.collection("invites").where("email", "in", emails).limit(50).get(),
    db.collection("invites").where("claimedByUid", "==", uid).limit(1).get(),
    db.collection("users").where("email", "in", emails).limit(1).get(),
  ]);
  let hasMembership = !byUid.empty || byEmail.docs.some((x) => inviteWasClaimed(x.data()));
  if (!hasMembership) {
    const paths = new Set<string>();
    const add = (o: unknown, c: unknown) => memberDocPaths(o, c, uid).forEach((x) => paths.add(x));
    // TAS-693: the invite being registered too (the web check has no invite yet).
    add(scope.organizationId, scope.companyId);
    byEmail.docs.forEach((x) => add(x.get("organizationId"), x.get("companyId")));
    const snaps = await db.getAll(...Array.from(paths).map((x) => db.doc(x)));
    hasMembership = snaps.some((x) => x.exists);
  }
  return {hasMembership, emailHasProfile: !profiles.empty};
}

/**
 * TAS-17: the invite page (finish-signup) used to create the admin's Auth
 * account in the browser (createUserWithEmailAndPassword), which keeps
 * Identity Platform sign-up open for anyone with the API key. This callable
 * creates it with the Admin SDK instead, only for a pending, unexpired
 * invite and only for the invite's own email. The browser then signs in
 * with the password and calls claimInvite as before. No sign-in needed;
 * App Check is enforced and each invite id is rate limited.
 * Returns {created: true} for a new account, {created: false} when the
 * email already has an account (the page then signs in with it). An orphan
 * account (no role, no profile) is replaced by a new one (TAS-686).
 * TAS-1192: a WhatsApp / SMS invite also needs `code` (requestInviteCode) and
 * returns loginEmail, the internal email the page signs in with.
 */
export const registerInvitedAdmin = functions.region("us-central1")
  .runWith({...opts, enforceAppCheck: true})
  .https.onCall(wrap("registerInvitedAdmin", async (data) => {
    const p = (data && typeof data === "object" ? data : {}) as Record<string, unknown>;
    const inviteId = typeof p.inviteId === "string" ? p.inviteId.trim() : "";
    const displayName = typeof p.displayName === "string" ? p.displayName.trim().slice(0, 120) : "";
    if (!inviteId || inviteId.length > 200 || inviteId.includes("/")) fail("invalid-argument", "invalid_input");
    const snap = await getFirestore().collection("invites").doc(inviteId).get();
    if (!snap.exists) fail("failed-precondition", "invite_not_found");
    // Rate limit only real invites, so random ids cost no writes.
    await takeRate(`register_${inviteId}`);
    const inv = snap.data() as Record<string, unknown>;
    const exp = inv?.expiresAt as {toMillis?: () => number} | undefined;
    const d = decideInviteRegistration(inv, p.password, Date.now(),
      typeof exp?.toMillis === "function" ? exp.toMillis() : null);
    if (!d.ok) fail(d.reason === "weak_password" ? "invalid-argument" : "failed-precondition", d.reason);
    // TAS-1192: a WhatsApp / SMS invite has no email: the account gets the
    // internal one, sent back so the page can sign in with it.
    const email = inviteLoginEmail(inv, inviteId);
    const byPhone = isPhoneInvite(inv);
    const login = byPhone ? {loginEmail: email} : {};
    // TAS-511 (review): no Auth account for an invite whose organization /
    // company is gone or being deleted; claimInvite would refuse it and leave
    // the account without a profile. claimInvite re-checks in its transaction.
    // TAS-515: decideInviteRegistration already refused ids that are not
    // usable document ids, so the scope is always checked here.
    const scope = inviteScope(inv);
    if (!scope) fail("failed-precondition", "invite_invalid");
    const paths = [`organizations/${scope.organizationId}`,
      ...(scope.companyId ? [`organizations/${scope.organizationId}/companies/${scope.companyId}`] : [])];
    const snaps = await Promise.all(paths.map((path) => getFirestore().doc(path).get()));
    const blocked = scopeBlockReason(snaps.map((x) => ({exists: x.exists, status: x.get("status")})));
    if (blocked) fail("failed-precondition", blocked);
    if (inviteChannel(inv) && await phoneTaken(inviteMobile(inv))) fail("failed-precondition", "phone_taken");
    if (byPhone) {
      const verdict = await checkPhoneCode(inviteCodeKey(inviteId), inviteMobile(inv), p.code, false);
      if (verdict !== "ok") fail("failed-precondition", verdict);
    }
    const create = async () => {
      const user = await getAuth().createUser({
        email, password: p.password as string,
        ...(displayName ? {displayName} : {}),
      });
      if (byPhone) await recordVerifiedUid(inviteId, user.uid);
    };
    try {
      await create();
      return {created: true, ...login};
    } catch (e) {
      const code = (e as {code?: string})?.code ?? "";
      if (code === "auth/email-already-exists") {
        // TAS-686: an account the old browser sign-up created whose claim then
        // failed has no role and no profile. It is deleted and created again
        // with the typed password: a new uid, so a session someone opened on
        // the old account (sign-up is still open on prod) never gets the
        // admin claims claimInvite sets. Any other account is left as it is.
        const existing = await getAuth().getUserByEmail(email);
        const profile = await getFirestore().collection("users").doc(existing.uid).get();
        const links = await accountLinks(existing.uid, byPhone ? email : inv.email, scope);
        const reason = orphanRefusalReason({
          customClaims: existing.customClaims ?? null,
          providerIds: existing.providerData.map((x) => x.providerId),
          disabled: existing.disabled,
          hasProfile: profile.exists,
          ...links,
        });
        if (reason === null) {
          // Two calls at once: the second may find the account already gone,
          // or already made again by the first. Neither is an error.
          try {
            await getAuth().deleteUser(existing.uid);
          } catch (d) {
            if ((d as {code?: string})?.code !== "auth/user-not-found") throw d;
          }
          try {
            await create();
          } catch (c) {
            if ((c as {code?: string})?.code === "auth/email-already-exists") {
              // TAS-691: another call made the account again first (oldUid is
              // the deleted orphan, not the new account); no email in the log.
              console.info("registerInvitedAdmin: orphan replaced by a concurrent call",
                {inviteId, oldUid: existing.uid, reason: "concurrent"});
              return {created: false, ...login};
            }
            throw c;
          }
          console.info("registerInvitedAdmin: orphan account replaced", {inviteId, oldUid: existing.uid});
          return {created: true, replaced: true, ...login};
        }
        // TAS-691: support can tell why the page's sign-in then fails.
        console.info("registerInvitedAdmin: existing account kept", {inviteId, uid: existing.uid, reason});
        return {created: false, ...login};
      }
      if (code === "auth/invalid-password") fail("invalid-argument", "weak_password");
      throw e;
    }
  }));
