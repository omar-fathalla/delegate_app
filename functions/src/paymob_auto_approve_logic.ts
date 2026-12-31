/**
 * TAS-586: pure helpers for the Paymob auto-approval of a paid new_delegate
 * (paymob_auto_approve.ts). User decision 29 Nov: a new delegate paid with
 * Paymob is active as soon as the webhook confirms the payment, without a
 * card review. company_deduction stays a manual approval.
 *
 * The data written mirrors the app's manual approval
 * (delegate_subscription_repository_impl.dart approveSubscriptionRequest +
 * company_chain_registration.dart): the full delegate doc, the pending
 * placeholder made from it, the profile merge after the callable, the chain
 * company record and the users/{uid} login record.
 */
import {cairoMidnight, periodOf} from "./subscription_logic";
import {requestTypeOf} from "./request_type";

export type Data = Record<string, unknown>;

function str(v: unknown): string {
  return typeof v === "string" ? v.trim() : "";
}

function strList(v: unknown): string[] {
  return Array.isArray(v) ? v.map((x) => (typeof x === "string" ? x.trim() : "")) : [];
}

/** Reasons the auto-approval stops and leaves the request to staff. */
/** The only block the sweep retries by itself (orgCompanyCheck turns ok later). */
export const RETRYABLE_BLOCK = "org_company_check_not_ok";

/** Still waiting for a late orgCompanyCheck (stays in the queue for a while). */
export function waitingForOrgCheck(req: Data | null): boolean {
  return !!req && autoApproveEligible(req) && str(req.autoApproveQueue) === "pending" &&
    !req.paymentError && !req.laterPaymobEvent &&
    str(req.autoApproveBlocked) === RETRYABLE_BLOCK && req.orgCompanyCheck !== "ok";
}

export const AUTO_APPROVE_REASONS: Record<string, string> = {
  org_company_check_not_ok: "لم يتم التحقق من السلسلة والشركة بعد.",
  chain_unavailable: "إحدى السلاسل المطلوبة غير متاحة.",
  duplicate_national_id: "يوجد مندوب نشط بنفس الرقم القومي من طلب آخر.",
  delegate_marked_for_delete: "سجل المندوب عليه طلب حذف.",
  document_url_mismatch: "روابط المستندات لا تطابق الطلب.",
  delegate_active_other_request: "المندوب نشط بالفعل من طلب آخر.",
  delegate_not_pending: "سجل المندوب ليس في حالة الانتظار.",
  delegate_out_of_scope: "سجل المندوب في شركة أو سلسلة أخرى.",
  subscription_mismatch: "اشتراك سجل المندوب لا يخص هذا الطلب.",
  too_many_documents: "عدد المستندات أكبر من المسموح.",
  no_bound_delegate: "الطلب غير مرتبط بمندوب.",
  no_company: "الطلب بدون شركة.",
  company_not_in_chain: "الشركة غير مسجلة في إحدى السلاسل.",
  setup_failed: "تعذر تجهيز سجلات المندوب في السلاسل.",
  delegate_deleted: "المندوب اتحذف قبل الاعتماد، والطلب محتاج قرار استرداد.",
};

export function autoApproveReasonText(reason: string): string {
  return AUTO_APPROVE_REASONS[reason] ?? "تعذر الاعتماد التلقائي، ويحتاج الطلب لمراجعة.";
}

/** Only a pending new_delegate whose Paymob payment is confirmed (paid). */
export function autoApproveEligible(req: Data | null): boolean {
  if (!req) return false;
  return requestTypeOf(req) === "new_delegate" &&
    str(req.paymentMethod) === "paymob" &&
    str(req.paymentStatus) === "paid" &&
    req.status === "pending" &&
    str(req.actionType) !== "update_national_id";
}

/**
 * Whether the auto-approval may run now (webhook and sweep alike, Grok
 * review 2 point 2): eligible, queued by a clean payment (autoApproveQueue,
 * set by applyVerifiedSubscriptionPayment), no payment problem
 * (paymentError, e.g. coverage_held_elsewhere, or a later refund / void),
 * and either never tried (no needsReview) or blocked only because
 * orgCompanyCheck was not ok yet and now is.
 */
export function autoApproveRetryable(req: Data | null): boolean {
  if (!req || !autoApproveEligible(req)) return false;
  if (str(req.autoApproveQueue) !== "pending") return false;
  if (req.paymentError || req.laterPaymobEvent) return false;
  const blocked = str(req.autoApproveBlocked);
  if (!blocked) return req.needsReview !== true;
  return blocked === "org_company_check_not_ok" && req.orgCompanyCheck === "ok";
}

