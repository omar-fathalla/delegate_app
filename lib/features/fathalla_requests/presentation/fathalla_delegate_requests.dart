import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/dialogs.dart';
import 'package:delegate_app/core/design/widgets/loading_indicator.dart';
import 'package:delegate_app/core/design/widgets/sheets.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/text_fields.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_edit_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_lost_card_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_failure_text.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_form_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_labels.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/widgets/fathalla_followup_parts.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1191: which way a supervisor's request on a delegate goes. A delegate
/// that entered the base chain with the papers form ([isFathallaPapersDelegate])
/// is edited and removed through the base chain's admin, like on the website.
/// Every other delegate keeps the general requests. One button either way,
/// except for a delegate who worked in the company's other chains before the
/// papers ([hasGeneral], TAS-1193): there the supervisor picks.
class FathallaDelegate {
  const FathallaDelegate({
    required this.repository,
    required this.chain,
    required this.supervisor,
    required this.uid,
    required this.data,
    this.open,
  });

  final FathallaFollowupRepository repository;
  final BaseChain chain;
  final Delegate supervisor;
  final String uid;

  /// The base-chain copy.
  final Map<String, dynamic> data;

  /// The request the admin did not decide yet.
  final FathallaRequest? open;

  String get name => data['fullName']?.toString() ?? '';

  bool get hasGeneral => isFathallaExistingDelegate(data);

  /// Tests set this; the app uses the real one.
  @visibleForTesting
  static FathallaFollowupRepository Function()? debugRepository;

  static FathallaFollowupRepository _repository() =>
      debugRepository?.call() ?? FathallaFollowupRepository();

  /// Null when [delegateUid] keeps the general requests. Throws when that
  /// could not be read: the wrong way is never opened on a guess.
  static Future<FathallaDelegate?> find({
    required Delegate supervisor,
    required String delegateUid,
    bool withOpenRequest = false,
  }) async {
    if (supervisor.companyUID.isEmpty || delegateUid.isEmpty) return null;
    final repo = _repository();
    final chain = await repo.baseChain();
    if (chain == null) return null;
    final co = supervisor.companyUID;
    final data = await repo.delegateCopy(chain.uid, co, delegateUid);
    if (!isFathallaPapersDelegate(data)) return null;
    return FathallaDelegate(
      repository: repo,
      chain: chain,
      supervisor: supervisor,
      uid: delegateUid,
      data: data!,
      open: withOpenRequest
          ? await repo.openRequest(chain.uid, co, delegateUid)
          : null,
    );
  }

  /// Opens the screen or the question of [action]; true when it was sent.
  Future<bool> run(BuildContext context, FathallaAction action) async {
    final ctx = fathallaContextOf(supervisor, chain);
    switch (action) {
      case FathallaAction.create:
        return false;
      case FathallaAction.update:
      case FathallaAction.lostCard:
        return await Navigator.of(context).push<bool>(
              MaterialPageRoute(
                builder: (_) => action == FathallaAction.update
                    ? FathallaEditScreen.update(
                        ctx: ctx,
                        repository: repository,
                        delegate: {...data, 'uid': uid},
                      )
                    : FathallaLostCardScreen(
                        ctx: ctx,
                        repository: repository,
                        delegateUid: uid,
                        delegateName: name,
                      ),
              ),
            ) ??
            false;
      case FathallaAction.suspend:
      case FathallaAction.activate:
      case FathallaAction.delete:
      case FathallaAction.newCard:
        final reason = await showTashilDialog<String>(
          context: context,
          builder: (_) => _AskDialog(action: action, name: name),
        );
        if (reason == null || !context.mounted) return false;
        return runFathallaJob(
          context,
          done: AppLocalizations.of(context)!.fatSent,
          job: () => repository.sendAction(
            ctx: ctx,
            delegateUid: uid,
            action: action,
            reason: reason,
          ),
        );
    }
  }
}

