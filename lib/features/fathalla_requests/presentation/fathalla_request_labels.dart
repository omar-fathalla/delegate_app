import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

FathallaRequestContext fathallaContextOf(
  Delegate supervisor,
  BaseChain chain,
) => FathallaRequestContext(
  organizationUID: chain.uid,
  organizationName: chain.name,
  companyUID: supervisor.companyUID,
  companyName: supervisor.companyName,
  companyType: null,
  staffUid: supervisor.uid,
  staffName: supervisor.fullName,
);

String fathallaActionLabel(AppLocalizations l, FathallaAction? a) =>
    switch (a) {
      FathallaAction.create => l.fatActionCreate,
      FathallaAction.update => l.fatActionUpdate,
      FathallaAction.suspend => l.fatActionSuspend,
      FathallaAction.activate => l.fatActionActivate,
      FathallaAction.delete => l.fatActionDelete,
      FathallaAction.newCard => l.fatActionNewCard,
      FathallaAction.lostCard => l.fatActionLostCard,
      null => l.fatActionOther,
    };

IconData fathallaActionIcon(FathallaAction? a) => switch (a) {
  FathallaAction.create => Icons.person_add_rounded,
  FathallaAction.update => Icons.edit_rounded,
  FathallaAction.suspend => Icons.pause_circle_rounded,
  FathallaAction.activate => Icons.play_circle_rounded,
  FathallaAction.delete => Icons.person_remove_rounded,
  FathallaAction.newCard => Icons.badge_rounded,
  FathallaAction.lostCard => Icons.credit_card_off_rounded,
  null => Icons.inbox_rounded,
};

String fathallaStatusLabel(AppLocalizations l, FathallaRequestStatus? s) =>
    switch (s) {
      FathallaRequestStatus.pending => l.fatStatusPending,
      FathallaRequestStatus.actionRequired => l.fatStatusFix,
      FathallaRequestStatus.approved => l.fatStatusApproved,
      FathallaRequestStatus.rejected => l.fatStatusRejected,
      FathallaRequestStatus.cancelled => l.fatStatusCancelled,
      null => l.fatStatusOther,
    };

class FathallaStatusPill extends StatelessWidget {
  const FathallaStatusPill(this.status, {super.key});

  final FathallaRequestStatus? status;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final sem = TashilSemanticColors.of(context);
    final (container, onContainer) = switch (status) {
      FathallaRequestStatus.actionRequired => (
        sem.warningContainer,
        sem.onWarningContainer,
      ),
      FathallaRequestStatus.approved => (
        sem.successContainer,
        sem.onSuccessContainer,
      ),
      FathallaRequestStatus.rejected => (
        cs.errorContainer,
        cs.onErrorContainer,
      ),
      FathallaRequestStatus.pending => (
        cs.secondaryContainer,
        cs.onSecondaryContainer,
      ),
      _ => (cs.surfaceContainerHighest, cs.onSurfaceVariant),
    };
    return SummaryLabel(
      fathallaStatusLabel(AppLocalizations.of(context)!, status),
      container: container,
      onContainer: onContainer,
    );
  }
}
