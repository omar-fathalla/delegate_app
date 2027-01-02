/**
 * getBranchStampMap (TAS-1187): the streets around a branch, for the stamp
 * on a delegate's photo.
 *
 * Geoapify takes about 30 s for a new place, so each picture is asked for
 * once and kept in Storage. Only the branch's place is sent to it, never the
 * delegate's, and its key stays on the server.
 *
 * Callers: members of the branch's chain (claims, or delegate_memberships
 * for chains that do not fit in them) and global staff.
 *
 * The secret must exist before deploy:
 *   firebase functions:secrets:set GEOAPIFY_KEY --project <project>
 */
import {getApps, initializeApp} from "firebase-admin/app";
import {getFirestore} from "firebase-admin/firestore";
import {getStorage} from "firebase-admin/storage";
import {defineSecret} from "firebase-functions/params";
import * as functions from "firebase-functions/v1";
import {tokenOrgIds} from "./attendance_callables_logic";
import {
  geoapifyUrl,
  isMapPicture,
  mapSpotOf,
  parseStampMapRequest,
} from "./branch_stamp_map_logic";
import {callerDelegateId} from "./caller_delegate_id";
import {canonicalStaffRole} from "./staff_claims_sync_logic";

if (getApps().length === 0) initializeApp();

export const GEOAPIFY_KEY = defineSecret("GEOAPIFY_KEY");

const GLOBAL_ROLES = new Set(["super-admin", "technical_support"]);
const FETCH_TIMEOUT_MS = 50_000;

function fail(code: functions.https.FunctionsErrorCode, reason: string): never {
  throw new functions.https.HttpsError(code, reason, {reason});
}

async function mayUseChain(
  db: FirebaseFirestore.Firestore,
  uid: string,
  token: Record<string, unknown>,
  organizationId: string,
): Promise<boolean> {
  if (tokenOrgIds(token).includes(organizationId)) return true;
  if (GLOBAL_ROLES.has(String(canonicalStaffRole(token.role)))) return true;
  if (token.role !== "delegate") return false;
  const m = await db.collection("delegate_memberships").doc(callerDelegateId(uid, token)).get();
  const orgIds = m.data()?.orgIds;
  return Array.isArray(orgIds) && orgIds.includes(organizationId);
}

/** The picture from Geoapify; the error never holds the address or key. */
async function askGeoapify(url: string): Promise<Buffer> {
  let status = "no answer";
  try {
    const r = await fetch(url, {signal: AbortSignal.timeout(FETCH_TIMEOUT_MS)});
    status = String(r.status);
    const body = Buffer.from(await r.arrayBuffer());
    if (r.ok && isMapPicture(body)) return body;
  } catch {
    // reported below
  }
  functions.logger.warn("getBranchStampMap: no map from the provider", {status});
  return fail("unavailable", "map_unavailable");
}

export const getBranchStampMap = functions
  .region("us-central1")
  .runWith({timeoutSeconds: 60, memory: "256MB", secrets: [GEOAPIFY_KEY]})
  .https.onCall(async (data: unknown, context) => {
    if (!context.auth || context.auth.token.firebase?.sign_in_provider === "anonymous") {
      fail("unauthenticated", "sign_in_required");
    }
    const input = parseStampMapRequest(data);
    if (!input) fail("invalid-argument", "branch_required");
    const {organizationId, branchId} = input;
    const db = getFirestore();
    const token = context.auth.token as unknown as Record<string, unknown>;
    if (!await mayUseChain(db, context.auth.uid, token, organizationId)) {
      fail("permission-denied", "not_allowed");
    }

    // The nested branch may be a stub without a position (TAS-416): then the
    // root one is used, only when it belongs to the same chain.
    const nested = await db.collection("organizations").doc(organizationId)
      .collection("branches").doc(branchId).get();
    let spot = mapSpotOf(nested.data());
    if (!spot) {
      const root = (await db.collection("branches").doc(branchId).get()).data();
      if (root?.organizationUID === organizationId) spot = mapSpotOf(root);
    }
    if (!spot) return {map: null};

    const file = getStorage().bucket().file(spot.path);
    let picture: Buffer;
    if ((await file.exists())[0]) {
      picture = (await file.download())[0];
    } else {
      const key = GEOAPIFY_KEY.value().trim();
      if (!key) fail("failed-precondition", "map_not_configured");
      picture = await askGeoapify(geoapifyUrl(spot, key));
      await file.save(picture, {contentType: "image/png", resumable: false});
    }
    return {
      map: {
        latitude: spot.latitude,
        longitude: spot.longitude,
        data: picture.toString("base64"),
      },
    };
  });
