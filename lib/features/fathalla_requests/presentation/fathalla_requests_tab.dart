import 'dart:async';

import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_edit_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_lost_card_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_labels.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/widgets/fathalla_followup_parts.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:material_ui/material_ui.dart';

/// TAS-1191: «فتح الله» in the supervisor's «الطلبات»: the company's requests
/// at the base chain, what the admin answered, and the way to fix one.
class FathallaRequestsTab extends StatefulWidget {
  const FathallaRequestsTab({
    super.key,
    required this.supervisor,
    this.repository,
    this.loadChain,
  });

  final Delegate supervisor;

  /// Tests only.
  final FathallaFollowupRepository? repository;
  final Future<BaseChain?> Function()? loadChain;

  @override
  State<FathallaRequestsTab> createState() => _FathallaRequestsTabState();
}

class _FathallaRequestsTabState extends State<FathallaRequestsTab> {
  late final _repo = widget.repository ?? FathallaFollowupRepository();
  final _search = TextEditingController();
  StreamSubscription<List<FathallaRequest>>? _sub;
  BaseChain? _chain;
  List<FathallaRequest>? _all;
  bool _failed = false;
  FathallaRequestStatus? _filter;

  /// The request whose cancel is on its way.
  String? _cancelling;

  @override
  void initState() {
    super.initState();
    _listen();
  }

