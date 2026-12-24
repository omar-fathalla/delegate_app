import 'dart:async';

import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_adjustments_view.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_attendance_view.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_list_parts.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_merged_tabs.dart';
import 'package:delegate_app/features/hr/data/attendance_regularization.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_attendance_adjustments_screen.dart';
import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_attendance_tab.dart';
import 'package:delegate_app/features/hr/presentation/widgets/hr_regularization_panel.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1130: the company supervisor's «سجل الحضور» tab: the day's
/// attendance, the correction requests and the adjustments log, one level
/// of tabs.
class SupervisorAttendanceScreen extends StatefulWidget {
  const SupervisorAttendanceScreen({
    super.key,
    required this.delegate,
    required this.section,
    this.api,
  });

  static const int attendanceSection = 0;
  static const int correctionsSection = 1;
  static const int logSection = 2;

  final Delegate delegate;

  /// The open tab, both ways: the shell sets it to open one directly, and a
  /// tap or swipe here writes it back.
  final ValueNotifier<int> section;

  /// Tests pass a fake one.
  final AttendanceRegularizationApi? api;

  @override
  State<SupervisorAttendanceScreen> createState() =>
      _SupervisorAttendanceScreenState();
}

class _SupervisorAttendanceScreenState extends State<SupervisorAttendanceScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 3,
    initialIndex: widget.section.value,
    vsync: this,
  );
  late final AttendanceRegularizationApi _api =
      widget.api ?? FirebaseAttendanceRegularizationApi();
  final ValueNotifier<int> _pendingCorrections = ValueNotifier(0);
  StreamSubscription<int>? _pendingSub;

  // One instance each, so a tab change never rebuilds (and re-reads) a list.
  late final List<Widget> _pages = [
    KeepAliveTab(
      child: HRAttendanceTab(
        hrDelegate: widget.delegate,
        viewBuilder: (context, data) => SupervisorBranchNames(
          builder: (_) =>
              SupervisorAttendanceView(supervisor: widget.delegate, data: data),
        ),
      ),
    ),
    KeepAliveTab(
      child: HrRegularizationPanel(
        hrDelegate: widget.delegate,
        api: _api,
        supervisorLayout: true,
      ),
    ),
    KeepAliveTab(
      child: HRAttendanceAdjustmentsScreen(
        hrDelegate: widget.delegate,
        showAppBar: false,
        viewBuilder: (context, data) => SupervisorBranchNames(
          builder: (_) => SupervisorAdjustmentsView(data: data),
        ),
      ),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _tabs.addListener(_onTab);
    widget.section.addListener(_onSection);
    try {
      _pendingSub = _api
          .watchCompany(widget.delegate.companyUID)
          .map((all) => all.where((r) => r.isPending).length)
          .listen((n) => _pendingCorrections.value = n, onError: (Object _) {});
    } catch (_) {
      // No Firebase (widget tests without a fake): no count.
    }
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
    _pendingSub?.cancel();
    _pendingCorrections.dispose();
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: TabBar(
            key: const Key('supervisor_attendance_tabs'),
            isScrollable: supervisorTabsScroll(context),
            labelPadding: const EdgeInsets.symmetric(
              horizontal: TashilSpacing.sm,
            ),
            controller: _tabs,
            tabs: [
              SupervisorCountTab(
                key: const Key('supervisor_attendance_tab_day'),
                label: l10n.attendance,
              ),
              SupervisorCountTab(
                key: const Key('supervisor_attendance_tab_corrections'),
                label: l10n.regTabHrRequests,
                count: _pendingCorrections,
              ),
              SupervisorCountTab(
                key: const Key('supervisor_attendance_tab_log'),
                label: l10n.regTabHrLog,
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(controller: _tabs, children: _pages),
        ),
      ],
    );
  }
}
