import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/core/widgets/m3/m3_expressive.dart';
import 'package:delegate_app/core/widgets/app_avatar.dart';
import 'package:delegate_app/core/widgets/app_snack_bar.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';

/// Modal bottom sheet allowing a company supervisor to request deletion
/// of a non-Fathalla delegate. The request is sent to the Super Admin for approval.
class DeleteDelegateRequestSheet extends StatefulWidget {
  final Delegate delegate;
  final Delegate supervisor;

  const DeleteDelegateRequestSheet({
    super.key,
    required this.delegate,
    required this.supervisor,
  });

  static Future<bool?> show(
    BuildContext context, {
    required Delegate delegate,
    required Delegate supervisor,
  }) {
    final isDesktop = MediaQuery.of(context).size.width > 768;
    if (isDesktop) {
      return showDialog<bool>(
        context: context,
        builder: (_) => Dialog(
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: DeleteDelegateRequestSheet(
              delegate: delegate,
              supervisor: supervisor,
            ),
          ),
        ),
      );
    }

    return showModalBottomSheet<bool>(
      context: context,
      sheetAnimationStyle: m3SheetAnimation,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => DeleteDelegateRequestSheet(
        delegate: delegate,
        supervisor: supervisor,
      ),
    );
  }

  @override
  State<DeleteDelegateRequestSheet> createState() =>
      _DeleteDelegateRequestSheetState();
}

class _DeleteDelegateRequestSheetState
    extends State<DeleteDelegateRequestSheet> {
  final TextEditingController _reasonController = TextEditingController();
  bool _isSubmitting = false;

  /// A refusal shown inside the sheet, above the buttons (TAS-1053). A
  /// SnackBar would land on the page Scaffold behind the modal barrier.
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    super.dispose();
  }

  Future<void> _submitRequest() async {
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    final repo = sl<DelegateSubscriptionRepository>();

    final result = await repo.submitDeleteDelegateRequest(
      supervisorUid: widget.supervisor.uid,
      supervisorName: widget.supervisor.fullName,
      supervisorPhone: widget.supervisor.phoneNumber,
      delegate: widget.delegate,
      reason: _reasonController.text.trim(),
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    result.fold(
      (failure) => setState(() => _error = failure.message),
      (requestId) {
        final sent = AppLocalizations.of(context)!.delDlgSent;
        Navigator.of(context).pop(true);
        AppSnackBar.showSuccess(context, sent);
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final isDesktop = MediaQuery.of(context).size.width > 768;
    final delegate = widget.delegate;

    return SingleChildScrollView(
      padding: EdgeInsetsDirectional.fromSTEB(
        TashilSpacing.xl,
        isDesktop ? TashilSpacing.xl : 0,
        TashilSpacing.xl,
        (isDesktop ? 0 : MediaQuery.of(context).viewInsets.bottom) +
            TashilSpacing.xl,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: TashilSpacing.lg,
        children: [
          // Header: icon on primary (TAS-384), title and subtitle.
          Row(
            spacing: TashilSpacing.md,
            children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: colorScheme.primary,
                foregroundColor: colorScheme.onPrimary,
                child: const Icon(Icons.person_remove_rounded),
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: TashilSpacing.xs,
                  children: [
                    Text(
                      l10n.delDlgTitle,
                      style: textTheme.titleMedium?.copyWith(
                        color: colorScheme.onSurface,
                      ),
                    ),
                    Text(
                      l10n.delDlgSubtitle,
                      style: textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          // The delegate the request is about.
          Card.filled(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(TashilSpacing.md),
              child: Row(
                spacing: TashilSpacing.md,
                children: [
                  AppAvatar(
                    imageUrl: delegate.personalPhotoUrl,
                    fallbackText: delegate.firstName,
                    radius: 22,
                    backgroundColor: colorScheme.primary,
                    foregroundColor: colorScheme.onPrimary,
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: TashilSpacing.xs,
                      children: [
                        Text(
                          delegate.fullName,
                          style: textTheme.titleSmall?.copyWith(
                            color: colorScheme.onSurface,
                          ),
                        ),
                        Text(
                          '${delegate.companyName} • ${delegate.organizationName}',
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (delegate.phoneNumber.isNotEmpty)
                          Text(
                            Bidi.ltr(delegate.phoneNumber),
                            style: textTheme.labelSmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // Who decides: an icon + text note, not a coloured banner.
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: TashilSpacing.sm,
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 18,
                color: colorScheme.onSurfaceVariant,
              ),
              Expanded(
                child: Text(
                  l10n.delDlgInfo,
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),

          // Optional reason.
          TashilTextField(
            label: l10n.delDlgReasonLabel,
            supportingText: l10n.delDlgReasonHint,
            controller: _reasonController,
            lines: TextFieldLines.multi,
            maxLines: 3,
            enabled: !_isSubmitting,
          ),

          if (_error != null)
            Text(
              _error!,
              key: const Key('delete_request_error'),
              style: textTheme.bodyMedium?.copyWith(color: colorScheme.error),
            ),

          // Cancel (text) and send (the one filled button), at the end.
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            spacing: TashilSpacing.sm,
            children: [
              TextButton(
                onPressed: _isSubmitting
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: Text(l10n.cancel),
              ),
              Flexible(
                child: FilledButton.icon(
                  key: const ValueKey('delete_request_submit'),
                  onPressed: _isSubmitting ? null : _submitRequest,
                  icon: _isSubmitting
                      ? const SizedBox.square(
                          dimension: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                  label: Text(
                    l10n.delDlgSubmit,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