/// The delegate card's «تعديل» and «طلب حذف»: asks where the delegate belongs,
/// then runs [action] there or opens the [general] way. True when sent.
Future<bool> openDelegateRequest(
  BuildContext context, {
  required Delegate supervisor,
  required String delegateUid,
  required FathallaAction action,
  required Future<bool?> Function() general,
}) async {
  final l = AppLocalizations.of(context)!;
  final FathallaDelegate? found;
  try {
    found = supervisor.role == UserRole.admin
        ? await FathallaDelegate.find(
            supervisor: supervisor,
            delegateUid: delegateUid,
          )
        : null;
  } catch (e) {
    debugPrint('TAS-1191 delegate copy failed: $e');
    if (context.mounted) showTashilSnackBar(context, l.fatLoadFailed);
    return false;
  }
  if (!context.mounted) return false;
  if (found == null) return await general() ?? false;
  if (found.hasGeneral) {
    // Nothing to ask while the base chain has no such request: a copy that
    // waits for its approval can only be deleted there.
    if (!fathallaDelegateActions(found.data).contains(action)) {
      return await general() ?? false;
    }
    final atBase = await _askWhere(context, action);
    if (atBase == null || !context.mounted) return false;
    if (!atBase) return await general() ?? false;
  }
  return found.run(context, action);
}

/// TAS-1193: true = the base chain, false = the general way, null = closed.
Future<bool?> _askWhere(BuildContext context, FathallaAction action) {
  final l = AppLocalizations.of(context)!;
  final delete = action == FathallaAction.delete;
  return showActionSheet<bool>(
    context: context,
    title: delete ? l.fatWhereDelete : l.fatWhereEdit,
    groups: [
      [
        SheetAction(
          label: l.fatWhereBase,
          supportingText: delete ? l.fatWhereBaseDelete : l.fatWhereBaseEdit,
          icon: Icons.storefront_rounded,
          value: true,
        ),
        SheetAction(
          label: l.fatWhereAll,
          supportingText: delete ? l.fatWhereAllDelete : l.fatWhereAllEdit,
          icon: Icons.apartment_rounded,
          value: false,
        ),
      ],
    ],
  );
}

/// The question before a request with no form of its own. Pops the reason
/// (may be empty) to send it.
class _AskDialog extends StatefulWidget {
  const _AskDialog({required this.action, required this.name});

  final FathallaAction action;
  final String name;

  @override
  State<_AskDialog> createState() => _AskDialogState();
}

class _AskDialogState extends State<_AskDialog> {
  final _reason = TextEditingController();

  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final delete = widget.action == FathallaAction.delete;
    return AlertDialog(
      scrollable: true,
      title: Text(switch (widget.action) {
        FathallaAction.suspend => l.fatAskSuspend,
        FathallaAction.activate => l.fatAskActivate,
        FathallaAction.delete => l.fatAskDelete,
        _ => l.fatAskNewCard,
      }),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: TashilSpacing.md,
        children: [
          Text(widget.name, style: Theme.of(context).textTheme.titleMedium),
          Text(delete ? l.fatAskDeleteBody : l.fatAskBody),
          if (delete)
            TashilTextFormField(
              key: const ValueKey('fathalla_reason'),
              controller: _reason,
              label: l.fatReasonOptional,
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l.cancel),
        ),
        TextButton(
          key: const ValueKey('fathalla_confirm'),
          onPressed: () => Navigator.pop(context, _reason.text),
          child: Text(l.fatSend),
        ),
      ],
    );
  }
}

/// The delegate profile's «طلبات لأدمن فتح الله», or [general] for a delegate
/// that keeps the general requests. TAS-1193: a delegate who is not in the base
/// chain gets «تقديم ورق فتح الله» above [general], and one who came that way
/// has both.
class FathallaDelegateSection extends StatefulWidget {
  const FathallaDelegateSection({
    super.key,
    required this.supervisor,
    required this.delegateUid,
    required this.sourceOrg,
    required this.general,
  });

  final Delegate supervisor;
  final String delegateUid;

  /// The chain of the copy on the screen.
  final String sourceOrg;
  final Widget general;

  @override
  State<FathallaDelegateSection> createState() =>
      _FathallaDelegateSectionState();
}

class _FathallaDelegateSectionState extends State<FathallaDelegateSection> {
  bool _loading = true;
  bool _failed = false;
  FathallaDelegate? _found;

  /// TAS-1193: for a delegate without papers at the base chain: the chain, and
  /// the delegate as the form takes it or why it does not.
  BaseChain? _chain;
  FathallaExistingDelegate? _entry;
  SubscriptionSubmitFailure? _blocked;

