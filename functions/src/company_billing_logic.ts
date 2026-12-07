/**
 * TAS-711 (user decision 6 Dec 2026): the company's balance for
 * «يخصم من الشركة» (company_deduction). Pure rules, no Firestore.
 *
 * company_billing/{companyUID}            balance since the last settlement
 * company_billing/{companyUID}/entries/{requestId}_{uid}
 *                                         one approved delegate-period, in cents
 * company_billing/{companyUID}/settlements/{id}
 *                                         one «تم التحصيل» press
 *
 * - The balance only grows with approvals and only goes back to zero when the
 *   super admin records a collection (never by itself, never at a period end).
 * - Each entry carries the billing `cycle` it was added in. A settlement closes
 *   the current cycle (balance 0, cycle + 1) without touching the entries, so
 *   it is one write whatever the number of entries: unsettled = entries whose
 *   cycle is the company's current cycle.
 * - Deleting a delegate later never takes money back (same rule as the web,
 *   USER-ROLES-LOGIC.md 5.11).
 */

type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function int(v: unknown): number {
  const n = Number(v);
  return Number.isFinite(n) ? Math.trunc(n) : 0;
}

export const COMPANY_BILLING = "company_billing";

export interface BillingItem {
  uid: string;
  fullName: string;
  amountCents: number;
}

export interface BillingInput {
  companyUID: string;
  companyName: string;
  organizationUID: string;
  organizationName: string;
  requestId: string;
  requestType: string;
  periodCode: string;
  /** "YYYY-MM", Cairo (billingMonth). */
  month: string;
  items: BillingItem[];
  approvedByUid: string;
  approvedByName: string;
}

export function entryId(requestId: string, uid: string): string {
  return `${requestId}_${uid}`;
}

/** The current cycle of a balance doc (1 for a company never billed). */
export function currentCycle(balance: Data | null): number {
  const c = int(balance?.cycle);
  return c >= 1 ? c : 1;
}

/** The entries of one approval, all in the company's current cycle. */
export function billingEntries(input: BillingInput, cycle: number): Array<{id: string; data: Data}> {
  return input.items.map((i) => ({
    id: entryId(input.requestId, i.uid),
    data: {
      companyUID: input.companyUID,
      requestId: input.requestId,
      requestType: input.requestType,
      uid: i.uid,
      fullName: i.fullName,
      amountCents: i.amountCents,
      periodCode: input.periodCode,
      month: input.month,
      cycle,
      approvedByUid: input.approvedByUid,
      approvedByName: input.approvedByName,
    },
  }));
}

/** The balance doc after an approval (fields to merge; timestamps added by the caller). */
export function balanceAfterApproval(balance: Data | null, input: BillingInput): Data {
  const add = input.items.reduce((s, i) => s + i.amountCents, 0);
  return {
    companyUID: input.companyUID,
    companyName: input.companyName || str(balance?.companyName),
    organizationUID: input.organizationUID || str(balance?.organizationUID),
    organizationName: input.organizationName || str(balance?.organizationName),
    cycle: currentCycle(balance),
    balanceCents: int(balance?.balanceCents) + add,
    delegatesCount: int(balance?.delegatesCount) + input.items.length,
    totalBilledCents: int(balance?.totalBilledCents) + add,
    totalSettledCents: int(balance?.totalSettledCents),
  };
}

export type SettlementPlan =
  | {ok: false; reason: "nothing_to_settle" | "balance_changed"}
  | {ok: true; balance: Data; settlement: Data};

/**
 * «تم التحصيل»: zeroes the balance and opens the next cycle. Refused when the
 * balance is not the one the super admin saw (an approval landed meanwhile),
 * so a collection never covers money nobody looked at.
 */
export function planSettlement(balance: Data | null, expectedBalanceCents: number): SettlementPlan {
  const cents = int(balance?.balanceCents);
  if (!balance || cents <= 0) return {ok: false, reason: "nothing_to_settle"};
  if (cents !== int(expectedBalanceCents)) return {ok: false, reason: "balance_changed"};
  const cycle = currentCycle(balance);
  return {
    ok: true,
    balance: {
      balanceCents: 0,
      delegatesCount: 0,
      cycle: cycle + 1,
      totalSettledCents: int(balance.totalSettledCents) + cents,
    },
    settlement: {
      companyUID: str(balance.companyUID),
      amountCents: cents,
      delegatesCount: int(balance.delegatesCount),
      cycle,
    },
  };
}

export function settleReasonMessage(reason: string): string {
  switch (reason) {
    case "nothing_to_settle": return "لا يوجد مبلغ مستحق على هذه الشركة.";
    case "balance_changed": return "المبلغ المستحق اتغير (اتعتمد مندوب جديد). حدّث الصفحة وراجع المبلغ قبل التحصيل.";
    default: return "تعذر تسجيل التحصيل.";
  }
}
