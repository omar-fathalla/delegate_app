import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-933: the reason dialog for rejecting a delegate document (super admin
/// and technical support). «Reject» stays disabled until a reason is written,
/// so an empty reason no longer closes the dialog silently (the server
/// refuses it anyway with `rejection_reason_required`). Pops the trimmed
/// reason, or null on cancel.
class DocRejectReasonDialog extends StatefulWidget {
  const DocRejectReasonDialog({super.key});

  static const fieldKey = ValueKey('doc-reject-reason-field');
  static const confirmKey = ValueKey('doc-reject-reason-confirm');

  @override
  State<DocRejectReasonDialog> createState() => _DocRejectReasonDialogState();
}

class _DocRejectReasonDialogState extends State<DocRejectReasonDialog> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  bool get _ok => _controller.text.trim().isNotEmpty;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AlertDialog(
      title: Text(l10n.rejectionReason),
      content: TextField(
        key: DocRejectReasonDialog.fieldKey,
        controller: _controller,
        autofocus: true,
        maxLines: 3,
        maxLength: 500,
        onChanged: (_) => setState(() {}),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancel),
        ),
        TextButton(
          key: DocRejectReasonDialog.confirmKey,
          onPressed: _ok
              ? () => Navigator.pop(context, _controller.text.trim())
              : null,
          child: Text(l10n.profileDocReject),
        ),
      ],
    );
  }
}

/// TAS-933: shown on a document card whose image failed to load, in the app
/// language (it was hard-coded Arabic «فشل التحميل»).
class DocImageLoadError extends StatelessWidget {
  const DocImageLoadError({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Container(
      color: colorScheme.surfaceContainerHighest,
      padding: const EdgeInsetsDirectional.all(TashilSpacing.xs),
      alignment: AlignmentDirectional.center,
      // Large text on a short thumbnail scales down instead of overflowing.
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.broken_image_outlined,
              size: 32,
              color: colorScheme.onSurfaceVariant,
            ),
            const SizedBox(height: TashilSpacing.xs),
            Text(
              AppLocalizations.of(context)!.imageLoadFailed,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
