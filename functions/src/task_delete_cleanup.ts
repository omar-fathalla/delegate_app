/**
 * Clean-up after a task is deleted (TAS-533). Used by onTaskDeleted in
 * task_proof_access.ts. Each step is separate so one failing does not stop
 * the other.
 */
import type * as admin from "firebase-admin";
import {taskProofPathsFrom} from "./task_proof_access_logic";

export const NOTIFICATION_PAGE = 400;

type Warn = (msg: string, data?: Record<string, unknown>) => void;

/**
 * Deletes every notification of this task in this organization (any type,
 * read or not), in pages, until none is left. `notifications` is a root
 * collection, so the organizationId filter keeps another chain's
 * notification with the same taskId. Equality filters only: no composite
 * index needed. Safe to run twice. Returns the number deleted.
 */
export async function deleteTaskNotifications(
  db: admin.firestore.Firestore,
  orgId: string,
  taskId: string,
  pageSize: number = NOTIFICATION_PAGE,
): Promise<number> {
  if (!orgId || !taskId) return 0;
  const query = db.collection("notifications")
    .where("organizationId", "==", orgId)
    .where("taskId", "==", taskId)
    .limit(pageSize);
  let deleted = 0;
  for (;;) {
    const page = await query.get();
    if (page.empty) return deleted;
    const batch = db.batch();
    for (const doc of page.docs) batch.delete(doc.ref);
    await batch.commit();
    deleted += page.size;
  }
}

/**
 * Deletes the task's proofs docs and their files. The bucket is only
 * asked for when there are proofs. A failed file or doc delete is logged
 * (the error only: paths and doc ids hold the delegate uid) and skipped.
 * Returns the number of proofs docs seen.
 */
export async function deleteTaskProofs(
  taskRef: admin.firestore.DocumentReference,
  getBucket: () => {file: (path: string) => {delete: () => Promise<unknown>}},
  warn: Warn,
): Promise<number> {
  const proofs = await taskRef.collection("proofs").get();
  if (proofs.empty) return 0;
  const bucket = getBucket();
  for (const doc of proofs.docs) {
    for (const path of taskProofPathsFrom((doc.data() || {}).imagePaths)) {
      try {
        await bucket.file(path).delete();
      } catch (err) {
        warn("proof file delete failed", {err: String(err)});
      }
    }
    try {
      await doc.ref.delete();
    } catch (err) {
      warn("proof doc delete failed", {err: String(err)});
    }
  }
  return proofs.size;
}