  @override
  void dispose() {
    _sub?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _listen() async {
    if (_failed) {
      setState(() {
        _failed = false;
        _all = null;
      });
    }
    await _sub?.cancel();
    try {
      final chain = await (widget.loadChain ?? _repo.baseChain)();
      if (!mounted) return;
      final company = widget.supervisor.companyUID;
      if (chain == null || company.isEmpty) {
        setState(() => _all = const []);
        return;
      }
      _chain = chain;
      _sub = _repo
          .watchRequests(chain.uid, company)
          .listen(
            (list) => setState(() => _all = list),
            onError: (Object e) {
              debugPrint('TAS-1191 requests stream failed: $e');
              if (mounted) setState(() => _failed = true);
            },
          );
    } catch (e) {
      debugPrint('TAS-1191 base chain failed: $e');
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _fix(FathallaRequest r) => Navigator.of(context).push<bool>(
    MaterialPageRoute(
      builder: (_) => r.action == FathallaAction.lostCard
          ? FathallaLostCardScreen(
              ctx: fathallaContextOf(widget.supervisor, _chain!),
              repository: _repo,
              delegateUid: r.delegateUid,
              delegateName: r.delegateName,
              request: r,
            )
          : FathallaEditScreen.fix(
              ctx: fathallaContextOf(widget.supervisor, _chain!),
              repository: _repo,
              request: r,
            ),
    ),
  );

  Future<void> _cancel(FathallaRequest r) async {
    final l = AppLocalizations.of(context)!;
    if (!await confirmFathallaCancel(context, r) || !mounted) return;
    setState(() => _cancelling = r.id);
    await runFathallaJob(
      context,
      done: l.fatCancelled,
      job: () => _repo.cancel(r, staffUid: widget.supervisor.uid),
    );
    if (mounted) setState(() => _cancelling = null);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final all = _all;
    // A failed listener never comes back by itself, so an older list is not
    // shown as if it were current.
    if (_failed) {
      return Center(
        child: EmptyState(
          icon: Icons.cloud_off_rounded,
          title: l.fatLoadFailed,
          action: FilledButton.tonal(onPressed: _listen, child: Text(l.retry)),
        ),
      );
    }
    if (all == null) {
      return ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsetsDirectional.all(TashilSpacing.page),
        children: [for (var i = 0; i < 4; i++) const SummaryCardSkeleton()],
      );
    }
    if (all.isEmpty) {
      return Center(
        child: EmptyState(
          icon: Icons.inbox_rounded,
          title: l.fatNoRequests,
          message: l.fatNoRequestsHint,
        ),
      );
    }
    int count(FathallaRequestStatus s) =>
        all.where((r) => r.status == s).length;
    final shown = [
      for (final r in all)
        if ((_filter == null || r.status == _filter) && r.matches(_search.text))
          r,
    ];
    return SnackBarClearance(
      builder: (context, clearance) => CustomScrollView(
        key: const PageStorageKey('fathalla_requests_list'),
        slivers: [
          SliverPadding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              TashilSpacing.page,
              TashilSpacing.md,
              TashilSpacing.page,
              TashilSpacing.md,
            ),
            sliver: SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: TashilSpacing.sm,
                children: [
                  SearchBar(
                    key: const ValueKey('fathalla_search'),
                    controller: _search,
                    hintText: l.fatSearch,
                    elevation: const WidgetStatePropertyAll(0),
                    leading: const Icon(Icons.search_rounded),
                    onTapOutside: (_) =>
                        FocusManager.instance.primaryFocus?.unfocus(),
                    onChanged: (_) => setState(() {}),
                    trailing: [
                      if (_search.text.isNotEmpty)
                        IconButton(
                          tooltip: MaterialLocalizations.of(
                            context,
                          ).clearButtonTooltip,
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () => setState(_search.clear),
                        ),
                    ],
                  ),
                  Wrap(
                    spacing: TashilSpacing.sm,
                    children: [
                      _chip(null, l.fatFilterAll(all.length)),
                      _chip(
                        FathallaRequestStatus.actionRequired,
                        l.fatFilterFix(
                          count(FathallaRequestStatus.actionRequired),
                        ),
                      ),
                      _chip(
                        FathallaRequestStatus.pending,
                        l.fatFilterPending(
                          count(FathallaRequestStatus.pending),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(
                icon: Icons.search_off_rounded,
                title: l.fatNoMatches,
              ),
            )
          else
            SliverPadding(
              padding: EdgeInsetsDirectional.only(
                start: TashilSpacing.page,
                end: TashilSpacing.page,
                bottom: TashilSpacing.xl + clearance,
              ),
              sliver: SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (_, i) => _card(l, shown[i]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _chip(FathallaRequestStatus? status, String label) => FilterChip(
    key: ValueKey('fathalla_filter_${status?.key ?? 'all'}'),
    label: Text(label),
    selected: _filter == status,
    onSelected: (_) => setState(() => _filter = status),
  );

  Widget _card(AppLocalizations l, FathallaRequest r) {
    final at = r.updatedAt;
    final date = at == null
        ? null
        : DateFormat(
            'd MMMM',
            Localizations.localeOf(context).languageCode,
          ).format(at);
    final busy = _cancelling == r.id;
    final showReason =
        r.reason.isNotEmpty &&
        (r.status == FathallaRequestStatus.actionRequired ||
            r.status == FathallaRequestStatus.rejected);
    return SummaryCard(
      key: ValueKey('fathalla_request_${r.id}'),
      icon: fathallaActionIcon(r.action),
      title: r.delegateName.isEmpty
          ? Bidi.ltr(r.delegatePublicId)
          : r.delegateName,
      subtitle: [fathallaActionLabel(l, r.action), ?date].join(' · '),
      subtitleMaxLines: 2,
      status: FathallaStatusPill(r.status),
      onTap: r.needsFix && !busy ? () => _fix(r) : null,
      footer: !showReason && !r.isOpen
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: TashilSpacing.sm,
              children: [
                if (showReason) Text(l.fatAdminReason(r.reason)),
                if (r.isOpen)
                  Wrap(
                    spacing: TashilSpacing.sm,
                    runSpacing: TashilSpacing.sm,
                    children: [
                      if (r.needsFix)
                        FilledButton.tonal(
                          key: ValueKey('fathalla_fix_${r.id}'),
                          onPressed: busy ? null : () => _fix(r),
                          child: Text(l.fatFixAndResend),
                        ),
                      TextButton(
                        key: ValueKey('fathalla_cancel_${r.id}'),
                        onPressed: busy ? null : () => _cancel(r),
                        child: Text(l.fatCancelRequest),
                      ),
                    ],
                  ),
              ],
            ),
    );
  }
}
