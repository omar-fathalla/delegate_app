/**
 * TAS-519: what seed-billing-ledger.js writes for one delegate doc, with the
 * counter's own rules (source, exemptions, Fathalla target, chain resets).
 * Not a Cloud Function. The script pages over the delegates and calls this.
 */
import {inferSource} from "./holds";
import {parseDelegatePath, periodCodeAt, skipReasonForDelegate} from "./billing_cycle";
import {isAppAddedRegistration, periodOf} from "./subscription_logic";
import {billingCycleMarkerRef} from "./id_review_restore";
import {inferPersonSourceNow} from "./stamp_delegate_source";
import {countTargetFor, webResetAuditAts} from "./billing_counter";
import {
  BILLING_LEDGER,
  SEED_EVENT_ID,
  SeedGroup,
  SeedSkip,
  lastResetMs,
  lastSuspendedAtMs,
  ledgerId,
  seedGroupFor,
  withoutResetHold,
} from "./billing_counter_logic";

type Db = FirebaseFirestore.Firestore;
type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

export type SeedPlan =
  | {action: "seed"; group: SeedGroup; ledgerPath: string; ledger: Data}
  | {action: "skip"; reason: SeedSkip | "not_web" | "exempt" | "bad_path" | "has_ledger"};

export interface SeedContext {
  /** Per-run caches (reset times per chain, inferred sources). */
  resetMsByOrg?: Map<string, number>;
  inferNow?: (path: string, id: string, data: Data) => Promise<{source: string; confidence: string}>;
}

/**
 * Web only, wider than the counter on purpose: any web stamp (rule 5 too, the
 * counter counts those on a web approval write) and any unstamped doc the
 * stamp's evidence calls web, whatever the confidence. A ledger on a doc the
 * counter would never count changes nothing.
 */
async function isWebForSeed(path: string, uid: string, data: Data, ctx: SeedContext): Promise<boolean> {
  const stamped = inferSource(data.delegateSource, data.source);
  if (stamped) return stamped === "web";
  const inferred = await (ctx.inferNow || inferPersonSourceNow)(path, uid, data);
  return inferred.source === "web";
}

export async function planLedgerSeed(db: Db, path: string, data: Data, now: Date, ctx: SeedContext = {}): Promise<SeedPlan> {
  const parsed = parseDelegatePath(path);
  if (!parsed) return {action: "skip", reason: "bad_path"};
  const uid = str(data.uid) || parsed.uid;
  const periodCode = periodCodeAt(now);
  const ledgerRef = db.collection(BILLING_LEDGER).doc(ledgerId(parsed.companyId, uid));
  if ((await ledgerRef.get()).exists) return {action: "skip", reason: "has_ledger"};
  if (!await isWebForSeed(path, uid, data, ctx)) return {action: "skip", reason: "not_web"};
  const [req, cov] = await Promise.all([
    db.collection("delegate_requests").doc(uid).get(),
    db.collection("subscription_coverage").doc(`${periodCode}_${uid}`).get(),
  ]);
  const appAdded = req.exists && isAppAddedRegistration(req.id, (req.data() || {}) as Data);
  const covered = cov.exists && str(cov.get("status")) === "paid";
  if (skipReasonForDelegate(path, withoutResetHold(data), parsed.orgId, periodCode,
    new Set(appAdded ? [uid] : []), new Set(covered ? [uid] : []))) {
    return {action: "skip", reason: "exempt"};
  }
  const {target, targetOrg} = await countTargetFor(db, parsed);
  const cache = ctx.resetMsByOrg || new Map<string, number>();
  if (!cache.has(targetOrg)) {
    const marker = await billingCycleMarkerRef(db, targetOrg, periodCode).get();
    cache.set(targetOrg, lastResetMs(marker.exists ? (marker.data() || {}) as Data : null,
      await webResetAuditAts(db, targetOrg)));
  }
  const sinceMs = Math.max(cache.get(targetOrg) || 0, periodOf(now).startsAt.getTime());
  const history = (await db.doc(path).collection("statusHistory").get()).docs.map((d) => (d.data() || {}) as Data);
  const g = seedGroupFor(data, {sinceMs, lastSuspendedAtMs: lastSuspendedAtMs(history)});
  if ("skip" in g) return {action: "skip", reason: g.skip};
  return {
    action: "seed",
    group: g.group,
    ledgerPath: ledgerRef.path,
    ledger: {
      uid, companyId: parsed.companyId, periodCode, targetPath: target.path,
      countedAt: now.toISOString(), lastEventId: SEED_EVENT_ID, sourcePath: path,
      fee: 0, feeTargetPath: null, seedGroup: g.group,
    },
  };
}
