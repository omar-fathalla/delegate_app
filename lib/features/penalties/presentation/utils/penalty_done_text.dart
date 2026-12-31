import 'package:delegate_app/features/penalties/presentation/bloc/penalty_state.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// The text of a finished penalty action, in the app language.
String penaltyDoneText(AppLocalizations l10n, PenaltyActionSuccessState state) {
  // The penalty is saved even when an attachment fails: a plain success hid
  // the missing evidence (TAS-1164).
  if (state.failedUploads > 0) {
    return l10n.penSavedUploadsFailed(state.failedUploads);
  }
  return switch (state.done) {
    PenaltyDone.created => l10n.penCreatedDone,
    PenaltyDone.updated => l10n.penUpdatedDone,
    PenaltyDone.statusUpdated => l10n.penStatusUpdatedDone,
    PenaltyDone.deleted => l10n.penDeletedDone,
    null => state.message,
  };
}
