import 'package:delegate_app/core/design/motion.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_docs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_paper_picker.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_failure_text.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_labels.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/widgets/fathalla_followup_parts.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/widgets/fathalla_info_fields.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/widgets/fathalla_paper_card.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1191: change the details or the papers of a delegate at the base chain.
/// With a [request] it is «عدّل وابعت تاني»: the refused papers come first and
/// the request goes back to the admin. Without one, [delegate] (its base-chain
/// copy) gets a new update request. Pops true when something was sent.
class FathallaEditScreen extends StatefulWidget {
  const FathallaEditScreen.fix({
    super.key,
    required this.ctx,
    required this.repository,
    required FathallaRequest this.request,
    this.picker,
  }) : delegate = null;

  const FathallaEditScreen.update({
    super.key,
    required this.ctx,
    required this.repository,
    required Map<String, dynamic> this.delegate,
    this.picker,
  }) : request = null;

  final FathallaRequestContext ctx;
  final FathallaFollowupRepository repository;
  final FathallaRequest? request;
  final Map<String, dynamic>? delegate;

  /// Tests only.
  final FathallaPaperPicker? picker;

  @override
  State<FathallaEditScreen> createState() => _FathallaEditScreenState();
}

class _FathallaEditScreenState extends State<FathallaEditScreen> {
  final _infoForm = GlobalKey<FormState>();
  final _details = FathallaInfoControllers();
  final _codes = {
    for (final p in FathallaPaper.values)
      if (p.hasCode) p: TextEditingController(),
  };
  final _cards = {for (final p in FathallaPaper.values) p: GlobalKey()};

  /// One id for the whole screen: a second try finds the first one.
  late final _newId = widget.repository.newIds().request;

  FathallaEditBase? _base;
  SubscriptionSubmitFailure? _loadError;
  final _files = <FathallaPaper, FathallaPaperFile>{};
  final _secondOption = <FathallaPaper, bool>{};

  /// The papers shown as full cards; the rest are one line each.
  final _open = <FathallaPaper>{};
  bool _infoOpen = false;
  bool _showErrors = false;
  bool _busy = false;

  Map<FathallaPaper, String> get _refused =>
      widget.request?.rejectedPapers ?? const {};

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _details.dispose();
    for (final c in _codes.values) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _load() async {
    if (_loadError != null) setState(() => _loadError = null);
    try {
      final base = widget.request == null
          ? FathallaEditBase(widget.delegate!)
          : await widget.repository.editBaseOf(widget.request!);
      if (!mounted) return;
      setState(() {
        _base = base;
        _details.info = base.info;
        for (final MapEntry(key: p, value: c) in _codes.entries) {
          c.text = base.code(p);
        }
        _open.addAll(_refused.keys);
        _infoOpen = widget.request == null;
      });
    } on SubscriptionSubmitFailure catch (f) {
      if (mounted) setState(() => _loadError = f);
    }
  }

  bool _hasCode(FathallaPaper p) =>
      p.hasCode &&
      !(p == FathallaPaper.paymentReceipt && _base!.deductedFromCompany);

  /// The form as [FathallaPapers], for the card and the shared code checks.
  FathallaPapers get _papers => FathallaPapers(
    files: _files,
    receiptCode: _codes[FathallaPaper.paymentReceipt]!.text,
    electronicCode: _codes[FathallaPaper.electronicReceipt]!.text,
    deductedFromCompany: _base!.deductedFromCompany,
  );

  bool _codeChanged(FathallaPaper p) =>
      _hasCode(p) && _papers.codeOf(p) != cleanReceiptCode(_base!.code(p));

  /// A refused paper needs a new file, or on a receipt a new number.
  bool _needsNew(FathallaPaper p) =>
      _refused.containsKey(p) &&
      _files[p] == null &&
      !_codeChanged(p) &&
      !(p == FathallaPaper.paymentReceipt && _base!.deductedFromCompany);

  FathallaCodeProblem? _codeProblem(FathallaPaper p) =>
      _open.contains(p) && (_codeChanged(p) || _files[p] != null)
      ? _papers.codeProblem(p)
      : null;

  FathallaEdit get _edit => FathallaEdit(
    opened: _base!,
    info: _infoOpen ? _details.info : _base!.info,
    files: Map.of(_files),
    codes: {
      for (final p in _open)
        if (_hasCode(p)) p: ?_papers.codeOf(p),
    },
  );

  bool get _dirty =>
      _base != null &&
      (_files.isNotEmpty ||
          _open.any(_codeChanged) ||
          (_infoOpen && fathallaChangedInfo(_base!, _details.info).isNotEmpty));

  Future<void> _pick(FathallaPaper p) async {
    final l = AppLocalizations.of(context)!;
    final picked = await askForFathallaFile(
      context,
      title: fathallaPaperTitle(l, p),
      maxMb: p.maxMb,
      picker: widget.picker,
    );
    if (picked == null || !mounted) return;
    setState(() => _setFile(p, picked));
  }

  void _setFile(FathallaPaper p, FathallaPaperFile f) =>
      _files[p] = FathallaPaperFile(
        file: f.file,
        name: f.name,
        secondOption: _secondOption[p] ?? false,
      );

