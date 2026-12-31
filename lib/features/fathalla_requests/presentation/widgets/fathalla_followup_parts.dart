import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_failure_text.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_inner_page.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// Runs a send or a cancel; shows [done] or the reason it failed. A [job] that
/// answers true found the request already sent by an earlier try.
Future<bool> runFathallaJob(
  BuildContext context, {
  required String done,
  required Future<Object?> Function() job,
}) async {
  final l = AppLocalizations.of(context)!;
  ScaffoldMessenger.of(context).hideCurrentSnackBar();
  try {
    final earlier = await job() == true;
    if (context.mounted) {
      showTashilSnackBar(context, earlier ? l.fatSentEarlier : done);
    }
    return true;
  } on SubscriptionSubmitFailure catch (f) {
    if (context.mounted) {
      showTashilSnackBar(context, fathallaFollowupFailureText(l, f));
    }
    return false;
  }
}

Future<bool> confirmFathalla(
  BuildContext context, {
  required String title,
  required String body,
  required String yes,
  required String no,
}) async =>
    await showTashilDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: Text(body),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text(no)),
          TextButton(
            key: const ValueKey('fathalla_confirm'),
            onPressed: () => Navigator.pop(c, true),
            child: Text(yes),
          ),
        ],
      ),
    ) ??
    false;

Future<bool> confirmFathallaCancel(BuildContext context, FathallaRequest r) {
  final l = AppLocalizations.of(context)!;
  return confirmFathalla(
    context,
    title: l.fatCancelTitle,
    body: r.action == FathallaAction.create
        ? l.fatCancelCreateBody
        : l.fatCancelBody,
    yes: l.fatCancelRequest,
    no: l.fatKeepRequest,
  );
}

/// «أدمن فتح الله طلب تعديل» with the reason.
class FathallaAdminNote extends StatelessWidget {
  const FathallaAdminNote(this.reason, {super.key});

  final String reason;

  @override
  Widget build(BuildContext context) {
    final sem = TashilSemanticColors.of(context);
    final text = Theme.of(context).textTheme;
    return Card.filled(
      margin: EdgeInsets.zero,
      color: sem.warningContainer,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: TashilSpacing.md,
          children: [
            Icon(Icons.feedback_rounded, color: sem.onWarningContainer),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: TashilSpacing.xs,
                children: [
                  Text(
                    AppLocalizations.of(context)!.fatAdminAsked,
                    style: text.titleSmall?.copyWith(
                      color: sem.onWarningContainer,
                    ),
                  ),
                  Text(
                    reason,
                    style: text.bodyMedium?.copyWith(
                      color: sem.onWarningContainer,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The buttons under a form, for [Scaffold.bottomNavigationBar]: messages open
/// above them instead of over them, and they stay above the keyboard.
class FathallaActionBar extends StatelessWidget {
  const FathallaActionBar({
    super.key,
    required this.busy,
    required this.sending,
    required this.actionKey,
    required this.actionLabel,
    required this.onAction,
    this.secondary,
    this.inBody = false,
  });

  final bool busy;

  /// Says that files are on their way.
  final bool sending;
  final Key actionKey;
  final String actionLabel;
  final VoidCallback onAction;
  final Widget? secondary;

  /// Inside a page body, which already leaves room for the keyboard.
  final bool inBody;

  @override
  Widget build(BuildContext context) {
    // Two labels do not fit side by side with a very large font.
    final stacked = MediaQuery.textScalerOf(context).scale(1) >= 1.5;
    final action = FilledButton(
      key: actionKey,
      onPressed: busy ? null : onAction,
      child: busy ? const TashilLoadingIndicator(size: 24) : Text(actionLabel),
    );
    final bar = Padding(
      padding: const EdgeInsetsDirectional.fromSTEB(
        TashilSpacing.page,
        TashilSpacing.sm,
        TashilSpacing.page,
        TashilSpacing.lg,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: HrInnerPageWidth.form),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: TashilSpacing.sm,
            children: [
              if (sending)
                Semantics(
                  liveRegion: true,
                  child: Text(AppLocalizations.of(context)!.fatSending),
                ),
              if (secondary == null || stacked) ...[
                SizedBox(width: double.infinity, child: action),
                ?secondary,
              ] else
                Row(
                  spacing: TashilSpacing.sm,
                  children: [
                    secondary!,
                    Expanded(child: action),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
    if (inBody) return bar;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(top: false, child: bar),
    );
  }
}

/// A follow-up form: a scrolling page with its buttons under it. [children]
/// null: [placeholder] instead (loading, or why it cannot open).
class FathallaFollowupScaffold extends StatelessWidget {
  const FathallaFollowupScaffold({
    super.key,
    required this.title,
    required this.children,
    required this.busy,
    required this.actionKey,
    required this.actionLabel,
    required this.onAction,
    this.placeholder,
    this.onCancelRequest,
  });

  final String title;
  final List<Widget>? children;
  final Widget? placeholder;
  final bool busy;
  final Key actionKey;
  final String actionLabel;
  final VoidCallback onAction;
  final VoidCallback? onCancelRequest;

  @override
  Widget build(BuildContext context) {
    final children = this.children;
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      bottomNavigationBar: children == null
          ? null
          : FathallaActionBar(
              busy: busy,
              sending: busy,
              actionKey: actionKey,
              actionLabel: actionLabel,
              onAction: onAction,
              secondary: onCancelRequest == null
                  ? null
                  : TextButton(
                      key: const ValueKey('fathalla_cancel_request'),
                      onPressed: busy ? null : onCancelRequest,
                      child: Text(
                        AppLocalizations.of(context)!.fatCancelRequest,
                      ),
                    ),
            ),
      body: SafeArea(
        child: children == null
            ? placeholder!
            : SnackBarClearance(
                builder: (context, clearance) => SingleChildScrollView(
                  padding: EdgeInsetsDirectional.only(
                    start: TashilSpacing.page,
                    end: TashilSpacing.page,
                    top: TashilSpacing.page,
                    bottom: TashilSpacing.xl + clearance,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(
                        maxWidth: HrInnerPageWidth.form,
                      ),
                      child: AbsorbPointer(
                        absorbing: busy,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          spacing: TashilSpacing.md,
                          children: children,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }
}
