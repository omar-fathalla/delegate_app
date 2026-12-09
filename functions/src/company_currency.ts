/**
 * TAS-767: the currency of a company's money (penalties), same rule as the
 * app's `PayrollCurrency.fromCode` (TAS-733 / TAS-755): the value of
 * `company_payroll_configs/{companyId}.currency`, `AED` (trimmed, any case)
 * is AED, anything else or missing is EGP. Labels only: amounts are never
 * converted.
 */

export type CompanyCurrency = "EGP" | "AED";

/** `AED` (trim, any case) → AED; anything else → EGP. */
export function companyCurrencyFromCode(code: unknown): CompanyCurrency {
  return typeof code === "string" && code.trim().toUpperCase() === "AED" ? "AED" : "EGP";
}

/** Arabic label: «ج.م» / «د.إ». */
export function currencyLabelAr(currency: CompanyCurrency): string {
  return currency === "AED" ? "د.إ" : "ج.م";
}

/** Short Arabic label used by the delegate's notifications: «ج» / «د.إ». */
export function currencyShortLabelAr(currency: CompanyCurrency): string {
  return currency === "AED" ? "د.إ" : "ج";
}

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** The company of a penalty (new field, then the legacy spelling). */
export function penaltyCompanyId(p: Record<string, unknown> | null | undefined): string {
  const d = p || {};
  return str(d.companyId) || str(d.companyUID);
}

/**
 * The stored config value when it is set, else [fallback] (e.g. the
 * penalty's own `currency`), else EGP.
 */
export function currencyFromConfig(configCurrency: unknown, fallback?: unknown): CompanyCurrency {
  if (str(configCurrency)) return companyCurrencyFromCode(configCurrency);
  return companyCurrencyFromCode(fallback);
}

/**
 * Reads `company_payroll_configs/{companyId}.currency` once with the Admin
 * SDK. No company id: [fallback] rule. A failed read throws (the caller
 * decides whether to fall back).
 */
export async function readCompanyCurrency(
  db: FirebaseFirestore.Firestore,
  companyId: string,
  fallback?: unknown,
): Promise<CompanyCurrency> {
  const id = companyId.trim();
  if (!id || id.includes("/")) return companyCurrencyFromCode(fallback);
  const snap = await db.collection("company_payroll_configs").doc(id).get();
  return currencyFromConfig(snap.exists ? snap.get("currency") : undefined, fallback);
}

/**
 * The currency of a penalty for its notifications: the company config, or
 * the penalty's own `currency` when the config cannot be read.
 */
export async function penaltyCurrency(
  db: FirebaseFirestore.Firestore,
  penalty: Record<string, unknown> | null | undefined,
): Promise<CompanyCurrency> {
  const p = penalty || {};
  try {
    return await readCompanyCurrency(db, penaltyCompanyId(p), p.currency);
  } catch {
    return companyCurrencyFromCode(p.currency);
  }
}
