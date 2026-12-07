/**
 * TAS-727 (user decision 7 Dec 2026): a new delegate is free when the
 * company is only in free chains (the base chain, config/subscriptions.
 * freeChainOrgUids + subscriptionExempt orgs). A company in any paid chain
 * pays as before (Paymob or «يخصم من الشركة»).
 */
export const PAYMENT_METHOD_FREE_CHAIN = "free_chain";
export const NOT_FREE_CHAIN_REASON = "not_free_chain";
export const NOT_FREE_CHAIN_MESSAGE =
  "الشركة مسجّلة في سلسلة مدفوعة، فالمندوب مش مجاني. اعمل طلب جديد واختار طريقة الدفع.";

/** Same list as firestore.rules companyAdminHrRoles(). */
export const COMPANY_ADMIN_HR_ROLES = new Set(["company-admin", "company_admin", "companyadmin", "admin",
  "supervisor", "company_supervisor", "hr", "company-hr", "company_hr", "human_resources"]);

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/**
 * True when every chain is free. [chainIds] is the company's chains plus the
 * chains of the request (the base chain): a company with no chain yet whose
 * request lands on the base chain only is base-only after approval, so free.
 */
export function isFreeChainOnly(chainIds: Iterable<string>, freeChains: Set<string>): boolean {
  const ids = [...new Set([...chainIds].map(str).filter((id) => id !== ""))];
  return ids.length > 0 && ids.every((id) => freeChains.has(id));
}

export function isFreeChainMethod(data: Record<string, unknown>): boolean {
  return str(data.paymentMethod) === PAYMENT_METHOD_FREE_CHAIN;
}

/** The trigger acts once: on a still pending, unpaid free_chain new request. */
export function freeChainRequestToVerify(data: Record<string, unknown>): boolean {
  return isFreeChainMethod(data) && str(data.status) === "pending" && str(data.paymentStatus) === "pending";
}
