import 'dart:async';

import 'package:delegate_app/core/design/app_localizations.dart';
import 'package:delegate_app/core/design/app_theme.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/home/presentation/widgets/chain_branches_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Delegate _member(String org, String name) => Delegate(
  uid: 'dlg_$org',
  firstName: 'مندوب',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مندوب تجريبي',
  nationalityID: '29001010100000',
  motherName: '',
  city: 'القاهرة',
  phoneNumber: '+201500000003',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: org,
  companyUID: 'comp1',
  organizationName: name,
  companyName: 'شركة',
  status: DelegateStatus.active,
  delegatePublicId: 'pub_$org',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'admin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.delegate,
);

Branch _branch(String id, String name, String org) => Branch(
  id: id,
  branchName: name,
  latitude: 30,
  longitude: 31,
  geofenceRadius: 150,
  organizationUID: org,
);

void main() {
  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 20; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
  }

  Future<void> pumpChip(
    WidgetTester tester, {
    required Delegate current,
    required ValueListenable<List<Delegate>> memberships,
    required ChainBranchesLoad load,
  }) async {
    tester.view.physicalSize = const Size(720, 1560);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: TashilTheme.light(),
        locale: TashilLocale.arabic,
        supportedLocales: TashilLocale.supported,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          ...TashilLocale.delegates,
        ],
        home: Scaffold(
          body: Center(
            child: HomeChainChip(
              current: current,
              memberships: memberships,
              loadBranches: load,
            ),
          ),
        ),
      ),
    );
    await settle(tester);
  }

  test('chainsOf keys by organizationUID, open chain first', () {
    final current = _member('b', 'جملة ماركت');
    final list = chainsOf(current, [
      _member('a', 'جملة ماركت'),
      _member('b', 'جملة ماركت'),
      _member('c', 'أ سلسلة'),
      _member('a', 'جملة ماركت'),
    ]);
    expect(list.map((d) => d.organizationUID), ['b', 'c', 'a']);
  });

  testWidgets('360 chains: one chip on the card, all in the sheet, search, '
      'and a chain loads only its own branches', (tester) async {
    final members = [
      _member('gomla1', 'جملة ماركت'),
      _member('gomla2', 'جملة ماركت'),
      for (var i = 0; i < 358; i++) _member('org$i', 'سلسلة رقم $i'),
    ];
    final loaded = <String>[];
    await pumpChip(
      tester,
      current: members.first,
      memberships: ValueNotifier(members),
      load: (org) async {
        loaded.add(org);
        return ChainBranches([
          _branch('$org-1', 'فرع المعادي $org', org),
          _branch('$org-2', 'فرع مدينة نصر $org', org),
        ]);
      },
    );

    // One chain chip only on the card.
    expect(find.byKey(const Key('home_chain_chip')), findsOneWidget);
    expect(find.text('سلسلة رقم 0'), findsNothing);

    await tester.tap(find.byKey(const Key('home_chain_chip')));
    await settle(tester);
    expect(find.text('سلاسلك وفروعها'), findsOneWidget);
    // Two chains with the same name stay two rows (keyed by id).
    expect(find.byKey(const ValueKey('chain_gomla1')), findsOneWidget);
    expect(find.byKey(const ValueKey('chain_gomla2')), findsOneWidget);
    // Lazy list: not all 360 rows are built.
    expect(find.byType(ListTile).evaluate().length, lessThan(60));
    expect(loaded, isEmpty, reason: 'branches load only when a chain opens');

    // Search reaches a chain far down the list.
    await tester.enterText(
      find.byKey(const Key('chain_sheet_search')),
      'رقم 357',
    );
    await settle(tester);
    expect(find.byKey(const ValueKey('chain_org357')), findsOneWidget);
    expect(find.byKey(const ValueKey('chain_org1')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('chain_org357')));
    await settle(tester);
    expect(loaded, ['org357']);
    expect(find.text('فرع المعادي org357'), findsOneWidget);
    expect(find.text('2 فرع'), findsOneWidget);

    // Branch search, then back to the chains.
    await tester.enterText(find.byKey(const Key('chain_sheet_search')), 'نصر');
    await settle(tester);
    expect(find.text('فرع المعادي org357'), findsNothing);
    expect(find.text('فرع مدينة نصر org357'), findsOneWidget);
    await tester.tap(find.byKey(const Key('chain_sheet_back')));
    await settle(tester);
    expect(find.text('سلاسلك وفروعها'), findsOneWidget);
  });

  testWidgets('one chain with many branches: the chip opens its branches '
      'straight away, no back button', (tester) async {
    final only = _member('solo', 'فتح الله ماركت');
    await pumpChip(
      tester,
      current: only,
      memberships: ValueNotifier([only]),
      load: (org) async => ChainBranches([
        for (var i = 0; i < 40; i++) _branch('b$i', 'فرع $i', org),
      ]),
    );
    await tester.tap(find.byKey(const Key('home_chain_chip')));
    await settle(tester);
    expect(find.text('40 فرع'), findsOneWidget);
    expect(find.text('فرع 0'), findsOneWidget);
    expect(find.byKey(const Key('chain_sheet_back')), findsNothing);
  });

  testWidgets('memberships refreshed while the sheet is open', (tester) async {
    final current = _member('a', 'سلسلة أ');
    final notifier = ValueNotifier<List<Delegate>>([current]);
    final completer = Completer<ChainBranches>();
    await pumpChip(
      tester,
      current: current,
      memberships: notifier,
      load: (org) =>
          org == 'a' ? completer.future : Future.value(const ChainBranches([])),
    );
    await tester.tap(find.byKey(const Key('home_chain_chip')));
    await settle(tester);
    // Cache had one chain: its branches (loading).
    expect(find.byKey(const Key('chain_sheet_back')), findsNothing);

    // The server refresh brings a second chain: back to the chains is
    // possible now, and the new chain shows.
    notifier.value = [current, _member('b', 'سلسلة ب')];
    await settle(tester);
    expect(find.byKey(const Key('chain_sheet_back')), findsOneWidget);
    await tester.tap(find.byKey(const Key('chain_sheet_back')));
    await settle(tester);
    expect(find.byKey(const ValueKey('chain_b')), findsOneWidget);

    // An open chain that disappears from the refresh goes back to the list.
    await tester.tap(find.byKey(const ValueKey('chain_b')));
    await settle(tester);
    expect(find.text('مفيش فروع متسجلة للسلسلة دي'), findsOneWidget);
    notifier.value = [current, _member('c', 'سلسلة ج')];
    await settle(tester);
    expect(find.text('سلاسلك وفروعها'), findsOneWidget);
    expect(find.byKey(const ValueKey('chain_c')), findsOneWidget);
    completer.complete(const ChainBranches([]));
  });

  testWidgets('both branch reads failed: a load error, not «no branches»', (
    tester,
  ) async {
    final only = _member('solo', 'سلسلة');
    await pumpChip(
      tester,
      current: only,
      memberships: ValueNotifier([only]),
      load: (_) async => const ChainBranches([], failed: true),
    );
    await tester.tap(find.byKey(const Key('home_chain_chip')));
    await settle(tester);
    expect(find.textContaining('الفروع ماتحمّلتش'), findsOneWidget);
  });
}