/** Request chains in the app's order (resolveOrganizationUIDs). */
export function requestOrgUids(req: Data): string[] {
  const out: string[] = [];
  const add = (v: unknown) => {
    const id = str(v);
    if (id && !id.includes("/") && !out.includes(id)) out.push(id);
  };
  add(req.organizationUID);
  for (const v of strList(req.organizationUIDs)) add(v);
  return out;
}

/** Request.nameForOrganization. */
export function chainName(req: Data, orgId: string): string {
  const ids = strList(req.organizationUIDs);
  const names = strList(req.organizationNames);
  const i = ids.indexOf(orgId);
  if (i >= 0 && i < names.length && names[i]) return names[i];
  if (orgId === str(req.organizationUID) && str(req.organizationName)) return str(req.organizationName);
  return orgId;
}

const GOVERNORATES: Record<string, string> = {
  "01": "القاهرة",
  "02": "الإسكندرية",
  "03": "بورسعيد",
  "04": "السويس",
  "11": "دمياط",
  "12": "الدقهلية",
  "13": "الشرقية",
  "14": "القليوبية",
  "15": "كفر الشيخ",
  "16": "الغربية",
  "17": "المنوفية",
  "18": "البحيرة",
  "19": "الإسماعيلية",
  "21": "الجيزة",
  "22": "بني سويف",
  "23": "الفيوم",
  "24": "المنيا",
  "25": "أسيوط",
  "26": "سوهاج",
  "27": "قنا",
  "28": "أسوان",
  "29": "الأقصر",
  "31": "البحر الأحمر",
  "32": "الوادي الجديد",
  "33": "مطروح",
  "34": "شمال سيناء",
  "35": "جنوب سيناء",
  "88": "خارج الجمهورية",
};

/** _extractCityFromNationalId. */
export function cityFromNationalId(nid: string): string {
  const c = nid.trim();
  return /^\d{14}$/.test(c) ? GOVERNORATES[c.substring(7, 9)] ?? "" : "";
}

/** _extractBirthDateFromNationalId (00:00 Cairo, as the app's device writes it). */
export function birthDateFromNationalId(nid: string): Date | null {
  const c = nid.trim();
  if (!/^\d{14}$/.test(c)) return null;
  const century = c[0] === "2" ? 1900 : c[0] === "3" ? 2000 : null;
  if (century === null) return null;
  const year = century + Number(c.substring(1, 3));
  const month = Number(c.substring(3, 5));
  const day = Number(c.substring(5, 7));
  if (month < 1 || month > 12 || day < 1 || day > 31) return null;
  return cairoMidnight(year, month, day);
}

/** _extractGenderFromNationalId. */
export function genderFromNationalId(nid: string): string {
  const c = nid.trim();
  if (!/^\d{14}$/.test(c)) return "";
  return Number(c[12]) % 2 === 0 ? "female" : "male";
}

function asDate(v: unknown): Date | null {
  if (v instanceof Date) return isNaN(v.getTime()) ? null : v;
  if (typeof v === "string") {
    const d = new Date(v);
    return isNaN(d.getTime()) ? null : d;
  }
  if (v && typeof v === "object" && typeof (v as {toDate?: () => Date}).toDate === "function") {
    return (v as {toDate: () => Date}).toDate();
  }
  return null;
}

/** approvedDocumentsFromRequest. */
export function approvedDocumentsFromRequest(req: Data, nowIso: string): Data[] {
  const s = (k: string) => str(req[k]);
  const out: Data[] = [];
  if (s("profileImageUrl") || s("profileImagePath")) {
    out.push({
      documentKey: "personalPhoto", documentStatus: "approved", documentURL: s("profileImageUrl"),
      ...(s("profileImagePath") ? {documentPath: s("profileImagePath")} : {}), uploadedAt: nowIso,
    });
  }
  if (s("nationalIdFrontUrl") || s("nationalIdBackUrl") || s("nationalIdFrontPath") || s("nationalIdBackPath")) {
    out.push({
      documentKey: "nationalityId", documentStatus: "approved",
      documentURL: s("nationalIdFrontUrl"), secondaryURL: s("nationalIdBackUrl"),
      ...(s("nationalIdFrontPath") ? {documentPath: s("nationalIdFrontPath")} : {}),
      ...(s("nationalIdBackPath") ? {secondaryPath: s("nationalIdBackPath")} : {}),
      uploadedAt: nowIso,
    });
  }
  if (s("receiptImageUrl") || s("receiptImagePath")) {
    out.push({
      documentKey: "paymentReceipt", documentStatus: "approved", documentURL: s("receiptImageUrl"),
      ...(s("receiptImagePath") ? {documentPath: s("receiptImagePath")} : {}),
      receiptCode: req.receiptCode ?? null, uploadedAt: nowIso,
    });
  }
  return out;
}

/**
 * The full delegate doc the app's approval writes for `orgId` (delegateData +
 * targetDelegateData / supDelegateData). `reviewerName` is "Paymob".
 * delegatePublicId is left to enforceSingleDelegatePublicId (server).
 */
