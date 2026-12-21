import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// TAS-978: the «server not reached» line for [reason] in the app
/// language. The Arabic texts are the ones `throwFirestoreFailure` /
/// `throwTimeoutFailure` put in [ServerUnreachableFailure.message].
String serverUnreachableText(
  AppLocalizations l10n,
  ServerUnreachableReason reason,
) => switch (reason) {
  ServerUnreachableReason.network => l10n.serverUnreachableNetwork,
  ServerUnreachableReason.deadline => l10n.serverUnreachableDeadline,
  ServerUnreachableReason.timeout => l10n.serverUnreachableTimeout,
};
