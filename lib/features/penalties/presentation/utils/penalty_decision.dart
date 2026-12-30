import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// What [user] may decide on [penalty] now: the status an approval and a
/// rejection give it, or null.
({PenaltyStatus approve, PenaltyStatus reject})? penaltyDecisionFor(
  PenaltyEntity penalty,
  Delegate? user,
) {
  final status = penalty.status;
  switch (user?.role) {
    // Phase 1: branches marketing manager.
    case UserRole.branchesMarketingManager
        when status == PenaltyStatus.pendingBranchesMarketing:
      return (
        approve: penalty.fineAmount <= 1000.0
            ? PenaltyStatus.issued
            : PenaltyStatus.pendingGeneralManager,
        reject: PenaltyStatus.rejectedByBranchesMarketing,
      );
    // Phase 2: general manager / super admin.
    case UserRole.organizationAdmin ||
            UserRole.superAdmin ||
            UserRole.technicalSupport
        when status == PenaltyStatus.pendingGeneralManager ||
            status == PenaltyStatus.pendingBranchesMarketing:
      return (
        approve: PenaltyStatus.issued,
        reject: PenaltyStatus.rejectedByGeneralManager,
      );
    default:
      return null;
  }
}

/// Asks why a penalty is rejected. Null when the person cancels.
Future<String?> showPenaltyRejectionDialog(BuildContext context) {
  final l10n = AppLocalizations.of(context)!;
  final controller = TextEditingController();
  // TAS-357 (C-27): kit dialog, text buttons, confirm last.
  return showTashilDialog<String>(
    context: context,
    builder: (dialog) => AlertDialog(
      title: Text(l10n.rejectionReason),
      content: TextField(
        controller: controller,
        maxLines: 3,
        decoration: InputDecoration(
          hintText: l10n.rejectionReasonHint,
          border: const OutlineInputBorder(),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialog),
          child: Text(l10n.cancel),
        ),
        // TAS-1141: the reason is required, so confirm stays off until written.
        ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (_, value, child) {
            final reason = value.text.trim();
            return TextButton(
              onPressed: reason.isEmpty
                  ? null
                  : () => Navigator.pop(dialog, reason),
              child: child!,
            );
          },
          child: Text(l10n.confirmRejection),
        ),
      ],
    ),
  );
}
