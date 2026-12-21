import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/server_unreachable_text.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-990: the snackbar text for a photo permission action, in the app
/// language. The Arabic texts are the ones the bloc used to send.
String photoPermissionActionText(
  AppLocalizations l10n,
  PhotoPermissionActionResult result,
) => switch (result) {
  PhotoPermissionActionResult.requested => l10n.photoReqSent,
  PhotoPermissionActionResult.approvedActive => l10n.ppActionApprovedActive,
  PhotoPermissionActionResult.approvedWaitingSupervisor =>
    l10n.ppActionApprovedWaiting,
  PhotoPermissionActionResult.rejected => l10n.ppActionRejected,
  PhotoPermissionActionResult.enabled => l10n.ppActionEnabled,
  PhotoPermissionActionResult.paused => l10n.ppActionPaused,
  PhotoPermissionActionResult.photoDeleted => l10n.ppActionPhotoDeleted,
  PhotoPermissionActionResult.permissionDeleted =>
    l10n.ppActionPermissionDeleted,
  PhotoPermissionActionResult.branchesUpdated => l10n.ppActionBranchesUpdated,
  PhotoPermissionActionResult.datesUpdated => l10n.ppActionDatesUpdated,
};

/// TAS-1065: the snackbar text for a failed action, in the app language.
/// [PhotoPermissionActionFailure.action] picks a translated line; TAS-978:
/// a failure that did not reach the server shows the network line; else
/// the failure's own message is kept.
String photoPermissionActionFailureText(
  AppLocalizations l10n,
  PhotoPermissionActionFailure state,
) => switch ((state.action, state.unreachable)) {
  (PhotoPermissionActionResult.permissionDeleted, _) =>
    l10n.ppActionPermissionDeleteFailed,
  (_, final ServerUnreachableReason reason) => serverUnreachableText(
    l10n,
    reason,
  ),
  _ => state.message,
};
