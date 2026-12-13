import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Button labels for device unbind requests (TAS-153).
///
/// The «فك الأجهزة» page and the device binding section of the security
/// audit use these on web and mobile, so an approve or reject button reads
/// the same in every place a request appears (owner decision, TAS-153).
/// TAS-775: the labels follow the app language; the Arabic values are the
/// same as before.
final class DeviceUnbindLabels {
  const DeviceUnbindLabels(this._l10n);

  /// Labels in the language of [context].
  factory DeviceUnbindLabels.of(BuildContext context) =>
      DeviceUnbindLabels(AppLocalizations.of(context)!);

  final AppLocalizations _l10n;

  /// Approve a pending request and unlock the old device.
  String get approve => _l10n.duApprove;

  /// Reject a pending request.
  String get reject => _l10n.duReject;

  /// Confirm button of the reject dialog.
  String get confirmReject => _l10n.duConfirmReject;

  /// Title of the approve confirmation.
  String get approveTitle => _l10n.duApproveTitle;

  /// Title of the reject confirmation.
  String get rejectTitle => _l10n.duRejectTitle;

  /// Cancel button of both confirmations.
  String get cancel => _l10n.duCancel;

  /// TAS-545: approve or reject on a request that is no longer pending.
  String get requestClosed => _l10n.duRequestClosed;

  /// TAS-545: status of a request the server closed after a bind.
  String get statusCancelled => _l10n.duStatusCancelled;
}
