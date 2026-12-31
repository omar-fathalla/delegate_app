/**
 * Automatic chain links (Mohamed, 17 Nov 2026). See
 * company_chain_autolink_logic.ts for the rules.
 *
 * - autoLinkOnCompanyJoin: a company record appears in a chain
 *   (organizations/{org}/companies/{co} created, e.g. «طلب ضم سلسلة»
 *   approved) -> link every eligible delegate of the company.
 * - autoLinkOnDelegateWrite: a delegate copy is created / becomes active /
 *   its subscription changes (renewal) -> link that delegate everywhere.
 * - autoLinkOnUserStatus: users/{uid} goes back to active.
 * - reconcileCompanyChainLinksDaily: 01:30 Cairo safety net for all companies.
 *
 * Writes go through the Admin SDK (rules do not apply), creates use
 * create() so a doc written meanwhile by an approval is never overwritten,
 * and batches stay at <= 400 operations.
 *
 * Deploy (tashil-dev only until Mohamed says otherwise):
 * functions:tashil-mobile-notifications:autoLinkOnCompanyJoin,
 * functions:tashil-mobile-notifications:autoLinkOnDelegateWrite,
 * functions:tashil-mobile-notifications:autoLinkOnUserStatus,
 * functions:tashil-mobile-notifications:reconcileCompanyChainLinksDaily
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {DocumentReference, DocumentSnapshot, FieldValue, Firestore, getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {baseChainIdFromConfig} from "./base_chain";
import {
  ChainInfo,
  Coverage,
  Data,
  DelegateCopy,
  buildAutoLinkedCopy,
  chunks,
  delegateWriteNeedsReconcile,
  freeChainIds,
  keepLiveWrites,
  pickSource,
  planDelegate,
  plainPosition,
  str,
} from "./company_chain_autolink_logic";
import {
  TIME_ZONE,
  isFreePromotion,
  isWithinSubscriptionGrace,
  parseFreePromotionLastDay,
  periodOf,
  requestCoversPeriod,
  coveredUids,
} from "./subscription_logic";

if (getApps().length === 0) initializeApp();

type Db = Firestore;
const BATCH_LIMIT = 400;
const GET_ALL_LIMIT = 100;
const CREATE_PARALLEL = 25;

/** One write the reconcile makes (or would make), with the before-state. */
export interface PlannedWrite {
  path: string;
  op: "create" | "merge";
  fields: string[];
  before: Data | null;
  /** create only: true when this run created the doc (false = it already existed). */
  applied?: boolean;
}

export interface ReconcileResult {
  companyUID: string;
  chains: number;
  delegates: number;
  eligible: number;
  created: number;
  updatedCopies: number;
  updatedUsers: number;
  skipped: Record<string, number>;
  dryRun: boolean;
  pairsMissing: number;
  /**
   * TAS-1020: delegates whose copies were all deleted between the plan and
   * the writes (a direct delete from every chain); nothing was written for them.
   */
  goneBeforeWrite: number;
}

async function getAll(db: Db, refs: DocumentReference[]) {
  const out: DocumentSnapshot[] = [];
  for (const part of chunks(refs, GET_ALL_LIMIT)) {
    if (part.length) out.push(...await db.getAll(...part));
  }
  return out;
}

let orgsCache: {at: number; value: Array<{id: string; data: Data}>} | null = null;

/** All organizations, cached 60 s per instance. */
async function loadOrgs(db: Db): Promise<Array<{id: string; data: Data}>> {
  if (orgsCache && Date.now() - orgsCache.at < 60_000) return orgsCache.value;
  const snap = await db.collection("organizations").get();
  const value = snap.docs.map((d) => ({id: d.id, data: (d.data() || {}) as Data}));
  orgsCache = {at: Date.now(), value};
  return value;
}

/** Chains the company is in (the free / hidden chain included if it is in it). */
export async function companyChains(db: Db, companyUID: string): Promise<ChainInfo[]> {
  const orgs = await loadOrgs(db);
  const snaps = await getAll(db, orgs.map((o) => db.doc(`organizations/${o.id}/companies/${companyUID}`)));
  const out: ChainInfo[] = [];
  snaps.forEach((s, i) => {
    if (!s.exists) return;
    const o = orgs[i];
    out.push({id: o.id, name: str(o.data.name) || str(o.data.title) || o.id});
  });
  return out;
}

