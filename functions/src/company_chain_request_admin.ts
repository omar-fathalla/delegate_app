/**
 * TAS-521: when a «سلسلة للشركة» request (company_chain_requests/{id}) goes
 * pending -> approved, make its supervisor an admin of the company in that
 * chain (organizations/{org}/companies/{co}/admins/{supUid}).
 *
 * Technical support may approve these requests (firestore.rules
 * company_chain_requests update) but may not write admins, so the web
 * stopped half way: the company record was created in the chain, the admin
 * write was denied and the request stayed pending. The web now registers the
 * company only (ensureCompanyInChains(addSupervisorAdmin: false)) for every
 * role, and this trigger is the one place that writes the admin.
 *
 * - The rules already decide who may approve (global staff or that chain's
 *   admin, from pending only) and that supervisorUid made the request from
 *   its own company, so no role check here.
 * - Company record missing in the chain, or the supervisor's users doc
 *   missing / in another company: no admin, the request is stamped with
 *   adminSkipped and stays approved.
 * - admins/{supUid}.create(): an existing admin is never overwritten
 *   (ALREADY_EXISTS counts as done), so a retry or an old web build that
 *   still wrote the admin itself gives the same result.
 * - No increment of the `admins` counter on the company record (same as
 *   TAS-492 point 6).
 *
 * Deploy (by name, before the web build that stops writing admins):
 * functions:tashil-mobile-notifications:onCompanyChainRequestApproved
 */
import * as admin from "firebase-admin";
import * as functions from "firebase-functions/v1";
import {FieldValue, Firestore} from "firebase-admin/firestore";
import {supervisorAdminRecord, supervisorAdminSkip} from "./approve_delegate_documents_logic";

type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

/** True only for the pending -> approved transition. */
export function isApprovalTransition(before: Data | null, after: Data | null): boolean {
  return !!before && !!after && str(before.status) === "pending" && str(after.status) === "approved";
}

export type ChainRequestAdminResult =
  | {result: "created" | "exists"}
  | {result: "skipped"; reason: string};

/** Supervisor admin for one approved chain request. Idempotent. */
export async function applyChainRequestAdmin(
  db: Firestore,
  requestId: string,
  req: Data,
): Promise<ChainRequestAdminResult> {
  const reqRef = db.collection("company_chain_requests").doc(requestId);
  const org = str(req.organizationUID);
  const co = str(req.companyUID);
  const supUid = str(req.supervisorUid);
  const skip = async (reason: string): Promise<ChainRequestAdminResult> => {
    await reqRef.update({adminSkipped: reason, adminCheckedAt: FieldValue.serverTimestamp()});
    return {result: "skipped", reason};
  };
  if (!org || !co) return skip("bad_request");

  const companyRef = db.collection("organizations").doc(org).collection("companies").doc(co);
  const [companySnap, supSnap] = await Promise.all([
    companyRef.get(),
    supUid ? db.collection("users").doc(supUid).get() : Promise.resolve(null),
  ]);
  if (!companySnap.exists) return skip("company_not_in_chain");
  const supDoc = supSnap && supSnap.exists ? (supSnap.data() as Data) : null;
  const why = supervisorAdminSkip(supUid, supDoc, co);
  if (why) return skip(why);

  // The chain request has no phone; the app read it from users/{supUid}.
  const phone = str(supDoc?.phoneNumber) || str(supDoc?.phone);
  const record = {
    ...supervisorAdminRecord({...req, supervisorPhone: phone}, org, supUid, co),
    updatedAt: FieldValue.serverTimestamp(),
  };
  let result: "created" | "exists" = "created";
  try {
    await companyRef.collection("admins").doc(supUid).create(record);
  } catch (e) {
    if ((e as {code?: number})?.code !== 6) throw e; // 6 = ALREADY_EXISTS
    result = "exists";
  }
  await reqRef.update({adminResult: result, adminCheckedAt: FieldValue.serverTimestamp()});
  return {result};
}

export const onCompanyChainRequestApproved = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB"})
  .firestore.document("company_chain_requests/{requestId}")
  .onUpdate(async (change, context) => {
    const before = change.before.exists ? (change.before.data() as Data) : null;
    const after = change.after.exists ? (change.after.data() as Data) : null;
    if (!isApprovalTransition(before, after)) return null;
    const requestId = String(context.params.requestId);
    const res = await applyChainRequestAdmin(admin.firestore(), requestId, after as Data);
    functions.logger.info("onCompanyChainRequestApproved", {requestId, ...res});
    return null;
  });