  Future<void> _send() async {
    final l = AppLocalizations.of(context)!;
    FocusScope.of(context).unfocus();
    if (_infoOpen && !_infoForm.currentState!.validate()) return;
    final bad = FathallaPaper.values
        .where((p) => _needsNew(p) || _codeProblem(p) != null)
        .firstOrNull;
    if (bad != null) {
      setState(() => _showErrors = true);
      final target = _cards[bad]!.currentContext;
      if (target != null) {
        await Scrollable.ensureVisible(
          target,
          duration: TashilMotion.scaled(
            context,
            TashilEasing.emphasizedDecelerate.duration,
          ),
          curve: TashilEasing.emphasizedDecelerate.curve,
        );
      }
      if (mounted) showTashilSnackBar(context, l.fatFixPapers);
      return;
    }
    final request = widget.request;
    // The admin may have asked for something that is not on this screen, so a
    // fix can go back as it is; a refused paper that needs an answer stopped
    // above.
    if (!_dirty && request == null) {
      showTashilSnackBar(context, l.fatNothingChanged);
      return;
    }
    await _guard(
      request == null ? l.fatSent : l.fatResent,
      () => request == null
          ? widget.repository.sendUpdate(
              ctx: widget.ctx,
              delegateUid: widget.delegate!['uid'].toString(),
              form: _edit,
              requestId: _newId,
            )
          : widget.repository.resend(
              ctx: widget.ctx,
              request: request,
              form: _edit,
            ),
    );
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
    final request = widget.request;
    return PopScope(
      canPop: !_busy && !_dirty,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop || _busy) return;
        if (await confirmDiscard(context) && context.mounted) {
          Navigator.of(context).pop();
        }
      },
      child: FathallaFollowupScaffold(
        title: request == null ? l.fatUpdateTitle : l.fatEditTitle,
        placeholder: _placeholder(l),
        busy: _busy,
        actionKey: const ValueKey('fathalla_edit_send'),
        actionLabel: request == null ? l.fatSend : l.fatResend,
        onAction: _send,
        onCancelRequest: request == null ? null : _cancel,
        children: _base == null ? null : _children(l),
      ),
    );
  }

  Widget _placeholder(AppLocalizations l) => Center(
    child: switch (_loadError) {
      final f? => EmptyState(
        icon: Icons.error_outline_rounded,
        title: fathallaFollowupFailureText(l, f),
        action: f.reason == kFathallaRequestClosed
            ? null
            : FilledButton.tonal(onPressed: _load, child: Text(l.retry)),
      ),
      null => const DelayedLoadingIndicator(),
    },
  );

  List<Widget> _children(AppLocalizations l) {
    final request = widget.request;
    final text = Theme.of(context).textTheme;
    final refused = _refused.keys.toList();
    final others = [
      for (final p in FathallaPaper.values)
        if (!_refused.containsKey(p)) p,
    ];
    return [
      Text(
        request == null
            ? _base!.info.fullName
            : '${request.delegateName} · '
                  '${fathallaActionLabel(l, request.action)}',
        style: text.titleMedium,
      ),
      if (request != null && request.reason.isNotEmpty)
        FathallaAdminNote(request.reason),
      if (refused.isNotEmpty) ...[
        _heading(l.fatNeedsChange),
        for (final p in refused) _card(p),
      ],
      _heading(l.fatStepInfo),
      _info(l),
      _heading(refused.isEmpty ? l.fatAllPapers : l.fatOtherPapers),
      for (final p in others)
        if (_open.contains(p)) _card(p) else _line(l, p),
    ];
  }

  Widget _heading(String s) => Semantics(
    header: true,
    child: Text(s, style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _info(AppLocalizations l) => _infoOpen
      ? Form(
          key: _infoForm,
          child: FathallaInfoFields(
            controllers: _details,
            original: _base!.info,
            lockIdentity: isFathallaExistingDelegate(_base!.delegate),
            onChanged: () => setState(() {}),
          ),
        )
      : Card.filled(
          margin: EdgeInsets.zero,
          child: ListTile(
            title: Text(_base!.info.fullName),
            trailing: TextButton(
              key: const ValueKey('fathalla_open_info'),
              onPressed: () => setState(() => _infoOpen = true),
              child: Text(l.fatEdit, semanticsLabel: l.fatEditInfo),
            ),
          ),
        );

  Widget _line(AppLocalizations l, FathallaPaper p) {
    final title = fathallaPaperTitle(l, p);
    final state = _base!.hasFile(p)
        ? l.fatPaperStored
        : p == FathallaPaper.paymentReceipt && _base!.deductedFromCompany
        ? l.fatReviewDeducted
        : l.fatNotAttached;
    return Card.filled(
      margin: EdgeInsets.zero,
      child: ListTile(
        title: Text(title),
        subtitle: Text(state),
        // The payer does not change from here, so there is nothing to attach.
        trailing:
            p == FathallaPaper.paymentReceipt && _base!.deductedFromCompany
            ? null
            : TextButton(
                key: ValueKey('fathalla_change_${p.key}'),
                onPressed: () => setState(() => _open.add(p)),
                child: Text(
                  l.fatReplace,
                  semanticsLabel: l.fatChangeFor(title),
                ),
              ),
      ),
    );
  }

  Widget _card(FathallaPaper p) => KeyedSubtree(
    key: _cards[p],
    child: FathallaPaperCard(
      paper: p,
      papers: _papers,
      secondOption: _secondOption[p] ?? false,
      amount: null,
      showErrors: _showErrors,
      stored: FathallaStoredPaper(
        hasFile: _base!.hasFile(p),
        refusal: _refused[p],
        needsNew: _needsNew(p),
      ),
      onPick: () => _pick(p),
      onRemove: () => setState(() => _files.remove(p)),
      onSecondOption: (v) => setState(() {
        _secondOption[p] = v;
        if (_files[p] case final f?) _setFile(p, f);
      }),
      onDeducted: (_) {},
      codeController: _codes[p],
      onCodeChanged: (_) => setState(() {}),
    ),
  );
}
