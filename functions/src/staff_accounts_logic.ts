/**
 * Pure helpers for createStaffUser / resendStaffSetupLink / claimInvite.
 *
 * Staff (admin) accounts only. Delegates keep phone + national ID login
 * through delegateLoginV2; nothing here creates or changes delegates.
 */
import {isStaffRole, normalizeRoleKey} from "./staff_phone_lookup_logic";
import {canonicalStaffRole} from "./staff_claims_sync_logic";
import {inviteMobile, isPhoneInvite, isPhoneLoginEmail, phoneLoginEmail} from "./phone_invite_logic";

const SUPER = new Set(["super_admin", "superadmin"]);
const ORG_ADMIN = new Set(["organization_admin", "organizationadmin", "org_admin"]);
const TECH = new Set(["technical_support", "technicalsupport", "tech_support", "techsupport"]);
const COMPANY_ADMIN = new Set(["company_admin", "companyadmin", "admin"]);
const COMPANY_FIELD_MANAGER = new Set([
  "supervisor", "company_supervisor", "hr", "company_hr", "human_resources",
]);
// Matches firestore.rules companyCanGrant: a company admin may grant only
// supervisor/HR staff roles; supervisor/HR may grant field roles only, and
// field roles are never created here (delegate flow), so they get nothing.
const COMPANY_ADMIN_GRANTS = COMPANY_FIELD_MANAGER;
const FIELD = new Set(["delegate", "promoter", ""]);

export interface Caller {
  role: unknown;
  organizationUID?: unknown;
  companyUID?: unknown;
  isActive?: unknown;
}

export interface StaffTarget {
  role: string;
  organizationUID: string;
  companyUID: string;
}

export type Decision = {ok: true} | {ok: false; reason: string};

export function isSuperRole(role: unknown): boolean {
  return SUPER.has(normalizeRoleKey(role));
}

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/**
 * TAS-515: an id usable as one Firestore document id: a non-empty string,
 * exactly as stored (no surrounding spaces), without "/". Invite ids that fail
 * this would point claimInvite at another path (or crash it).
 */
function docId(v: unknown): string {
  return typeof v === "string" && v !== "" && v === v.trim() && !v.includes("/") ? v : "";
}

/** TAS-515: the organization / company an invite grants, or null when they are not usable ids. */
export function inviteScope(invite: {roleToAssign?: unknown; organizationId?: unknown; companyId?: unknown} | undefined):
    {organizationId: string; companyId: string | null} | null {
  if (!invite) return null;
  const org = docId(invite.organizationId);
  if (!org) return null;
  if (invite.roleToAssign !== "company-admin") return {organizationId: org, companyId: null};
  const co = docId(invite.companyId);
  return co ? {organizationId: org, companyId: co} : null;
}

/**
 * TAS-471: the document whose `admins` counter a new staff account adds to:
 * organizations/{o} for an organization admin, organizations/{o}/companies/{c}
 * for a company admin, null for any other role. Same role lists the web's
 * cleanupUserData decrements with (tashil-web functions/src/admin-counter-logic.ts).
 */
export function adminCounterPath(target: StaffTarget): string | null {
  const t = normalizeRoleKey(target.role);
  const org = str(target.organizationUID);
  if (!org || org.includes("/")) return null;
  if (ORG_ADMIN.has(t)) return `organizations/${org}`;
  const co = str(target.companyUID);
  if (COMPANY_ADMIN.has(t) && co && !co.includes("/")) return `organizations/${org}/companies/${co}`;
  return null;
}

/**
 * TAS-511: why an organization / company may not get a new staff account, or
 * null when it may. Pass the organization first, then the company (if any).
 * A missing document is scope_not_found; one being deleted (status
 * "deleting", written by deleteOrganization / deleteCompany before any data
 * is removed) is scope_deleting.
 */
export function scopeBlockReason(
  snaps: ReadonlyArray<{exists: boolean; status?: unknown}>,
): "scope_not_found" | "scope_deleting" | null {
  for (const s of snaps) {
    if (!s.exists) return "scope_not_found";
    if (s.status === "deleting") return "scope_deleting";
  }
  return null;
}

