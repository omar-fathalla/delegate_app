import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/widgets/shell_fab.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_merged_tabs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_requests_tab.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_leaves_and_excuses_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1129: the company supervisor's «الطلبات» tab. The leave requests and
/// the delegates' subscription requests, one tab each; both are the existing
/// screens without their own header. TAS-1191: a third tab has the company's
/// requests at the base chain («فتح الله»).
class SupervisorRequestsScreen extends StatefulWidget {
  const SupervisorRequestsScreen({
    super.key,
    required this.delegate,
    required this.section,
    required this.pendingLeaves,
    required this.pendingSubscriptions,
    required this.pendingFathalla,
    this.firestore,
  });

  static const int leavesSection = 0;
  static const int subscriptionsSection = 1;
  static const int fathallaSection = 2;

  final Delegate delegate;

  /// The open tab, both ways: the shell sets it to open one directly, and a
  /// tap or swipe here writes it back.
  final ValueNotifier<int> section;
  final ValueListenable<int> pendingLeaves;
  final ValueListenable<int> pendingSubscriptions;
  final ValueListenable<int> pendingFathalla;

  /// Tests pass a fake one for the leave requests.
  final FirebaseFirestore? firestore;

  @override
  State<SupervisorRequestsScreen> createState() =>
      _SupervisorRequestsScreenState();
}

class _SupervisorRequestsScreenState extends State<SupervisorRequestsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 3,
    initialIndex: widget.section.value,
    vsync: this,
  );

  /// The leaves tab's FAB («تسجيل»), passed on to the shell only while that
  /// tab is open.
  final ShellFabSlot _leavesFab = ShellFabSlot();

  // One instance each, so a tab change never rebuilds (and re-reads) a list.
  late final Widget _leaves = KeepAliveTab(
    child: ShellFabHost(
      slot: _leavesFab,
      child: HRLeavesAndExcusesScreen(
        hrDelegate: widget.delegate,
        showAppBar: false,
        showSummaryCards: false,
        firestore: widget.firestore,
      ),
    ),
  );
  late final Widget _subscriptions = KeepAliveTab(
    child: DelegateSubscriptionRequestsPage(
      currentAdmin: widget.delegate,
      embedded: true,
    ),
  );

  late final Widget _fathalla = KeepAliveTab(
    child: FathallaRequestsTab(
      supervisor: widget.delegate,
      repository: widget.firestore == null
          ? null
          : FathallaFollowupRepository(firestore: widget.firestore),
    ),
  );

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTab);
    widget.section.addListener(_onSection);
  }

  void _onTab() {
    if (widget.section.value == _tabs.index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    widget.section.value = _tabs.index;
  }

  void _onSection() {
    if (_tabs.index != widget.section.value) {
      _tabs.animateTo(widget.section.value);
    }
  }

  @override
  void dispose() {
    widget.section.removeListener(_onSection);
    _tabs.dispose();
    _leavesFab.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return ListenableBuilder(
      listenable: Listenable.merge([_leavesFab, widget.section]),
      builder: (context, child) => ShellFab(
        fab: widget.section.value == SupervisorRequestsScreen.leavesSection
            ? _leavesFab.value?.fab
            : null,
        child: child!,
      ),
      child: Column(
        children: [
          Material(
            color: Theme.of(context).colorScheme.surface,
            child: TabBar(
              key: const Key('supervisor_requests_tabs'),
              isScrollable: supervisorTabsScroll(context),
              labelPadding: const EdgeInsets.symmetric(
                horizontal: TashilSpacing.sm,
              ),
              controller: _tabs,
              tabs: [
                SupervisorCountTab(
                  key: const Key('supervisor_requests_tab_leaves'),
                  label: l10n.supervisorTabLeaves,
                  count: widget.pendingLeaves,
                ),
                SupervisorCountTab(
                  key: const Key('supervisor_requests_tab_subscriptions'),
                  label: l10n.supervisorTabSubscriptions,
                  count: widget.pendingSubscriptions,
                ),
                SupervisorCountTab(
                  key: const Key('supervisor_requests_tab_fathalla'),
                  label: l10n.fatTab,
                  count: widget.pendingFathalla,
                ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [_leaves, _subscriptions, _fathalla],
            ),
          ),
        ],
      ),
    );
  }
}
