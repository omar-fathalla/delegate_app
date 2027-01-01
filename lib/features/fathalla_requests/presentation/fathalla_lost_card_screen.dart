import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_paper_picker.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/widgets/fathalla_followup_parts.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/widgets/fathalla_paper_card.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1191: «بدل فاقد» needs the receipt of its fee and the receipt's number.
/// With a [request] it fixes the one the admin sent back.
class FathallaLostCardScreen extends StatefulWidget {
  const FathallaLostCardScreen({
    super.key,
    required this.ctx,
    required this.repository,
    required this.delegateUid,
    required this.delegateName,
    this.request,
    this.picker,
  });

  final FathallaRequestContext ctx;
  final FathallaFollowupRepository repository;
  final String delegateUid;
  final String delegateName;
  final FathallaRequest? request;

  /// Tests only.
  final FathallaPaperPicker? picker;

  @override
  State<FathallaLostCardScreen> createState() => _FathallaLostCardScreenState();
}

class _FathallaLostCardScreenState extends State<FathallaLostCardScreen> {
  /// The size limit of the website's receipt fields.
  static const _maxMb = 10;

  late final String _storedCode =
      widget.request?.requestedData['lostIdReceiptCode']?.toString() ?? '';
  late final _code = TextEditingController(text: _storedCode);
  late final _newId = widget.repository.newIds().request;
  FathallaPaperFile? _file;
  bool _showErrors = false;
  bool _busy = false;

  bool get _fixing => widget.request != null;
  bool get _dirty => _file != null || _code.text.trim() != _storedCode;

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await askForFathallaFile(
      context,
      title: AppLocalizations.of(context)!.fatLostReceipt,
      maxMb: _maxMb,
      picker: widget.picker,
    );
    if (picked != null && mounted) setState(() => _file = picked);
  }

  Future<void> _guard(String done, Future<Object?> Function() job) async {
    setState(() => _busy = true);
    final ok = await runFathallaJob(context, done: done, job: job);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => _busy = false);
    }
  }

  Future<void> _send() async {
    final l = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();
    final code = cleanReceiptCode(_code.text);
    final file = _file;
    if (code == null || (file == null && !_fixing)) {
      setState(() => _showErrors = true);
      return;
    }
    final request = widget.request;
    await _guard(
      request == null ? l.fatSent : l.fatResent,
      () => request == null
          ? widget.repository.sendLostCard(
              ctx: widget.ctx,
              delegateUid: widget.delegateUid,
              code: code,
              receipt: file!,
              requestId: _newId,
            )
          : widget.repository.resendLostCard(
              ctx: widget.ctx,
              request: request,
              code: code,
              receipt: file,
            ),
    );
  }

  Future<void> _cancel() async {
    final l = AppLocalizations.of(context)!;
    final request = widget.request!;
    if (!await confirmFathallaCancel(context, request) || !mounted) return;
    await _guard(
      l.fatCancelled,
      () => widget.repository.cancel(request, staffUid: widget.ctx.staffUid),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    final request = widget.request;
    final file = _file;
    return PopScope(
      canPop: !_busy && !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await confirmDiscard(context) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: FathallaFollowupScaffold(
        title: l.fatLostTitle,
        busy: _busy,
        actionKey: const ValueKey('fathalla_lost_send'),
        actionLabel: _fixing ? l.fatResend : l.fatSend,
        onAction: _send,
        onCancelRequest: _fixing ? _cancel : null,
        children: [
          Text(widget.delegateName, style: theme.textTheme.titleMedium),
          if (request != null && request.reason.isNotEmpty)
            FathallaAdminNote(request.reason),
          const RequiredFieldsNote(),
          Card.filled(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: TashilSpacing.md,
                children: [
                  DefaultTextStyle.merge(
                    style: theme.textTheme.titleMedium,
                    child: RequiredLabel(l.fatLostReceipt, maxLines: null),
                  ),
                  Text(
                    l.fatAmount(
                      Money.formatEgp(kFathallaLostCardFee.toDouble()),
                    ),
                    style: theme.textTheme.bodyLarge,
                  ),
                  if (file != null)
                    FathallaFileRow(
                      title: l.fatLostReceipt,
                      file: file,
                      onPick: _pick,
                      onRemove: () => setState(() => _file = null),
                    )
                  else ...[
                    if (_fixing)
                      Text(
                        l.fatPaperStored,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    OutlinedButton.icon(
                      key: const ValueKey('fathalla_lost_pick'),
                      onPressed: _pick,
                      icon: const Icon(Icons.attach_file_rounded),
                      label: Text(_fixing ? l.fatReplace : l.fatAttach),
                    ),
                    if (_showErrors && !_fixing)
                      Text(
                        l.fatPaperMissing,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.error,
                        ),
                      ),
                  ],
                  TashilTextFormField(
                    key: const ValueKey('fathalla_lost_code'),
                    controller: _code,
                    label: l.fatReceiptNumber,
                    supportingText: l.fatReceiptNumberHint,
                    isRequired: true,
                    keyboardType: TextInputType.number,
                    textDirection: TextDirection.ltr,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
                    ],
                    onChanged: (_) => setState(() {}),
                    errorText:
                        _showErrors && cleanReceiptCode(_code.text) == null
                        ? l.fatFieldRequired
                        : null,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
