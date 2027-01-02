import * as functions from "firebase-functions/v1";
import {initializeApp} from "firebase-admin/app";
import {FieldValue, getFirestore} from "firebase-admin/firestore";
import {getMessaging} from "firebase-admin/messaging";
import {photoPermissionNotifyUserIds, photoReviewNotifyTarget} from "./photo_permission_notify_logic";
import {pushDataFor} from "./notification_push_logic";
import {
  sendMulticastAndPrune,
  sendToUserTokens,
  tokensForUser,
  tokensForUsers,
  UserToken,
} from "./fcm_token_cleanup";
import {
  loadSupervisorSources,
  supervisorBroadcastCompany,
  supervisorRecipientUids,
} from "./supervisor_broadcast_push";
import {needsServerText} from "./delegate_alert_text_logic";
import {serverGeofenceText} from "./delegate_alert_text";

initializeApp();

export {onTaskCreated, onTaskUpdated} from "./task_notify";
export {onPenaltyCreated} from "./penalty_notify";
// TAS-365: delegate penalty notifications and the dispute flow.
export {onPenaltyUpdated} from "./penalty_delegate_notify";
export {respondToPenalty} from "./respond_to_penalty";
export {getTaskImage, onTaskImageFinalize} from "./task_image_access";
export {getTaskProofImage, onTaskDeleted, onTaskProofWritten} from "./task_proof_access";


/**
 * Cloud Function triggered when a new photo permission is created.
 */
export const onPhotoPermissionCreated = functions.firestore
  .document("organizations/{organizationId}/companies/{companyId}/photo_permissions/{permissionId}")
  .onCreate(async (snap, context) => {
    const permission = snap.data();
    const permissionId = context.params.permissionId;
    const organizationId = context.params.organizationId;
    const companyId = context.params.companyId;

    try {
      if (permission.status !== 'pending') {
        return null;
      }

      const usersCol = getFirestore().collection("users");
      const orgRoleQuery = usersCol
        .where("organizationUID", "==", organizationId)
        .where("role", "in", [
          "admin", "supervisor", "company-admin", "company_admin",
          "company_supervisor", "organization-admin", "organizationAdmin",
          "marketingPromotion", "marketing-promotion", "marketing_promotion",
        ])
        .get();
      const orgAdminByListQuery = usersCol
        .where("organizationUIDs", "array-contains", organizationId)
        .get();
      const globalRoleQuery = usersCol
        .where("role", "in", [
          "superAdmin", "super-admin", "super_admin",
          "technicalSupport", "technical-support", "technical_support",
        ])
        .get();
      const [orgRoleSnap, orgAdminByListSnap, globalSnap] = await Promise.all([
        orgRoleQuery, orgAdminByListQuery, globalRoleQuery,
      ]);
      const seenDocs = new Map<string, FirebaseFirestore.DocumentData & {id: string}>();
      for (const snap of [orgRoleSnap, orgAdminByListSnap, globalSnap]) {
        for (const doc of snap.docs) {
          if (!seenDocs.has(doc.id)) {
            seenDocs.set(doc.id, {id: doc.id, ...doc.data()});
          }
        }
      }

      const targetUserIds = photoPermissionNotifyUserIds(
        Array.from(seenDocs.values()),
        companyId,
        organizationId,
      );

      if (targetUserIds.length === 0) {
        console.log("No users found to notify for permission:", permissionId);
        return null;
      }

      const notificationTitle = "طلب إذن تصوير جديد";
      const notificationBody = `قام مندوب بطلب إذن تصوير في ${permission.companyName || "الشركة"}`;

      // TAS-34: chunks of 450 (a Firestore batch holds at most 500 writes).
      for (let i = 0; i < targetUserIds.length; i += 450) {
      const batch = getFirestore().batch();
      for (const userId of targetUserIds.slice(i, i + 450)) {
        const notificationRef = getFirestore().collection("notifications").doc();
        batch.set(notificationRef, {
          delegateUid: userId,
          organizationId,
          companyId,
          title: notificationTitle,
          body: notificationBody,
          type: "photo_permission",
          permissionId,
          isRead: false,
          createdAt: FieldValue.serverTimestamp(),
        });
      }

      // TAS-34: the push goes out once, from onNotificationCreated for each
      // doc above. Sending it here too delivered every alert twice.
      await batch.commit();
      }
      return null;
    } catch (error) {
      console.error("Error in onPhotoPermissionCreated:", error);
      return null;
    }
  });