  /// That check could not run. [general] needs none of it, so it stays.
  bool _entryFailed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (!_loading) setState(() => _loading = true);
    FathallaDelegate? found;
    BaseChain? chain;
    FathallaExistingDelegate? entry;
    SubscriptionSubmitFailure? blocked;
    var entryFailed = false;
    var failed = false;
    try {
      found = await FathallaDelegate.find(
        supervisor: widget.supervisor,
        delegateUid: widget.delegateUid,
        withOpenRequest: true,
      );
    } catch (e) {
      debugPrint('TAS-1191 delegate section failed: $e');
      failed = true;
    }
    if (found == null && !failed) {
      try {
        final repo = FathallaDelegate._repository();
        chain = await repo.baseChain();
        if (chain != null) {
          entry = await repo.existingDelegate(
            org: chain.uid,
            co: widget.supervisor.companyUID,
            uid: widget.delegateUid,
            sourceOrg: widget.sourceOrg,
          );
        }
      } on SubscriptionSubmitFailure catch (f) {
        blocked = f;
      } catch (e) {
        debugPrint('TAS-1193 papers check failed: $e');
        entryFailed = true;
      }
    }
    if (!mounted) return;
    setState(() {
      _loading = false;
      _failed = failed;
      _found = found;
      _chain = chain;
      _entry = entry;
      _blocked = blocked;
      _entryFailed = entryFailed;
    });
  }

  Future<void> _sendPapers() async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => FathallaRequestFormScreen(
          supervisor: widget.supervisor,
          chain: _chain!,
          existing: _entry,
          repository: FathallaDelegate.debugRepository?.call(),
        ),
      ),
    );
    // Also when nothing was sent: someone else may have sent them (TAS-1202).
    if (mounted) await _load();
  }

  Future<void> _run(FathallaAction action) async {
    if (await _found!.run(context, action) && mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    if (_loading) return const Center(child: DelayedLoadingIndicator());
    if (_failed) return _failedCard(l);
    final found = _found;
    if (found == null) {
      if (_entryFailed) return _both(_failedCard(l));
      return _chain == null ? widget.general : _both(_sendPapersCard(l));
    }
    final card = _requestsCard(l, found);
    return found.hasGeneral ? _both(card) : card;
  }

  Widget _failedCard(AppLocalizations l) => Card.outlined(
    margin: EdgeInsets.zero,
    child: ListTile(
      title: Text(l.fatLoadFailed),
      trailing: TextButton(
        key: const ValueKey('fathalla_section_retry'),
        onPressed: _load,
        child: Text(l.retry),
      ),
    ),
  );

  Widget _both(Widget first) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: TashilSpacing.md,
    children: [first, widget.general],
  );

  Widget _sendPapersCard(AppLocalizations l) {
    final theme = Theme.of(context);
    final blocked = _blocked;
    return Card.outlined(
      key: const Key('fathalla_send_papers_section'),
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsetsDirectional.all(TashilSpacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(l.fatTitle, style: theme.textTheme.titleSmall),
            Text(
              blocked == null
                  ? l.fatSendPapersHint
                  : fathallaFailureText(l, blocked),
              key: const Key('fathalla_send_papers_note'),
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: TashilSpacing.md),
            OutlinedButton.icon(
              key: const ValueKey('fathalla_send_papers'),
              onPressed: _entry == null ? null : _sendPapers,
              icon: const Icon(Icons.upload_file_rounded),
              label: Text(l.fatSendPapers),
            ),
          ],
        ),
      ),
    );
  }

  Widget _requestsCard(AppLocalizations l, FathallaDelegate found) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final open = found.open;
    return Card.outlined(
      key: const Key('fathalla_delegate_section'),
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              TashilSpacing.lg,
              TashilSpacing.lg,
              TashilSpacing.lg,
              TashilSpacing.sm,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l.fatDelegateSection, style: theme.textTheme.titleSmall),
                Text(
                  open == null
                      ? l.fatDelegateSectionHint
                      : l.fatOpenRequestNote(
                          fathallaActionLabel(l, open.action),
                          fathallaStatusLabel(l, open.status),
                        ),
                  key: const Key('fathalla_delegate_note'),
                  style: muted,
                ),
              ],
            ),
          ),
          // One open request at a time, like the website.
          if (open == null)
            for (final a in fathallaDelegateActions(found.data))
              ListTile(
                key: ValueKey('fathalla_do_${a.key}'),
                leading: Icon(fathallaActionIcon(a)),
                title: Text(switch (a) {
                  FathallaAction.update => l.fatDoUpdate,
                  FathallaAction.newCard => l.fatDoNewCard,
                  FathallaAction.lostCard => l.fatDoLostCard,
                  FathallaAction.suspend => l.fatDoSuspend,
                  FathallaAction.activate => l.fatDoActivate,
                  _ => l.fatDoDelete,
                }),
                onTap: () => _run(a),
              ),
        ],
      ),
    );
  }
}
