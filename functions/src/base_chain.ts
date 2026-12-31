/**
 * TAS-1189: the base chain (فتح الله ماركت). A delegate added from
 * «الشركات العامة» carries `baseChainExcluded: true` on the request and on
 * every copy, and never gets a copy in the base chain from the auto-link or
 * from the approval.
 *
 * `config/subscriptions.freeChainOrgUids` is not the answer on its own: on
 * prod it holds every chain (all free since 15 Dec 2026). The explicit
 * `config/subscriptions.baseChainOrgUid` wins; without it, the first free
 * chain is the base chain. Same rule in the app: lib/features/admin/data/
 * base_chain.dart (baseChainIdFromConfig).
 */
type Data = Record<string, unknown>;

export const BASE_CHAIN_EXCLUDED = "baseChainExcluded";

const str = (v: unknown): string => (typeof v === "string" ? v.trim() : "");

/** The base chain id, or "" when the config names none. */
export function baseChainIdFromConfig(config: Data | null | undefined): string {
  const explicit = str(config?.baseChainOrgUid);
  if (explicit) return explicit;
  const list = config?.freeChainOrgUids;
  return Array.isArray(list) ? list.map(str).find((v) => v !== "") ?? "" : "";
}

/** A «الشركات العامة» request or delegate copy. */
export function excludesBaseChain(data: Data | null | undefined): boolean {
  return data?.[BASE_CHAIN_EXCLUDED] === true;
}

/**
 * True when the approval may add a copy in the supervisor's own chain
 * [supervisorOrg], which is not in the request's chain list. Never for an
 * excluded request: the app sends it on the supervisor's chain unless that is
 * the base chain, and the auto-link adds the other company chains. No config
 * read, so a missing base chain id cannot open the way.
 */
export function supervisorChainAllowed(req: Data, supervisorOrg: string): boolean {
  return supervisorOrg !== "" && !excludesBaseChain(req);
}