export function fullDelegateData(
  req: Data,
  requestId: string,
  orgId: string,
  orgName: string,
  opts: {now: Date; reviewerName: string; supervisorCopy?: boolean},
): Data {
  const nid = str(req.nationalId);
  const nowIso = opts.now.toISOString();
  const city = cityFromNationalId(nid);
  const birth = birthDateFromNationalId(nid);
  const gender = genderFromNationalId(nid);
  const orgUids = requestOrgUids(req);
  const allKnownOrgs = [...new Set([
    str(req.organizationName),
    str(req.currentOrganizationName),
    ...orgUids.map((id) => chainName(req, id)),
  ].filter(Boolean))];
  const originOrgName = str(req.currentOrganizationName) || str(req.organizationName);
  const start = asDate(req.cycleStartDate) ?? opts.now;
  const period = periodOf(start);
  const paths: Data = {};
  for (const k of ["profileImagePath", "nationalIdFrontPath", "nationalIdBackPath", "receiptImagePath"]) {
    if (str(req[k])) paths[k] = str(req[k]);
  }
  // Same default as subscriptionAmountFix, so the follow-up merge never
  // writes another amount than the transaction (Grok review 2 point 6).
  const fee = typeof req.fee === "number" ? req.fee : 0;
  return {
    uid: requestId,
    firstName: req.firstName ?? "",
    secondName: req.secondName ?? "",
    thirdName: req.thirdName ?? "",
    fullName: str(req.fullName) || [req.firstName, req.secondName, req.thirdName].map(str).join(" ").trim(),
    phoneNumber: req.phoneNumber ?? "",
    nationalId: nid,
    nationalityID: nid,
    ...(city ? {city} : {}),
    ...(birth ? {birthDate: birth} : {}),
    ...(gender ? {gender} : {}),
    organizationUID: orgId,
    organizationName: orgName,
    companyUID: str(req.companyUID),
    companyName: req.companyName ?? "",
    profileImageUrl: req.profileImageUrl ?? "",
    nationalIdFrontUrl: req.nationalIdFrontUrl ?? "",
    nationalIdBackUrl: req.nationalIdBackUrl ?? "",
    ...paths,
    documents: approvedDocumentsFromRequest(req, nowIso),
    status: "active",
    position: "Promoter",
    role: "delegate",
    // TAS-711: a company_deduction approval says who pays.
    isDeductedFromCompany: str(req.paymentMethod) === "company_deduction",
    receiptCode: req.receiptCode ?? null,
    subscription: {
      periodCode: req.subscriptionCycle ?? "",
      periodStart: period.startDay,
      periodEnd: period.endDay,
      amountDue: fee,
      paymentStatus: "paid",
      paymentMethod: str(req.paymentMethod) === "company_deduction" ? "company_deduction" : "paymob",
      registrationRequestId: requestId,
      renewalRequestId: null,
      approvedBy: opts.reviewerName,
      approvedAt: nowIso,
    },
    originOrganizationName: originOrgName,
    isExternal: originOrgName.toLowerCase() !== orgName.toLowerCase(),
    registeredVia: "mobile_app",
    // TAS-1189: never linked to the base chain (company_chain_autolink).
    ...(req.baseChainExcluded === true ? {baseChainExcluded: true} : {}),
    ...(allKnownOrgs.length > 1 ? {allOrganizationNames: allKnownOrgs} : {}),
    approvedRequestId: requestId,
  };
}

/** pendingPlaceholderData: the full doc, 'pending', every entry 'pending', no binding. */
export function pendingPlaceholderData(full: Data): Data {
  const copy: Data = {...full};
  delete copy.approvedRequestId;
  copy.status = "pending";
  if (Array.isArray(copy.documents)) {
    copy.documents = copy.documents.map((e) =>
      e && typeof e === "object" ? {...(e as Data), documentStatus: "pending"} : e);
  }
  return copy;
}

const PROFILE_EXCLUDED = new Set([
  "status", "documents", "approvedRequestId", "profileImageUrl", "personalPhotoURL", "photoURL",
  "nationalIdFrontUrl", "nationalIdBackUrl", "receiptImageUrl",
  "profileImagePath", "nationalIdFrontPath", "nationalIdBackPath", "receiptImagePath",
  // callableFollowUpFields: the server wrote the national ID.
  "nationalId", "nationalityID",
]);

/** callableFollowUpFields: profile / subscription merge after the transaction. */
export function callableFollowUpFields(full: Data): Data {
  const out: Data = {};
  for (const [k, v] of Object.entries(full)) if (!PROFILE_EXCLUDED.has(k)) out[k] = v;
  return out;
}