/**
 * Cloud Function triggered when a photo permission is updated.
 */
export const onPhotoPermissionUpdated = functions.firestore
  .document("organizations/{organizationId}/companies/{companyId}/photo_permissions/{permissionId}")
  .onUpdate(async (change, context) => {
    const before = change.before.data();
    const after = change.after.data();
    const permissionId = context.params.permissionId;
    const organizationId = context.params.organizationId;
    const companyId = context.params.companyId;

    try {
      if (before.status === after.status) {
        return null;
      }

      // TAS-910: never a broadcast target (all, supervisor_*, phone_*, roles).
      const requestedBy = photoReviewNotifyTarget(after.requestedBy);
      if (!requestedBy) {
        if (after.requestedBy) {
          console.warn("onPhotoPermissionUpdated: requestedBy is a broadcast form, no notification", {
            organizationId, companyId, permissionId,
          });
        }
        return null;
      }

      let notificationTitle = "تحديث إذن التصوير";
      let notificationBody = `تم تحديث حالة إذن التصوير لشركة ${after.companyName || ""}`;

      if (after.status === "approved") {
        notificationTitle = "تمت الموافقة على إذن التصوير";
        notificationBody = `تمت الموافقة على إذن التصوير لشركة ${after.companyName || ""}`;
      } else if (after.status === "rejected") {
        notificationTitle = "تم رفض إذن التصوير";
        notificationBody = `تم رفض طلب إذن التصوير لشركة ${after.companyName || ""}`;
      }

      const batch = getFirestore().batch();
      
      const notificationRef = getFirestore().collection("notifications").doc();
      batch.set(notificationRef, {
        delegateUid: requestedBy,
        organizationId,
        companyId,
        title: notificationTitle,
        body: notificationBody,
        type: "photo_permission",
        permissionId,
        isRead: false,
        createdAt: FieldValue.serverTimestamp(),
      });

      // TAS-34: pushed once by onNotificationCreated.
      await batch.commit();
      return null;
    } catch (error) {
      console.error("Error in onPhotoPermissionUpdated:", error);
      return null;
    }
  });

/**
 * Cloud Function triggered when any new notification is created in Firestore.
 * Automatically dispatches FCM push notifications to target device(s) or FCM topic.
 */
