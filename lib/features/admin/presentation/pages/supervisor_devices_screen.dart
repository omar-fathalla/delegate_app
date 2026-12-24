import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/features/admin/presentation/pages/anti_fraud_audit_screen.dart';
import 'package:delegate_app/features/admin/presentation/widgets/supervisor_merged_tabs.dart';
import 'package:delegate_app/features/hr/presentation/pages/hr_device_unbind_requests_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

/// TAS-1129: the company supervisor's «طلبات فك وربط الأجهزة»: the unbind
/// requests, the delegates' bound devices and the security log, one tab each.
class SupervisorDevicesScreen extends StatefulWidget {
  const SupervisorDevicesScreen({
    super.key,
    required this.delegate,
    required this.pendingUnbinds,
    this.initialTab = unbindTab,
    this.firestore,
  });

  static const int unbindTab = 0;
  static const int bindingTab = 1;
  static const int auditTab = 2;

  final Delegate delegate;
  final ValueListenable<int> pendingUnbinds;
  final int initialTab;

  /// Tests pass a fake one.
  final FirebaseFirestore? firestore;

  @override
  State<SupervisorDevicesScreen> createState() =>
      _SupervisorDevicesScreenState();
}

class _SupervisorDevicesScreenState extends State<SupervisorDevicesScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 3,
    initialIndex: widget.initialTab,
    vsync: this,
  );
  late int _index = widget.initialTab;

  /// Null while there is nothing to export (or an export is running).
  final ValueNotifier<VoidCallback?> _export = ValueNotifier(null);

  /// Bumped by «تحديث»: the open tab is built again and re-reads its data.
  final List<int> _generation = [0, 0, 0];
  late final List<Widget> _pages = [for (var i = 0; i < 3; i++) _page(i)];

  Widget _page(int i) => KeepAliveTab(
    key: ValueKey('supervisor_devices_page_${i}_${_generation[i]}'),
    child: switch (i) {
      SupervisorDevicesScreen.unbindTab => HRDeviceUnbindRequestsScreen(
        hrDelegate: widget.delegate,
        showAppBar: false,
        showSummaryCards: false,
        firestore: widget.firestore,
      ),
      SupervisorDevicesScreen.bindingTab => AntiFraudAuditScreen(
        delegate: widget.delegate,
        section: AntiFraudSection.devices,
        firestore: widget.firestore,
      ),
      _ => AntiFraudAuditScreen(
        delegate: widget.delegate,
        section: AntiFraudSection.violations,
        exportAction: _export,
        firestore: widget.firestore,
      ),
    },
  );

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (_index == _tabs.index) return;
      FocusManager.instance.primaryFocus?.unfocus();
      setState(() => _index = _tabs.index);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _export.dispose();
    super.dispose();
  }

  void _refresh() {
    // The old audit page goes away; its export must not outlive it.
    if (_index == SupervisorDevicesScreen.auditTab) _export.value = null;
    setState(() {
      _generation[_index]++;
      _pages[_index] = _page(_index);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.hrShellDevicesTitle,
              style: theme.textTheme.titleMedium,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            if (widget.delegate.companyName.isNotEmpty)
              Text(
                widget.delegate.companyName,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('supervisor_devices_refresh'),
            icon: const Icon(Icons.refresh_rounded),
            tooltip: l10n.refreshAction,
            onPressed: _refresh,
          ),
          if (_index == SupervisorDevicesScreen.auditTab)
            ValueListenableBuilder<VoidCallback?>(
              valueListenable: _export,
              builder: (context, export, _) => IconButton(
                key: const Key('supervisor_devices_export'),
                icon: const Icon(Icons.file_download_outlined),
                tooltip: l10n.afExportExcel,
                onPressed: export,
              ),
            ),
        ],
        bottom: TabBar(
          key: const Key('supervisor_devices_tabs'),
          isScrollable: supervisorTabsScroll(context),
          labelPadding: const EdgeInsets.symmetric(
            horizontal: TashilSpacing.sm,
          ),
          controller: _tabs,
          tabs: [
            SupervisorCountTab(
              label: l10n.supervisorTabUnbinds,
              count: widget.pendingUnbinds,
            ),
            SupervisorCountTab(label: l10n.supervisorTabBinding),
            SupervisorCountTab(label: l10n.hrShellFraudWebTitle),
          ],
        ),
      ),
      body: TabBarView(controller: _tabs, children: [..._pages]),
    );
  }
}