/** Who may create (or resend a setup link for) which staff role. */
export function decideStaffCreate(caller: Caller | null, target: StaffTarget): Decision {
  if (!caller) return {ok: false, reason: "caller_not_staff"};
  if (caller.isActive === false) return {ok: false, reason: "caller_inactive"};
  const c = normalizeRoleKey(caller.role);
  const t = normalizeRoleKey(target.role);
  if (FIELD.has(t) || !isStaffRole(target.role)) return {ok: false, reason: "not_staff_role"};
  if (SUPER.has(t)) return {ok: false, reason: "super_admin_not_creatable"};
  if (COMPANY_ADMIN.has(t) && (!target.organizationUID || !target.companyUID)) {
    return {ok: false, reason: "company_required"};
  }
  if (SUPER.has(c)) return {ok: true};
  const co = str(caller.organizationUID);
  const cc = str(caller.companyUID);
  if (!co || target.organizationUID !== co) return {ok: false, reason: "out_of_scope"};
  if (TECH.has(t) || ORG_ADMIN.has(t)) return {ok: false, reason: "role_not_allowed"};
  if (ORG_ADMIN.has(c)) return {ok: true};
  if (COMPANY_FIELD_MANAGER.has(c)) return {ok: false, reason: "role_not_allowed"};
  if (COMPANY_ADMIN.has(c)) {
    if (!cc || target.companyUID !== cc) return {ok: false, reason: "out_of_scope"};
    if (!COMPANY_ADMIN_GRANTS.has(t)) return {ok: false, reason: "role_not_allowed"};
    return {ok: true};
  }
  return {ok: false, reason: "caller_not_allowed"};
}

export function normalizeEmail(raw: unknown): string {
  return str(raw).toLowerCase();
}

export function isValidEmail(email: string): boolean {
  // TAS-1192: the internal login email of a phone-only account is no mailbox.
  return /^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(email) && email.length <= 254 && !isPhoneLoginEmail(email);
}

export const SETUP_RATE_MAX = 5;
export const SETUP_RATE_WINDOW_MS = 60 * 60 * 1000;

/** Sliding counter per caller; returns the next state or null when over the limit. */
export function nextRate(
  prev: {count?: unknown; windowStart?: unknown} | undefined,
  now: number,
): {count: number; windowStart: number} | null {
  const ws = typeof prev?.windowStart === "number" ? prev.windowStart : 0;
  const count = typeof prev?.count === "number" ? prev.count : 0;
  if (now - ws >= SETUP_RATE_WINDOW_MS) return {count: 1, windowStart: now};
  if (count >= SETUP_RATE_MAX) return null;
  return {count: count + 1, windowStart: ws};
}

export interface InviteData {
  email?: unknown;
  roleToAssign?: unknown;
  organizationId?: unknown;
  companyId?: unknown;
  companyName?: unknown;
  status?: unknown;
  expiresAt?: unknown;
  claimedBy?: unknown;
  claimedByUid?: unknown;
  claimedAt?: unknown;
  /** TAS-1192: email | sms | whatsapp; missing on older invites (email). */
  channel?: unknown;
  phoneNumber?: unknown;
}

/**
 * TAS-1192: the Auth email an invite's account signs in with. A WhatsApp / SMS
 * invite gets the internal one made from its id, whatever its email field says.
 */
export function inviteLoginEmail(invite: InviteData | undefined, inviteId: string): string {
  return isPhoneInvite(invite) ? phoneLoginEmail(inviteId) : normalizeEmail(invite?.email);
}

/**
 * TAS-1192: extra checks for an invite that carries a channel (null = fine).
 * Phone-only accounts exist for a company admin only, and a channel invite
 * always has a mobile, because that is what the app signs in with.
 */
export function inviteChannelProblem(invite: InviteData): string | null {
  if (invite.channel === undefined || invite.channel === null) return null;
  if (invite.channel !== "email" && !isPhoneInvite(invite)) return "invite_invalid";
  if (isPhoneInvite(invite) && invite.roleToAssign !== "company-admin") return "role_not_allowed";
  return inviteMobile(invite) ? null : "invalid_phone";
}

/** Server-side kill switch: createStaffUser/resendStaffSetupLink stay off
 * until the #204 rules are live (mail read lock + users write lock). Set
 * STAFF_CREATE_ENABLED=true in functions/.env.<project> to enable. */
export function staffCreateEnabled(env: Record<string, string | undefined>): boolean {
  return env.STAFF_CREATE_ENABLED === "true";
}