/** Free chains (فتح الله): config/subscriptions.freeChainOrgUids + org flags. */
export async function loadFreeChains(db: Db): Promise<Set<string>> {
  const cfg = await db.doc("config/subscriptions").get();
  return freeChainIds(cfg.exists ? (cfg.data() as Data) : null, await loadOrgs(db));
}

let coverageCache: {at: number; value: Coverage} | null = null;

/** Who has paid coverage now. Cached 60 s per instance. */
export async function loadCoverage(db: Db, now: Date): Promise<Coverage> {
  if (coverageCache && Date.now() - coverageCache.at < 60_000) return coverageCache.value;
  const cfg = await db.doc("config/subscriptions").get();
  const lastDay = parseFreePromotionLastDay(cfg.exists ? cfg.data() as Data : null);
  const period = periodOf(now);
  const prev = periodOf(new Date(period.startsAt.getTime() - 24 * 3600 * 1000));
  const collect = async (code: string) => {
    const snap = await db.collection("delegate_requests").where("periodCode", "==", code).get();
    const set = new Set<string>();
    for (const d of snap.docs) {
      if (requestCoversPeriod(d.data(), code, lastDay)) for (const u of coveredUids(d.id, d.data())) set.add(u);
    }
    return set;
  };
  const inGrace = isWithinSubscriptionGrace(now);
  const value: Coverage = {
    free: isFreePromotion(now, {freePromotionLastDay: lastDay}),
    periodCode: period.code,
    covered: await collect(period.code),
    inGrace,
    previousPeriodCode: prev.code,
    previousCovered: inGrace ? await collect(prev.code) : new Set(),
    freeChains: freeChainIds(cfg.exists ? (cfg.data() as Data) : null, await loadOrgs(db)),
    baseChain: baseChainIdFromConfig(cfg.exists ? (cfg.data() as Data) : null),
    now,
  };
  coverageCache = {at: Date.now(), value};
  return value;
}

/**
 * Links every eligible delegate of [companyUID] (or only [onlyUid]) to every
 * company chain. Idempotent.
 */
