import {getFirestore} from "firebase-admin/firestore";
import * as functions from "firebase-functions/v1";
import {cardsFrom, companySupervisorDocs, isDenial, parseScope} from "./supervisor_cards_logic";
import {COMPANY_SUPERVISOR_ROLES} from "./branch_location_report_notify_logic";
import {callerDelegateId} from "./caller_delegate_id";

/**
 * getMySupervisorCards (TAS-55)
 *
 * The rules no longer let a delegate read the other delegate documents of
 * its company (national ID, phone, document URLs). The home screen's
 * supervisor card gets the supervisors' name, phone, email and photo from
 * here instead. Request: { organizationUID?, companyUID? } (defaults to the
 * token's orgId / companyId). Response: { supervisors: SupervisorCard[] }.
 *
 * TAS-434: the cards are the company's staff supervisors (users with a
 * company supervisor / admin role), not delegates with position Supervisor.
 *
 *   firebase deploy --project <id> --only functions:tashil-mobile-notifications:getMySupervisorCards
 */
export const getMySupervisorCards = functions
  .region("us-central1")
  .https.onCall(async (data: unknown, context) => {
    const scope = parseScope(data, context.auth?.token as Record<string, unknown> | undefined);
    if (isDenial(scope)) {
      throw new functions.https.HttpsError(scope.code, scope.message, {reason: scope.reason});
    }
    // Role filter in the query (Grok review 2): a company's users include its
    // delegates, so a limit before the role filter could drop the supervisor.
    const users = getFirestore().collection("users");
    const [byUid, byId] = await Promise.all([
      users.where("companyUID", "==", scope.companyUID)
        .where("role", "in", COMPANY_SUPERVISOR_ROLES).limit(50).get(),
      users.where("companyId", "==", scope.companyUID)
        .where("role", "in", COMPANY_SUPERVISOR_ROLES).limit(50).get(),
    ]);
    const staff = companySupervisorDocs(
      [...byUid.docs, ...byId.docs].map((d) => ({id: d.id, data: d.data()})),
    );
    const supervisors = cardsFrom(
      // TAS-28 phase 0: skip the caller's own card by its delegateId claim.
      callerDelegateId(context.auth?.uid, context.auth?.token as Record<string, unknown> | undefined),
      staff,
    ).slice(0, 20);
    return {supervisors};
  });