/** claimInvite checks (E1/H3): never claimed, pending, unexpired, email match, roleToAssign only. */
export function decideClaim(
  invite: InviteData | undefined,
  user: {email: string; emailVerified: boolean},
  nowMs: number,
  expiresAtMs: number | null,
  inviteId = "",
): Decision {
  if (!invite) return {ok: false, reason: "invite_not_found"};
  // TAS-68 (option A): the invite link only reaches the invited mailbox, and
  // the signed-in email must equal the invite's email, so holding the link
  // proves the email. finish-signup creates the account with a password, so
  // the email is never verified at claim time. user.emailVerified is kept in
  // the signature for callers but no longer blocks the claim.
  void user.emailVerified;
  if (invite.claimedBy || invite.claimedByUid || invite.claimedAt) {
    return {ok: false, reason: "invite_already_claimed"};
  }
  if (invite.status !== "pending") return {ok: false, reason: "invite_not_pending"};
  if (expiresAtMs === null || expiresAtMs <= nowMs) return {ok: false, reason: "invite_expired"};
  if (inviteLoginEmail(invite, inviteId) !== normalizeEmail(user.email) || !user.email) {
    return {ok: false, reason: "email_mismatch"};
  }
  const role = invite.roleToAssign;
  if (role !== "org-admin" && role !== "company-admin") return {ok: false, reason: "role_not_allowed"};
  if (!inviteScope(invite)) return {ok: false, reason: "invite_invalid"};
  const channelProblem = inviteChannelProblem(invite);
  if (channelProblem) return {ok: false, reason: channelProblem};
  return {ok: true};
}

export const INVITE_PASSWORD_MIN = 8;
export const INVITE_PASSWORD_MAX = 128;

/**
 * TAS-17: registerInvitedAdmin creates the invited admin's Auth account on
 * the server, so Identity Platform sign-up (disabledUserSignup) can be
 * closed for browsers. Same invite checks as decideClaim, minus the email
 * match: the account is created for the invite's own email and nothing
 * else. An existing account is never touched, except an orphan left by a
 * failed claim, which is replaced (TAS-686, isOrphanInviteAccount).
 */
export function decideInviteRegistration(
  invite: InviteData | undefined,
  password: unknown,
  nowMs: number,
  expiresAtMs: number | null,
): Decision {
  if (typeof password !== "string" || password.length < INVITE_PASSWORD_MIN ||
      password.length > INVITE_PASSWORD_MAX) {
    return {ok: false, reason: "weak_password"};
  }
  if (!invite) return {ok: false, reason: "invite_not_found"};
  if (invite.claimedBy || invite.claimedByUid || invite.claimedAt) {
    return {ok: false, reason: "invite_already_claimed"};
  }
  if (invite.status !== "pending") return {ok: false, reason: "invite_not_pending"};
  if (expiresAtMs === null || expiresAtMs <= nowMs) return {ok: false, reason: "invite_expired"};
  if (!isPhoneInvite(invite) && !isValidEmail(normalizeEmail(invite.email))) {
    return {ok: false, reason: "invite_invalid"};
  }
  const role = invite.roleToAssign;
  if (role !== "org-admin" && role !== "company-admin") return {ok: false, reason: "role_not_allowed"};
  if (!inviteScope(invite)) return {ok: false, reason: "invite_invalid"};
  const channelProblem = inviteChannelProblem(invite);
  if (channelProblem) return {ok: false, reason: channelProblem};
  return {ok: true};
}

/**
 * TAS-686: an Auth account left behind by a failed invite claim: it has
 * only a password sign-in (the old browser sign-up), no role claims and no users/{uid}
 * profile, and is not disabled. registerInvitedAdmin replaces such an
 * account (delete, then create with a new uid) for a valid pending invite of
 * the same email, so the invitee can finish instead of being stuck on "email already
 * registered". Any account with a role, a profile, another provider (phone,
 * Google) or disabled is never touched.
 * Prod (12-05) also has working admins from the old web flow with no claims
 * and no users/{uid}: their invite was claimed and they have a members doc,
 * or a users doc under another id carries their email. Any such sign of a
 * real account (hasMembership, emailHasProfile) means it is not an orphan.
 */
export type OrphanAccountInput = {
  customClaims?: Record<string, unknown> | null;
  providerIds?: readonly string[];
  disabled?: boolean;
  hasProfile: boolean;
  hasMembership: boolean;
  emailHasProfile: boolean;
};

/** TAS-691: why an existing account is kept (first match only). */
export type OrphanRefusalReason =
  "disabled" | "claims" | "provider" | "hasProfile" | "emailHasProfile" | "hasMembership";