export async function reconcileCompanyChainLinks(
  db: Db,
  companyUID: string,
  opts: {
    onlyUid?: string; now?: Date; dryRun?: boolean; plan?: PlannedWrite[];
    /** Test hook (TAS-1020): runs after the plan, before the re-read and the writes. */
    beforeWrite?: () => Promise<void>;
  } = {},
): Promise<ReconcileResult> {
  const co = companyUID.trim();
  const res: ReconcileResult = {
    companyUID: co, chains: 0, delegates: 0, eligible: 0, created: 0,
    updatedCopies: 0, updatedUsers: 0, skipped: {}, dryRun: !!opts.dryRun, pairsMissing: 0,
    goneBeforeWrite: 0,
  };
  if (!co) return res;
  const chains = await companyChains(db, co);
  res.chains = chains.length;
  if (chains.length === 0) return res;

  const byUid = new Map<string, DelegateCopy[]>();
  const add = (orgId: string, snap: DocumentSnapshot) => {
    if (!snap.exists) return;
    const data = (snap.data() || {}) as Data;
    const uid = str(data.uid) || snap.id;
    if (!byUid.has(uid)) byUid.set(uid, []);
    byUid.get(uid)!.push({orgId, data});
  };
  if (opts.onlyUid) {
    const refs = chains.map((c) => db.doc(`organizations/${c.id}/companies/${co}/delegates/${opts.onlyUid}`));
    (await getAll(db, refs)).forEach((s, i) => add(chains[i].id, s));
  } else {
    const lists = await Promise.all(chains.map((c) =>
      db.collection(`organizations/${c.id}/companies/${co}/delegates`).get()));
    lists.forEach((l, i) => l.docs.forEach((d) => add(chains[i].id, d)));
  }
  const uids = [...byUid.keys()];
  res.delegates = uids.length;
  if (!uids.length) return res;

  const users = new Map<string, Data | null>();
  (await getAll(db, uids.map((u) => db.doc(`users/${u}`)))).forEach((s, i) => {
    users.set(uids[i], s.exists ? (s.data() as Data) : null);
  });
  const cov = await loadCoverage(db, opts.now ?? new Date());

  const creates: Array<{uid: string; entry: PlannedWrite; ref: DocumentReference; data: Data}> = [];
  // Merges on existing copies and users docs, written after the re-read below.
  const merges: Array<{uid: string; kind: "copy" | "user"; ref: DocumentReference; data: Data}> = [];
  const ts = FieldValue.serverTimestamp();

  for (const uid of uids) {
    const copies = byUid.get(uid)!;
    const plan = planDelegate(uid, copies, users.get(uid) ?? null, chains, cov);
    if (plan.eligible) {
      res.eligible++;
    } else {
      const r = `${plan.reason || "unknown"}${plan.freeEligible ? "_free_only" : ""}`;
      res.skipped[r] = (res.skipped[r] || 0) + 1;
    }
    if (!plan.create.length) continue;
    res.pairsMissing += plan.create.length;
    const source = pickSource(copies);
    if (!source) continue;
    for (const orgId of plan.create) {
      const chain = chains.find((c) => c.id === orgId)!;
      const path = `organizations/${orgId}/companies/${co}/delegates/${uid}`;
      const entry: PlannedWrite = {path, op: "create", fields: [], before: null};
      opts.plan?.push(entry);
      creates.push({
        uid,
        entry,
        ref: db.doc(path),
        data: {
          ...buildAutoLinkedCopy({source, chain, allNames: plan.allNames}),
          autoLinkedAt: ts, createdAt: ts, updatedAt: ts,
        },
      });
    }
    // Keep the existing copies' chain list and position in step (only
    // when they changed, so the daily run does not rewrite every doc).
    const sameList = (v: unknown) => Array.isArray(v) &&
      v.length === plan.allNames.length && plan.allNames.every((n) => v.includes(n));
    for (const c of copies) {
      const position = plainPosition();
      if (sameList(c.data.allOrganizationNames) && str(c.data.position) === position) continue;
      opts.plan?.push({
        path: `organizations/${c.orgId}/companies/${co}/delegates/${uid}`,
        op: "merge",
        fields: ["allOrganizationNames", "position", "updatedAt"],
        before: {
          allOrganizationNames: c.data.allOrganizationNames ?? null,
          position: c.data.position ?? null,
          updatedAt: c.data.updatedAt ?? null,
        },
      });
      merges.push({uid, kind: "copy", ref: db.doc(`organizations/${c.orgId}/companies/${co}/delegates/${uid}`), data: {
        allOrganizationNames: plan.allNames,
        position,
        updatedAt: ts,
      }});
    }
    const user = users.get(uid);
    const userNames = Array.isArray(user?.organizationNames) ? user!.organizationNames as unknown[] : [];
    if (user && plan.allNames.some((n) => !userNames.includes(n))) {
      opts.plan?.push({
        path: `users/${uid}`,
        op: "merge",
        fields: ["organizationNames", "updatedAt"],
        before: {organizationNames: user.organizationNames ?? null, updatedAt: user.updatedAt ?? null},
      });
      merges.push({uid, kind: "user", ref: db.doc(`users/${uid}`), data: {
        organizationNames: FieldValue.arrayUnion(...plan.allNames),
        updatedAt: ts,
      }});
    }
  }
  if (opts.dryRun) {
    res.updatedCopies = merges.filter((m) => m.kind === "copy").length;
    res.updatedUsers = merges.filter((m) => m.kind === "user").length;
    return res;
  }
  // TAS-1020: the copies were read at the start; a direct delete from every
  // chain (deleteDelegateFromAllChains) may have removed them since. Read
  // them again right before writing: no create for a delegate with no copy
  // left (create() from a stale source rebuilt a deleted delegate), and no
  // merge on a deleted copy or on the users doc of a delegate with no copy
  // (a merge set would bring the doc back as a stub).
  if (opts.beforeWrite) await opts.beforeWrite();
  const touched = [...new Set([...creates.map((c) => c.uid), ...merges.map((m) => m.uid)])];
  const livePaths = new Set<string>();
  if (touched.length) {
    const refs = touched.flatMap((u) => chains.map((c) => db.doc(`organizations/${c.id}/companies/${co}/delegates/${u}`)));
    (await getAll(db, refs)).forEach((s) => {
      if (s.exists) livePaths.add(s.ref.path);
    });
  }
  const live = keepLiveWrites({
    creates, merges, livePaths, copyPath: (u, org) => `organizations/${org}/companies/${co}/delegates/${u}`,
    chainIds: chains.map((c) => c.id),
  });
  res.goneBeforeWrite = live.goneUids.length;
  for (const c of creates) if (!live.creates.includes(c)) c.entry.applied = false;
  // Copies first, then the list updates (a copy must exist before the
  // other copies name its chain).
  for (const part of chunks(live.creates, CREATE_PARALLEL)) {
    const results = await Promise.allSettled(part.map((c) => c.ref.create(c.data)));
    results.forEach((r, i) => {
      if (r.status === "fulfilled") {
        res.created++;
        part[i].entry.applied = true;
      } else if ((r.reason as {code?: number})?.code === 6) { // 6 = ALREADY_EXISTS
        part[i].entry.applied = false;
      } else {
        throw r.reason;
      }
    });
  }
  for (const part of chunks(live.merges, BATCH_LIMIT)) {
    const batch = db.batch();
    for (const m of part) batch.set(m.ref, m.data, {merge: true});
    await batch.commit();
  }
  res.updatedCopies = live.merges.filter((m) => m.kind === "copy").length;
  res.updatedUsers = live.merges.filter((m) => m.kind === "user").length;
  return res;
}