export const onNotificationCreated = functions.firestore
  .document("notifications/{notificationId}")
  .onCreate(async (snap, context) => {
    const notification = snap.data();
    const { delegateUid, organizationId, companyId, type, phoneNumber, taskId } = notification;
    let { title, body } = notification;
    // organizationId / companyId / type / taskId are still read below for
    // the broadcast branches; single-recipient data comes from pushDataFor.

    // TAS-1066: a delegate's geofence alert gets the server's words, never
    // the phone's (a modified app could fake the fake-GPS warning).
    if (needsServerText(notification)) {
      const text = await serverGeofenceText(getFirestore(), snap.ref, notification);
      title = text.title;
      body = text.body;
    }

    if (!title || !body) return null;

    try {
      if (delegateUid === "all") {
        // Broadcast push notification to topic 'app_updates'
        await getMessaging().send({
          topic: "app_updates",
          notification: { title, body },
          android: {
            priority: "high",
            notification: {
              channelId: "task_notifications",
              sound: "default",
            },
          },
          apns: {
            payload: {
              aps: {
                sound: "default",
                badge: 1,
              },
            },
          },
          data: {
            type: type || "support_broadcast",
            organizationId: organizationId || "",
            companyId: companyId || "",
            taskId: taskId || "",
          },
        });
        console.log("Successfully sent broadcast push notification to FCM topic 'app_updates'");
      } else if (supervisorBroadcastCompany(delegateUid)) {
        // TAS-211: one broadcast doc for the company's supervisors; push to
        // each supervisor's / company admin's own token.
        const co = supervisorBroadcastCompany(delegateUid);
        const org = String(organizationId || notification.organizationUID || "").trim();
        const db = getFirestore();
        const uids = supervisorRecipientUids(await loadSupervisorSources(db, co));
        const recipients = await tokensForUsers(db, uids);
        if (recipients.length > 0) {
          await sendMulticastAndPrune(db, getMessaging(), recipients, {
            notification: {title, body},
            android: {
              priority: "high",
              notification: {channelId: "task_notifications", sound: "default"},
            },
            apns: {payload: {aps: {sound: "default", badge: 1}}},
            data: {
              type: type || "supervisor_alert",
              organizationId: org,
              companyId: companyId || co,
              taskId: taskId || "",
            },
          });
        }
        console.log(`Supervisor broadcast push: ${recipients.length} tokens for ${uids.length} recipients`);
      } else if (delegateUid) {
        let recipientUid = delegateUid;

        // Try direct token lookup (TAS-258: all devices + legacy doc)
        let targets: UserToken[] = await tokensForUser(getFirestore(), recipientUid);

        // If not found and phone number is provided or delegateUid is phone-based, resolve user
        if (targets.length === 0 && (phoneNumber || recipientUid.startsWith("phone_"))) {
          const rawPhone = phoneNumber || recipientUid.replace("phone_", "");
          const cleanPhone = rawPhone.replace(/\D/g, "");

          const usersSnap = await getFirestore()
            .collection("users")
            .where("phone", "==", rawPhone)
            .limit(1)
            .get();

          if (!usersSnap.empty) {
            recipientUid = usersSnap.docs[0].id;
            targets = await tokensForUser(getFirestore(), recipientUid);
          } else if (cleanPhone.length >= 9) {
            const delegatesSnap = await getFirestore()
              .collectionGroup("delegates")
              .where("phone", "==", rawPhone)
              .limit(1)
              .get();

            if (!delegatesSnap.empty) {
              recipientUid = delegatesSnap.docs[0].data().uid || delegatesSnap.docs[0].id;
              targets = await tokensForUser(getFirestore(), recipientUid);
            }
          }
        }

        if (targets.length > 0) {
          const delivered = await sendToUserTokens(getFirestore(), getMessaging(), targets, {
            notification: { title, body },
            android: {
              priority: "high",
              notification: {
                channelId: "task_notifications",
                sound: "default",
              },
            },
            apns: {
              payload: {
                aps: {
                  sound: "default",
                  badge: 1,
                },
              },
            },
            data: pushDataFor(notification, "support_alert"),
          });
          if (delivered) console.log(`Successfully sent FCM push notification to delegate ${recipientUid} (${delivered}/${targets.length} devices)`);
        } else {
          console.log(`No active FCM token found for recipient ${recipientUid}`);
        }
      }
      return null;
    } catch (error) {
      console.error("Error in onNotificationCreated FCM push function:", error);
      return null;
    }
  });

export {delegateLoginV2} from "./delegate_login";
// TAS-807: the super admin signs a delegate out of every chain.
export {forceLogoutDelegatePerson} from "./force_logout_person";
export {onDelegateLinkDeleted} from "./delegate_link_deleted";
export {confirmDelegateOtp} from "./confirm_delegate_otp";
export {staffPhoneLookup} from "./staff_phone_lookup";
export {listGlobalNotifyStaff} from "./list_global_notify_staff";
export {sendStaffNotification} from "./send_staff_notification";
export {updateOwnStaffContact} from "./staff_contact";

export {createStaffUser, resendStaffSetupLink, claimInvite, registerInvitedAdmin} from "./staff_accounts";
export {syncStaffClaimsOnUserWrite} from "./staff_claims_sync";
export {
  sendStaffPasswordSetupEmail,
  requestStaffPasswordReset,
  completeStaffPasswordSetup,
  completePhonePasswordReset,
} from "./staff_password_email";
export {requestInviteCode, sendOutboundMessage} from "./phone_invites";
export {checkDelegateDuplicate} from "./check_delegate_duplicate";
export {
  editDelegateProfile,
  submitNationalIdUpdate,
  reviewNationalIdUpdate,
} from "./delegate_profile_edit";


