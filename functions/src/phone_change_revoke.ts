/**
 * TAS-1036: after a phone change, sessions minted before TAS-1030 keep the
 * old phones in their custom token claims. Revoking their refresh tokens
 * ends them within the hour. Behind config/delegate_auth.revokeOnPhoneChange
 * (off by default): on production it is turned on only once the store build
 * with renewSession (TAS-1024) is the minimum version.
 */

export const REVOKE_ON_PHONE_CHANGE_FIELD = "revokeOnPhoneChange";

export function parseRevokeOnPhoneChange(data: unknown): boolean {
  if (!data || typeof data !== "object") return false;
  return (data as Record<string, unknown>)[REVOKE_ON_PHONE_CHANGE_FIELD] === true;
}

export interface RevokeDeps {
  revokeRefreshTokens: (uid: string) => Promise<void>;
  /** Stored custom claims, or null when the user does not exist. */
  storedClaims: (uid: string) => Promise<Record<string, unknown> | null>;
}

export interface RevokeInput {
  enabled: boolean;
  callerUid: string;
  /** The app asked for a new session and the server minted its token. */
  sessionTokenMinted: boolean;
  siblingUids: string[];
}

export interface RevokeResult {
  /** The caller's refresh tokens were revoked (its new session is the token). */
  callerRevoked: boolean;
  /** Revokes that failed; the change itself is done. */
  failures: number;
}

/**
 * The caller is revoked only when it gets a fresh session token, so a build
 * without renewSession is never signed out by its own change. Siblings are
 * revoked only when they are delegate accounts. Never throws.
 * Run it before the callable returns: the app signs in with the session
 * token after that, so the new session is not revoked.
 */
export async function applyPhoneChangeRevokes(deps: RevokeDeps, input: RevokeInput): Promise<RevokeResult> {
  const out: RevokeResult = {callerRevoked: false, failures: 0};
  if (!input.enabled) return out;
  if (input.sessionTokenMinted) {
    try {
      await deps.revokeRefreshTokens(input.callerUid);
      out.callerRevoked = true;
    } catch {
      out.failures += 1;
    }
  }
  for (const sibling of input.siblingUids) {
    if (sibling === input.callerUid) continue;
    try {
      const claims = await deps.storedClaims(sibling);
      if (!claims || claims.role !== "delegate") continue;
      await deps.revokeRefreshTokens(sibling);
    } catch {
      out.failures += 1;
    }
  }
  return out;
}
