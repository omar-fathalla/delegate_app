import 'package:collection/collection.dart';
import 'package:material_ui/material_ui.dart';
import 'package:delegate_app/core/design/bidi.dart';
import 'package:delegate_app/core/design/money.dart';
import 'package:delegate_app/core/design/tokens.dart';
import 'package:delegate_app/core/design/widgets/desktop_page.dart';
import 'package:delegate_app/core/design/widgets/desktop_table.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/skeleton.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import '../bloc/photo_permission_bloc.dart';
import '../../domain/entities/photo_permission.dart';

import 'package:delegate_app/core/design/widgets/snackbars.dart';
import 'package:delegate_app/core/utils/file_download_helper.dart';

bool _isGlobalReportViewer(Delegate d) =>
    d.role == UserRole.superAdmin || d.role == UserRole.technicalSupport;

/// TAS-266: only super admin / technical support may load the unfiltered
/// report. Everyone else (branches marketing manager, marketing, org admin)
/// is scoped to their own organization, or their company when they have one.
@visibleForTesting
String reportOrgScope(Delegate d) =>
    _isGlobalReportViewer(d) ? '' : d.organizationUID;

@visibleForTesting
String reportCompanyScope(Delegate d) =>
    _isGlobalReportViewer(d) ? '' : d.companyUID;

class SuperAdminPermissionsReportScreen extends StatefulWidget {
  final Delegate delegate;

  /// Inside the manager's desktop shell (TAS-1167): no app bar of its own.
  final bool desktop;

  const SuperAdminPermissionsReportScreen({
    super.key,
    required this.delegate,
    this.desktop = false,
  });

  @override
  State<SuperAdminPermissionsReportScreen> createState() =>
      _SuperAdminPermissionsReportScreenState();
}