/**
 * TAS-691: the first reason the account is not an orphan, or null when it is.
 * Order: disabled, claims, provider, hasProfile, emailHasProfile,
 * hasMembership. Only logged on the server (never sent to the browser).
 */
export function orphanRefusalReason(account: OrphanAccountInput): OrphanRefusalReason | null {
  if (account.disabled) return "disabled";
  const claims = account.customClaims ?? {};
  if (Object.keys(claims).length > 0) return "claims";
  const providers = account.providerIds ?? [];
  // Only a password sign-in: a delegate account (custom token, no provider)
  // or a phone / Google account is never an orphan here.
  if (!(providers.length > 0 && providers.every((p) => p === "password"))) return "provider";
  if (account.hasProfile) return "hasProfile";
  if (account.emailHasProfile) return "emailHasProfile";
  if (account.hasMembership) return "hasMembership";
  return null;
}

export function isOrphanInviteAccount(account: OrphanAccountInput): boolean {
  return orphanRefusalReason(account) === null;
}

// TAS-693: the helpers below and isOrphanInviteAccount are copied in the web
// repo (youssefathalla/tashil functions/src/orphan-invite-account.ts), where
// checkEmailAvailability must give the same answer as registerInvitedAdmin.
// Both repos run the same cases, test/fixtures/orphan-invite-cases.json here
// (the source) and a copy there. Change a rule here, update the cases and the
// hash in test/orphan_invite_parity.test.js, then copy the file to the web.
// Allowed difference (not a bug): accountLinks here also checks the members
// docs of the invite being registered; the web has no invite yet at its check
// and skips the read when no invite of the email has a scope.

/** TAS-686: the invite was taken by someone (old browser claim or claimInvite). */
export function inviteWasClaimed(d: Record<string, unknown>): boolean {
  return d.status === "claimed" || Boolean(d.claimedByUid || d.claimedBy || d.claimedAt);
}

/**
 * TAS-686: where a members doc for `uid` would sit for an invite scope:
 * organizations/{o}/members/{uid} and, with a company,
 * organizations/{o}/companies/{c}/members/{uid}. Ids with "/" are skipped.
 */
export function memberDocPaths(o: unknown, c: unknown, uid: string): string[] {
  if (typeof o !== "string" || !o || o.includes("/")) return [];
  const paths = [`organizations/${o}/members/${uid}`];
  if (typeof c === "string" && c && !c.includes("/")) {
    paths.push(`organizations/${o}/companies/${c}/members/${uid}`);
  }
  return paths;
}

/**
 * TAS-686: the spellings of an invite email that accountLinks looks up:
 * normalized first, then as typed (trimmed) when it differs. Old code
 * stored emails as typed, so both are searched.
 */
export function normalizedEmails(rawEmail: unknown): string[] {
  return Array.from(new Set([normalizeEmail(rawEmail),
    typeof rawEmail === "string" ? rawEmail.trim() : ""].filter((x) => x.length > 0)));
}

export function escapeHtml(s: string): string {
  return s.replace(/[&<>"']/g, (ch) => (
    {"&": "&amp;", "<": "&lt;", ">": "&gt;", "\"": "&quot;", "'": "&#39;"}[ch] as string));
}

/** Setup email body. The link is only placed in the mail doc, never returned. */
export function setupEmail(displayName: string, link: string): {subject: string; html: string} {
  return {
    subject: "Tashil - تفعيل حسابك",
    html: `<div dir="rtl" style="font-family:Arial,sans-serif;max-width:600px;margin:auto">
<h2>مرحباً ${escapeHtml(displayName)}</h2>
<p>تم إنشاء حساب لك على منصة تسهيل. اضغط الرابط لتعيين كلمة السر ثم سجّل الدخول.</p>
<p><a href="${escapeHtml(link)}">تعيين كلمة السر</a></p>
<p style="color:#999;font-size:12px">الرابط صالح لفترة محدودة. لو انتهى اطلب من المسؤول إعادة الإرسال.</p>
</div>`,
  };
}

/**
 * TAS-723: the users.role a new staff account is stored with. The claim
 * spelling (canonicalStaffRole, the shape the claims sync and the rules use),
 * so an old client sending "company_supervisor" or "Company_HR" no longer
 * stores an old spelling. A role the table does not know keeps its trimmed
 * input (decideStaffCreate has already refused anything that is not staff).
 */
export function storedStaffRole(role: string): string {
  return canonicalStaffRole(role) || role.trim();
}
