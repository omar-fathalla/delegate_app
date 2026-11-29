import 'package:material_ui/material_ui.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:delegate_app/core/widgets/m3/m3_expressive.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// Message 3.16 (TAS-361 / TAS-456): a check-out away from the branch is
/// never refused. The delegate confirms, the server records it and marks it
/// `checkOutOutsideBranch` for the supervisor. Returns true to proceed.
Future<bool> confirmCheckOutOutsideBranch(
  BuildContext context, {
  required double? distanceMeters,
}) async {
  final meters = (distanceMeters != null && distanceMeters.isFinite)
      ? distanceMeters.round()
      : null;
  final confirmed = await showModalBottomSheet<bool>(
    context: context,
    sheetAnimationStyle: m3SheetAnimation,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => OutsideCheckOutConfirmSheet(meters: meters),
  );
  return confirmed == true;
}

class OutsideCheckOutConfirmSheet extends StatelessWidget {
  const OutsideCheckOutConfirmSheet({super.key, required this.meters});

  /// Distance to the branch in whole meters, or null when unknown.
  final int? meters;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final m = meters;
    return SingleChildScrollView(
      padding: const EdgeInsetsDirectional.fromSTEB(24, 0, 24, 24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Icon(Symbols.wrong_location_rounded, size: 32, color: cs.primary),
          const SizedBox(height: 16),
          Text(
            l10n.attOutsideCheckOutTitle,
            textAlign: TextAlign.center,
            style: tt.titleLarge?.copyWith(color: cs.onSurface),
          ),
          const SizedBox(height: 8),
          Text(
            m == null
                ? l10n.attOutsideCheckOutBodyNoDistance
                : l10n.attOutsideCheckOutBody(m),
            textAlign: TextAlign.center,
            style: tt.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          FilledButton(
            key: const Key('outsideCheckOutConfirm'),
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(l10n.attOutsideCheckOutConfirm),
          ),
          const SizedBox(height: 8),
          TextButton(
            key: const Key('outsideCheckOutCancel'),
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(l10n.attOutsideCheckOutCancel),
          ),
        ],
      ),
    );
  }
}
