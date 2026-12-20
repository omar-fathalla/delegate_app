/**
 * One delegatePublicId per delegate (TAS-246, rule from Mohamed 22 Nov 2026):
 * a delegate keeps ONE code (DEL-n) whatever the number of chains.
 *
 * The canonical code is the oldest (lowest number) code found on any of the
 * delegate's copies or on users/{uid}. When there is no code anywhere and the
 * delegate is active, a new one is allocated from counters/delegates.
 */

import {sameDelegateIdentity} from "./delegate_login_logic";

export type Data = Record<string, unknown>;
export type Copy = {path: string; data: Data};

const str = (v: unknown): string => (typeof v === "string" ? v.trim() : "");

/** The number in "DEL-6389" (6389), or null for anything that is not a code. */
export function publicIdNumber(code: unknown): number | null {
  const m = /^DEL-(\d+)$/i.exec(str(code));
  return m ? Number(m[1]) : null;
}

/** The oldest valid code among [codes], or "" when there is none. */
export function canonicalPublicId(codes: unknown[]): string {
  let best = "";
  let bestN = Infinity;
  for (const c of codes) {
    const n = publicIdNumber(c);
    if (n !== null && n < bestN) {
      bestN = n;
      best = str(c);
    }
  }
  return best;
}

export function formatPublicId(n: number): string {
  return `DEL-${String(n).padStart(4, "0")}`;
}

const ACTIVE = new Set(["active", "approved"]);

/** A real delegate copy (not a device-binding stub). */
export function isRealDelegateDoc(d: Data | null): boolean {
  return !!d && (str(d.uid) !== "" || str(d.fullName) !== "");
}

/** True when a delegate copy write should check the code. */
export function publicIdCheckNeeded(before: Data | null, after: Data | null): boolean {
  if (!after || !isRealDelegateDoc(after)) return false;
  if (!before) return true;
  const st = (d: Data) => str(d.status).toLowerCase();
  return str(before.delegatePublicId) !== str(after.delegatePublicId) ||
    (st(before) !== st(after) && ACTIVE.has(st(after)));
}

export interface PublicIdPlan {
  /** The code every doc must hold; "" means allocate a new one. */
  canonical: string;
  /** Allocate a new code (no code anywhere, delegate active). */
  allocate: boolean;
  /** Paths whose delegatePublicId must be set to the canonical code. */
  paths: string[];
}

/**
 * [copies]: every organizations/../delegates/{uid} doc of one delegate.
 * [user]: users/{uid} (path + data) or null.
 */
export function planPublicId(
  copies: Array<{path: string; data: Data}>,
  user: {path: string; data: Data} | null,
): PublicIdPlan {
  const real = copies.filter((c) => isRealDelegateDoc(c.data));
  const all = user ? [...real, user] : real;
  const canonical = canonicalPublicId(all.map((d) => d.data.delegatePublicId));
  if (!canonical) {
    const active = real.some((c) => ACTIVE.has(str(c.data.status).toLowerCase()));
    return {canonical: "", allocate: active && real.length > 0, paths: active ? all.map((d) => d.path) : []};
  }
  return {
    canonical,
    allocate: false,
    paths: all.filter((d) => str(d.data.delegatePublicId) !== canonical).map((d) => d.path),
  };
}

/**
 * True when a users/{uid} write should check the code. The app writes the
 * users doc after the copies, so an old app build can put a fresh code there.
 */
export function userPublicIdCheckNeeded(before: Data | null, after: Data | null): boolean {
  if (!after) return false;
  const code = str(after.delegatePublicId);
  if (!code) return false;
  return !before || str(before.delegatePublicId) !== code;
}

export type CollisionReason = "different" | "no_data";

/**
 * TAS-501: copies found by path (a nested doc with this id but no `uid`
 * field) only join the plan when they are the same person as the
 * references: the copies whose `uid` field is this uid, and users/{uid}.
 * Copies with an explicit `uid` are taken as before (known limit: they are
 * not compared with users/{uid}). A copy whose `uid` names someone else is a
 * collision. With no reference at all, the loose copies must all match the
 * first one. A collision never gets a code (fail closed).
 */
export function filterCopiesByIdentity(
  uid: string,
  copies: Copy[],
  user: Copy | null,
): {copies: Copy[]; collisions: Array<{path: string; reason: CollisionReason}>} {
  const accepted = copies.filter((c) => str(c.data.uid) === uid);
  const collisions: Array<{path: string; reason: CollisionReason}> = [];
  const loose: Copy[] = [];
  for (const c of copies) {
    if (str(c.data.uid) === uid) continue;
    // A device stub (no uid, no name) is no copy: planPublicId skips it too.
    if (!isRealDelegateDoc(c.data)) continue;
    if (str(c.data.uid)) collisions.push({path: c.path, reason: "different"});
    else loose.push(c);
  }
  const refs = [...accepted.map((c) => c.data), ...(user ? [user.data] : [])];
  if (refs.length > 0) {
    for (const c of loose) {
      const v = refs.map((r) => sameDelegateIdentity(r, c.data));
      if (v.includes("different")) collisions.push({path: c.path, reason: "different"});
      else if (v.includes("same")) accepted.push(c);
      else collisions.push({path: c.path, reason: "no_data"});
    }
    return {copies: accepted, collisions};
  }
  if (loose.length === 0) return {copies: accepted, collisions};
  const [first, ...rest] = loose;
  const v = rest.map((c) => sameDelegateIdentity(first.data, c.data));
  if (v.includes("different")) {
    for (const c of loose) collisions.push({path: c.path, reason: "different"});
    return {copies: accepted, collisions};
  }
  accepted.push(first);
  rest.forEach((c, i) => {
    if (v[i] === "same") accepted.push(c);
    else collisions.push({path: c.path, reason: "no_data"});
  });
  return {copies: accepted, collisions};
}

export type BackfillKind = "collision" | "multi_code" | "missing" | "ok";

/**
 * TAS-501 backfill: (ت) collision first, then (ب) two or more different
 * valid codes (users/{uid} included), then (أ) a copy missing the code.
 */
export function classifyBackfillGroup(
  uid: string,
  copies: Copy[],
  user: Copy | null,
): {kind: BackfillKind; plan: PublicIdPlan; codes: string[]; kept: Copy[];
  collisions: Array<{path: string; reason: CollisionReason}>} {
  const f = filterCopiesByIdentity(uid, copies, user);
  const real = f.copies.filter((c) => isRealDelegateDoc(c.data));
  const all = user ? [...real, user] : real;
  const codes = Array.from(new Set(all.map((d) => str(d.data.delegatePublicId))
    .filter((c) => publicIdNumber(c) !== null).map((c) => c.toUpperCase())));
  const plan = planPublicId(f.copies, user);
  let kind: BackfillKind = "ok";
  if (f.collisions.length) kind = "collision";
  else if (codes.length > 1) kind = "multi_code";
  else if (plan.paths.length) kind = "missing";
  return {kind, plan, codes, kept: f.copies, collisions: f.collisions};
}

/** An active copy (status trimmed, lower-cased). */
export function isActiveCopy(d: Data): boolean {
  return ACTIVE.has(str(d.status).toLowerCase());
}

/** organizations/{o}/companies/{c}/delegates/{id}, nothing else. */
export const DELEGATE_COPY_PATH = /^organizations\/[^/]+\/companies\/[^/]+\/delegates\/[^/]+$/;