export const autoLinkOnCompanyJoin = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 300, memory: "512MB"})
  .firestore.document("organizations/{orgId}/companies/{companyId}")
  .onCreate(async (_snap, context) => {
    const res = await reconcileCompanyChainLinks(getFirestore(), String(context.params.companyId));
    functions.logger.info("autoLinkOnCompanyJoin", {orgId: context.params.orgId, ...res});
    return null;
  });

export const autoLinkOnDelegateWrite = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 120, memory: "256MB"})
  .firestore.document("organizations/{orgId}/companies/{companyId}/delegates/{uid}")
  .onWrite(async (change, context) => {
    const before = change.before.exists ? (change.before.data() as Data) : null;
    const after = change.after.exists ? (change.after.data() as Data) : null;
    if (!delegateWriteNeedsReconcile(before, after)) return null;
    const uid = str(after?.uid) || String(context.params.uid);
    const res = await reconcileCompanyChainLinks(getFirestore(), String(context.params.companyId), {onlyUid: uid});
    if (res.created || res.goneBeforeWrite) {
      // TAS-1020: which write started this run, and when.
      functions.logger.info("autoLinkOnDelegateWrite", {
        uid, orgId: context.params.orgId, eventId: context.eventId, timestamp: context.timestamp, ...res,
      });
    }
    return null;
  });

export const autoLinkOnUserStatus = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 120, memory: "256MB"})
  .firestore.document("users/{uid}")
  .onUpdate(async (change, context) => {
    const b = change.before.data() as Data;
    const a = change.after.data() as Data;
    if (str(a.role) !== "delegate") return null;
    if (str(a.status) === str(b.status) || str(a.status) !== "active") return null;
    const co = str(a.companyUID);
    if (!co) return null;
    await reconcileCompanyChainLinks(getFirestore(), co, {onlyUid: String(context.params.uid)});
    return null;
  });

/** Every company that is in at least one chain. */
export async function allCompanyUids(db: Db): Promise<string[]> {
  const snap = await db.collectionGroup("companies").select().get();
  return [...new Set(snap.docs.map((d) => d.id))].filter((id) => id !== "");
}

export const reconcileCompanyChainLinksDaily = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 540, memory: "512MB"})
  .pubsub.schedule("30 1 * * *")
  .timeZone(TIME_ZONE)
  .onRun(async () => {
    const db = getFirestore();
    let created = 0;
    for (const co of await allCompanyUids(db)) {
      try {
        created += (await reconcileCompanyChainLinks(db, co)).created;
      } catch (e) {
        functions.logger.error("reconcileCompanyChainLinksDaily company failed", {co, e: String(e)});
      }
    }
    functions.logger.info("reconcileCompanyChainLinksDaily", {created});
    return null;
  });