class _SuperAdminPermissionsReportScreenState
    extends State<SuperAdminPermissionsReportScreen> {
  final Map<String, int?> _companyCodes = {};
  final Set<String> _fetchingCompanyUIDs = {};

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  void _loadData() {
    context.read<PhotoPermissionBloc>().add(
      LoadPermissionsRequested(
        organizationUID: reportOrgScope(widget.delegate),
        companyUID: reportCompanyScope(widget.delegate),
      ),
    );
  }

  Future<void> _fetchCompanyCodes(List<PhotoPermission> permissions) async {
    final toFetch = <PhotoPermission>[];
    for (final p in permissions) {
      if (p.companyCode != null) {
        _companyCodes[p.companyUID] = p.companyCode;
        continue;
      }
      if (p.companyUID.isNotEmpty &&
          !_companyCodes.containsKey(p.companyUID) &&
          !_fetchingCompanyUIDs.contains(p.companyUID)) {
        _fetchingCompanyUIDs.add(p.companyUID);
        toFetch.add(p);
      }
    }

    if (toFetch.isEmpty) return;

    final firestore = FirebaseFirestore.instance;
    await Future.wait(
      toFetch.map((p) async {
        try {
          final compDoc = await firestore
              .collection('organizations')
              .doc(p.organizationUID)
              .collection('companies')
              .doc(p.companyUID)
              .get();
          final data = compDoc.data();
          final rawCode =
              data?['code'] ??
              data?['companyCodeInOrg'] ??
              data?['companyCode'];
          _companyCodes[p.companyUID] = rawCode != null
              ? int.tryParse(rawCode.toString())
              : null;
        } catch (_) {
          _companyCodes[p.companyUID] = null;
        } finally {
          _fetchingCompanyUIDs.remove(p.companyUID);
        }
      }),
    );

    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _exportToCSV(List<PhotoPermission> activePermissions) async {
    final l10n = AppLocalizations.of(context)!;
    try {
      // UTF-8 BOM to make Arabic characters load correctly in Excel
      final csvHeader = '\uFEFF${l10n.permReportCsvHeader}\n';
      final csvRows = activePermissions
          .map((p) {
            final name = p.companyName.replaceAll(',', ' ');
            return '$name,${_code(p)},$_monthlyFee';
          })
          .join('\n');

      final csvContent = '$csvHeader$csvRows';

      // TAS-1166: a browser has no temporary folder, so the file goes through
      // the shared helper (download on web, share sheet on the phone).
      await FileDownloadHelper.downloadString(
        content: csvContent,
        fileName: 'photo_permissions_billing.csv',
        shareText: l10n.permReportShareText,
      );
    } catch (e) {
      if (mounted) {
        showTashilSnackBar(context, l10n.permReportExportFailed);
      }
    }
  }

  /// The price of one active company per month, in pounds.
  static const _monthlyFee = 500;

  /// One billed line per company: the approved permissions of the viewer's
  /// organization, the first of each company.
  List<PhotoPermission> _billed(List<PhotoPermission> all) {
    final org = widget.delegate.organizationUID;
    final byCompany = <String, PhotoPermission>{};
    for (final p in all) {
      if (org.isNotEmpty && p.organizationUID != org) continue;
      if (p.status.toLowerCase() != 'approved') continue;
      byCompany.putIfAbsent(p.companyUID, () => p);
    }
    return byCompany.values.toList();
  }

  String _code(PhotoPermission p) =>
      _companyCodes[p.companyUID]?.toString() ??
      p.companyCode?.toString() ??
      '-';

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return BlocBuilder<PhotoPermissionBloc, PhotoPermissionState>(
      builder: (context, state) {
        final billed = state is PhotoPermissionsLoaded
            ? _billed(state.permissions)
            : const <PhotoPermission>[];
        if (billed.isNotEmpty) _fetchCompanyCodes(billed);
        final refresh = IconButton(
          key: const Key('permissions_report_refresh'),
          tooltip: l10n.refreshAction,
          onPressed: _loadData,
          icon: const Icon(Icons.refresh_rounded),
        );

        if (widget.desktop) {
          return DesktopContent(
            builder: (context, margin, width) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: margin),
                  child: DesktopToolbar(
                    actions: [
                      if (billed.isNotEmpty)
                        FilledButton.icon(
                          key: const Key('permissions_report_export'),
                          onPressed: () => _exportToCSV(billed),
                          icon: const Icon(Icons.file_download_rounded),
                          label: Text(l10n.permReportExport),
                        ),
                      refresh,
                    ],
                  ),
                ),
                Expanded(child: _content(l10n, state, billed, margin, width)),
              ],
            ),
          );
        }

        return Scaffold(
          backgroundColor: Theme.of(context).colorScheme.surfaceContainerLowest,
          appBar: AppBar(title: Text(l10n.permReportTitle), actions: [refresh]),
          body: SafeArea(
            top: false,
            child: LayoutBuilder(
              builder: (context, c) => _content(
                l10n,
                state,
                billed,
                TashilSpacing.page,
                c.maxWidth - 2 * TashilSpacing.page,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _content(
    AppLocalizations l10n,
    PhotoPermissionState state,
    List<PhotoPermission> billed,
    double margin,
    double width,
  ) {
    final theme = Theme.of(context);
    final padding = EdgeInsetsDirectional.fromSTEB(
      margin,
      widget.desktop ? 0 : TashilSpacing.page,
      margin,
      TashilSpacing.xxl,
    );

    if (state is PhotoPermissionError) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.error_outline_rounded,
            title: state.message,
            action: FilledButton.tonalIcon(
              onPressed: _loadData,
              icon: const Icon(Icons.refresh_rounded),
              label: Text(l10n.retry),
            ),
          ),
        ),
      );
    }
    if (state is PhotoPermissionLoading) {
      return ListView(
        padding: padding,
        children: const [
          SummaryCardSkeleton(),
          SummaryCardSkeleton(),
          SummaryCardSkeleton(),
        ],
      );
    }
    if (state is! PhotoPermissionsLoaded) return const SizedBox.shrink();
    if (billed.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.analytics_rounded,
            title: l10n.permReportEmpty,
          ),
        ),
      );
    }

    String money(int pounds) =>
        Money.formatEgp(pounds.toDouble(), currency: l10n.hrPayCurrencySuffix);
    final columns = [
      DesktopTableColumn(l10n.afCsvCompany, flex: 3),
      DesktopTableColumn(l10n.sapCompanyCode),
      DesktopTableColumn(l10n.permReportMonthlyValue),
    ];
    final table = widget.desktop && DesktopTable.fits(context, width);
    final cardColumns = desktopCardColumns(context, width);
    final cards = [
      SummaryCard(
        icon: Icons.apartment_rounded,
        title: l10n.permReportActiveCompanies,
        titleMaxLines: 2,
        trailingValue: '${billed.length}',
      ),
      SummaryCard(
        icon: Icons.payments_rounded,
        title: l10n.permReportTotalDeduction,
        titleMaxLines: 2,
        trailingValue: money(billed.length * _monthlyFee),
      ),
    ];
    final head = <Widget>[
      for (final row in cards.slices(cardColumns))
        desktopCardRow(row, columns: cardColumns),
      Padding(
        padding: const EdgeInsets.symmetric(vertical: TashilSpacing.sm),
        child: Row(
          children: [
            Expanded(
              child: Text(
                l10n.permReportDetails,
                style: theme.textTheme.titleMedium,
              ),
            ),
            if (!widget.desktop)
              IconButton.filled(
                key: const Key('permissions_report_export'),
                onPressed: () => _exportToCSV(billed),
                icon: const Icon(Icons.file_download_rounded),
                tooltip: l10n.permReportExport,
              ),
          ],
        ),
      ),
      if (table) DesktopTableHeader(columns: columns),
    ];

    return ListView.builder(
      padding: padding,
      itemCount: head.length + billed.length,
      itemBuilder: (context, index) {
        if (index < head.length) return head[index];
        final p = billed[index - head.length];
        final key = ValueKey('permissions_report_${p.companyUID}');
        final code = Bidi.ltr(_code(p));
        if (table) {
          return DesktopTableRow(
            key: key,
            columns: columns,
            last: p == billed.last,
            cells: [
              DesktopTableText(p.companyName, strong: true),
              DesktopTableText(code),
              DesktopTableText(money(_monthlyFee)),
            ],
          );
        }
        return SummaryCard(
          key: key,
          icon: Icons.apartment_rounded,
          title: p.companyName,
          titleMaxLines: 2,
          facts: [
            SummaryFact(label: l10n.sapCompanyCode, value: code),
            SummaryFact(
              label: l10n.permReportMonthlyValue,
              value: money(_monthlyFee),
            ),
          ],
        );
      },
    );
  }
}