// Delegate subscriptions: period-end suspension (daily, Cairo time). Paymob
// hooks (quoteSubscriptionRequest / applyVerifiedSubscriptionPayment) are
// library functions for Engineering's Paymob webhook, not deployed endpoints.
export {stampDelegateSource} from "./stamp_delegate_source";
export {setDelegateHold} from "./set_delegate_hold";
export {supervisorReuploadDelegateDocument} from "./supervisor_delegate_doc_reupload";
export {privilegedReuploadDelegateDocument} from "./privileged_delegate_doc_reupload";
export {reviewDocReuploadRequest, remindPendingDocReuploads} from "./doc_reupload_request";
export {onDelegateDirectDocWrite} from "./direct_doc_write";
export {approveDelegateDocuments} from "./approve_delegate_documents";
// TAS-666: delete_delegate requests decided on the server.
export {approveDelegateDeleteRequest, onDeleteDelegateRequestCreated} from "./delete_delegate_request";
// TAS-1020: a chain admin's direct delete removes the delegate from every chain of the company.
export {deleteDelegateFromAllChains} from "./delete_delegate_all_chains";
// TAS-711: «يخصم من الشركة» (super admin approval + the company balance).
export {approveCompanyDeductionRequest, settleCompanyBalance} from "./company_deduction";
// TAS-984: the super admin's «محتاج مراجعة» queue in the subscription financial report.
export {listNeedsReviewRequests, resolveNeedsReviewRequest} from "./needs_review";
export {getCompanySubscriptionTerms, verifyFreeChainRequest} from "./free_chain";
export {ensureStorageUploadIntent} from "./storage_upload_intent";
export {
  syncDelegateFolderReaders, syncRequestFolderReaders, syncFreeChainFolderReaders, processStorageReaderJob,
} from "./storage_folder_readers";
export {startBillingCycle} from "./start_billing_cycle";
export {countBilledDelegateActivation} from "./billing_counter";
export {auditDelegateHoldShadow} from "./holds_shadow";
export {auditDelegateRequestOrgs} from "./request_org_company_check";
export {auditDelegateCreateOrgs} from "./request_org_company_check";
export {
  autoLinkOnCompanyJoin,
  autoLinkOnDelegateWrite,
  autoLinkOnUserStatus,
  reconcileCompanyChainLinksDaily,
} from "./company_chain_autolink";
export {onCompanyChainRequestApproved} from "./company_chain_request_admin";
export {
  enforceSingleDelegatePublicId,
  enforceSingleDelegatePublicIdOnUser,
} from "./delegate_public_id";
export {suspendExpiredSubscriptions} from "./subscription_schedule";
export {
  expireAbandonedSubscriptionRenewals,
  finalizeSubscriptionRenewalOnStatus,
  reconcileSubscriptionPaymentsScheduled,
  remindSupervisorsBeforeSubscriptionPeriodEnd,
} from "./subscription_schedule";
export {
  createSubscriptionCheckout,
  previewSubscriptionQuote,
  reconcileSubscriptionPayments,
  paymobSubscriptionWebhook,
} from "./paymob_subscription";
export {getMySupervisorCards} from "./supervisor_cards";
export {createSupervisorPenalty} from "./supervisor_penalty";
export {onDelegateTrackingWritten} from "./delegate_tracking_verify";
export {onDeviceUnbindRequestCreated} from "./device_unbind_notify";
export {onAttendanceLogWritten, onOrgAttendanceLogWritten} from "./attendance_verify";
export {markForgottenAttendance} from "./attendance_forgotten";
export {remindPendingLeaves} from "./leave_reminders";
export {onLeaveRequestDecided, onUnbindRequestDecided} from "./request_decision_notify";
export {onFathallaRequestDecided} from "./fathalla_request_notify";
export {onHelpVideosWritten} from "./help_videos_notify";
export {onBranchLocationReportWritten} from "./branch_location_report_notify";
export {delegateCheckIn, delegateCheckOut, branchAttendanceQr} from "./attendance_callables";
export {requestPhotoPermission} from "./photo_permission_request";
export {hrAddManualAttendance} from "./hr_manual_attendance";
export {
  cancelAttendanceRegularization,
  reviewAttendanceRegularization,
  submitAttendanceRegularization,
} from "./attendance_regularization";
export {requestDelegatePhoneChange, confirmDelegatePhoneChange} from "./delegate_phone_change";
export {onDelegateStatsWrite} from "./delegate_stats";