/** criticalFollowUps users/{uid}: the record the delegate logs in with. */
export function delegateUserRecord(req: Data, requestId: string): Data {
  const orgUids = requestOrgUids(req);
  return {
    uid: requestId,
    fullName: req.fullName ?? "",
    phoneNumber: req.phoneNumber ?? "",
    phone: req.phoneNumber ?? "",
    role: "delegate",
    organizationUID: req.organizationUID ?? "",
    companyUID: req.companyUID ?? "",
    organizationNames: [...new Set([str(req.organizationName), ...orgUids.map((id) => chainName(req, id))]
      .filter(Boolean))],
    status: "active",
  };
}

/** Chain fields never copied from the company's record in another chain. */
const CHAIN_SPECIFIC_COMPANY_FIELDS = new Set([
  "id", "uid", "organizationUID", "organizationName", "organizationCode", "companyCodeInOrg", "status",
  "delegates", "delegatesCount", "totalApprovedDelegates", "admins", "deferredPayment", "createdAt",
  "updatedAt", "registeredVia", "registeredFromRequestId", "registeredFromOrganizationUID",
  "companyCodeInOrgPending",
]);

/** chainRecordStatus. */
export function chainRecordStatus(template: Data | null): string {
  const s = str(template?.status);
  return ["active", "Active", "approved", "Approved", "ACTIVE", "APPROVED"].includes(s) ? s : "active";
}

/** buildChainCompanyRecord (no timestamps; the caller adds them). */
export function chainCompanyRecord(p: {
  template: Data | null; companyUID: string; companyName: string; orgId: string; orgName: string;
  orgCode: string; companyCode: string | null; templateOrgId: string; requestId: string;
}): Data {
  const data: Data = {};
  if (p.template) {
    for (const [k, v] of Object.entries(p.template)) if (!CHAIN_SPECIFIC_COMPANY_FIELDS.has(k)) data[k] = v;
  }
  const name = str(p.template?.name);
  Object.assign(data, {
    id: p.companyUID,
    uid: p.companyUID,
    name: name || p.companyName,
    organizationUID: p.orgId,
    organizationName: p.orgName,
    organizationCode: p.orgCode,
    companyCodeInOrg: p.companyCode ?? "",
    status: chainRecordStatus(p.template),
    delegates: 0,
    delegatesCount: 0,
    totalApprovedDelegates: 0,
    deferredPayment: 0,
    hasDeferredPayment: p.template?.hasDeferredPayment === true,
    admins: typeof p.template?.admins === "number" ? 0 : (p.template?.admins ?? 0),
    registeredVia: "add_organization_approval",
  });
  if (!p.companyCode) data.companyCodeInOrgPending = true;
  if (p.requestId) data.registeredFromRequestId = p.requestId;
  if (p.templateOrgId) data.registeredFromOrganizationUID = p.templateOrgId;
  return data;
}

/** isHiddenChain (Fathalla's own signup chain). */
export function isHiddenChain(uid: string, name: string): boolean {
  const n = name.trim().toLowerCase();
  const u = uid.trim().toLowerCase();
  return n.includes("fathalla") || n.includes("فتح الله") || n.includes("فتح_الله") ||
    u.includes("fathalla") || u.includes("فتح_الله");
}

/** Supervisor + delegate notifications for an auto-approved delegate. */
export function approvalNotifications(req: Data, requestId: string, opts: {byCompany?: boolean} = {}): Data[] {
  const name = str(req.fullName);
  const org = str(req.organizationName);
  const base = {type: "subscription_approved", senderName: "الإدارة العامة", senderRole: "superAdmin", isRead: false};
  const out: Data[] = [];
  if (str(req.supervisorUid)) {
    out.push({
      ...base,
      delegateUid: str(req.supervisorUid),
      title: "تم اعتماد المندوب بنجاح",
      // TAS-711: a company_deduction approval is billed to the company, not paid.
      body: opts.byCompany
        ? `تم اعتماد اشتراك المندوب ${name} في ${org} بالخصم من حساب الشركة، وأصبح حسابه نشطاً الآن.`
        : `تم تأكيد الدفع واعتماد اشتراك المندوب ${name} في ${org}، وأصبح حسابه نشطاً الآن.`,
    });
  }
  out.push({
    ...base,
    delegateUid: requestId,
    title: "تم تفعيل حسابك",
    body: `تم اعتماد اشتراكك في ${org}، ويمكنك تسجيل الدخول الآن.`,
  });
  return out;
}

/**
 * TAS-921: the auto-approval may mark a receipt code approved only when no one
 * holds it yet, or when this request holds it. A code another request holds is
 * left as it is (one receipt code per system).
 */
export function canMarkReceiptApproved(exists: boolean, holderRequestId: unknown, requestId: string): boolean {
  if (!exists) return true;
  const holder = typeof holderRequestId === "string" ? holderRequestId : "";
  return holder === "" || holder === requestId;
}
