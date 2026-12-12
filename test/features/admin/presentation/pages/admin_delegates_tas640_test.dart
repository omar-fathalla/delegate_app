// TAS-640
import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/core/design/widgets/empty_state.dart';
import 'package:delegate_app/core/design/widgets/summary_card.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_state.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _FakeBloc extends MockBloc<AdminDelegatesEvent, AdminDelegatesState>
    implements AdminDelegatesBloc {}

Delegate _person({
  required String uid,
  required String fullName,
  required UserRole role,
  required DelegatePosition position,
  String organizationUID = 'seed-fake-hr-org',
  String organizationName = 'Fake Test Organization',
  DelegateStatus status = DelegateStatus.active,
}) => Delegate(
  uid: uid,
  firstName: fullName.split(' ').first,
  middleName: '',
  lastName: fullName.split(' ').last,
  fullName: fullName,
  nationalityID: '784199012345678',
  motherName: '',
  city: '',
  phoneNumber: '0501234567',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1990),
  organizationUID: organizationUID,
  organizationName: organizationName,
  companyUID: 'seed-fake-co-alpha',
  companyName: 'Fake Company Alpha',
  status: status,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

final _supervisor = _person(
  uid: 'seed-fake-supervisor-alpha',
  fullName: 'Khalid Rahman',
  role: UserRole.admin,
  position: DelegatePosition.supervisor,
);

Delegate _del(String uid, String name, String org, DelegateStatus status) {
  return _person(
    uid: uid,
    fullName: name,
    role: UserRole.delegate,
    position: DelegatePosition.promoter,
    organizationUID: org,
    organizationName: org == 'seed-fake-tas640-org-a'
        ? 'Fake Chain A'
        : 'Fake Chain B',
    status: status,
  );
}

/// TAS-640: chain filter is a full-width DropdownMenu, status filter is
/// FilterChips, delegate cards are SummaryCards, empty list is EmptyState.
void main() {
  late _FakeBloc bloc;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    registerFallbackValue(
      const LoadCompanyDelegates(organizationUID: '', companyUID: ''),
    );
  });

  void useDelegates(List<Delegate> delegates) {
    bloc = _FakeBloc();
    whenListen(
      bloc,
      const Stream<AdminDelegatesState>.empty(),
      initialState: AdminDelegatesLoaded(delegates: delegates),
    );
    if (sl.isRegistered<AdminDelegatesBloc>()) {
      sl.unregister<AdminDelegatesBloc>();
    }
    sl.registerFactory<AdminDelegatesBloc>(() => bloc);
  }

  Future<void> pump(WidgetTester t, {Widget Function(Widget)? wrap}) async {
    t.view.physicalSize = const Size(400, 1200);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    final screen = AdminDelegatesScreen(adminDelegate: _supervisor);
    await t.pumpWidget(
      MaterialApp(
        locale: const Locale('ar'),
        localizationsDelegates: appLocalizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: wrap == null ? screen : wrap(screen),
      ),
    );
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
  }

  final three = [
    _del(
      'seed-fake-tas640-d1',
      'Fake Delegate One',
      'seed-fake-tas640-org-a',
      DelegateStatus.active,
    ),
    _del(
      'seed-fake-tas640-d2',
      'Fake Delegate Two',
      'seed-fake-tas640-org-b',
      DelegateStatus.suspended,
    ),
    _del(
      'seed-fake-tas640-d3',
      'Fake Delegate Three',
      'seed-fake-tas640-org-a',
      DelegateStatus.pending,
    ),
  ];

  Finder card(String uid) => find.byKey(ValueKey('admin_delegate_card_$uid'));

  testWidgets('cards are SummaryCards, filters are DropdownMenu + chips', (
    t,
  ) async {
    useDelegates(three);
    await pump(t);
    expect(find.byType(SummaryCard), findsNWidgets(3));
    expect(find.byType(DropdownMenu<String>), findsOneWidget);
    expect(find.byType(DropdownButton<String?>), findsNothing);
    expect(
      find.byType(FilterChip),
      findsNWidgets(DelegateStatus.values.length),
    );
    expect(find.text('نشط (1)'), findsOneWidget);
    expect(find.text('موقوف (1)'), findsOneWidget);
  });

  testWidgets('status chip filters; tapping it again shows all', (t) async {
    useDelegates(three);
    await pump(t);
    await t.ensureVisible(find.text('موقوف (1)'));
    await t.pumpAndSettle();
    await t.tap(find.text('موقوف (1)'));
    await t.pumpAndSettle();
    expect(card('seed-fake-tas640-d2'), findsOneWidget);
    expect(card('seed-fake-tas640-d1'), findsNothing);
    expect(card('seed-fake-tas640-d3'), findsNothing);
    expect(
      t
          .widget<FilterChip>(find.widgetWithText(FilterChip, 'موقوف (1)'))
          .selected,
      isTrue,
    );

    await t.ensureVisible(find.text('موقوف (1)'));
    await t.pumpAndSettle();
    await t.tap(find.text('موقوف (1)'));
    await t.pumpAndSettle();
    expect(find.byType(SummaryCard), findsNWidgets(3));
  });

  testWidgets('chain menu filters, and «all» brings every chain back', (
    t,
  ) async {
    useDelegates(three);
    await pump(t);
    final chainA = '${formatChainDisplayName('Fake Chain A')} (2)';
    await t.tap(find.byType(DropdownMenu<String>));
    await t.pumpAndSettle();
    await t.tap(find.text(chainA).last);
    await t.pumpAndSettle();
    expect(card('seed-fake-tas640-d1'), findsOneWidget);
    expect(card('seed-fake-tas640-d3'), findsOneWidget);
    expect(card('seed-fake-tas640-d2'), findsNothing);
    // The field shows the chosen chain.
    expect(
      t
          .widget<DropdownMenu<String>>(find.byType(DropdownMenu<String>))
          .initialSelection,
      'seed-fake-tas640-org-a',
    );

    await t.tap(find.byType(DropdownMenu<String>));
    await t.pumpAndSettle();
    await t.tap(find.text('جميع السلاسل (3)').last);
    await t.pumpAndSettle();
    expect(find.byType(SummaryCard), findsNWidgets(3));
  });

  testWidgets('chain menu text follows a refresh with new counts', (t) async {
    final controller = StreamController<AdminDelegatesState>();
    addTearDown(controller.close);
    bloc = _FakeBloc();
    whenListen(
      bloc,
      controller.stream,
      initialState: AdminDelegatesLoaded(delegates: three.take(2).toList()),
    );
    if (sl.isRegistered<AdminDelegatesBloc>()) {
      sl.unregister<AdminDelegatesBloc>();
    }
    sl.registerFactory<AdminDelegatesBloc>(() => bloc);
    await pump(t);
    String fieldText() => t
        .widget<TextField>(
          find.descendant(
            of: find.byType(DropdownMenu<String>),
            matching: find.byType(TextField),
          ),
        )
        .controller!
        .text;
    expect(fieldText(), 'جميع السلاسل (2)');
    controller.add(AdminDelegatesLoaded(delegates: three));
    await t.pumpAndSettle();
    expect(fieldText(), 'جميع السلاسل (3)');
  });

  testWidgets('desktop list-detail: the selected card is marked', (t) async {
    useDelegates(three);
    await pump(
      t,
      wrap: (child) => AdminDelegateSelectionScope(
        selectedUid: 'seed-fake-tas640-d2',
        onSelect: (_) {},
        child: child,
      ),
    );
    SummaryCard summary(String uid) => t.widget<SummaryCard>(card(uid));
    expect(summary('seed-fake-tas640-d2').selected, isTrue);
    expect(summary('seed-fake-tas640-d1').selected, isFalse);
  });

  testWidgets('no delegates: EmptyState with the same text', (t) async {
    useDelegates(const []);
    await pump(t);
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.byIcon(Icons.people_outline_rounded), findsOneWidget);
  });

  testWidgets('no match for the filter: EmptyState «no results»', (t) async {
    useDelegates(three);
    await pump(t);
    await t.ensureVisible(find.text('مرفوض (0)'));
    await t.pumpAndSettle();
    await t.tap(find.text('مرفوض (0)'));
    await t.pumpAndSettle();
    expect(find.byType(EmptyState), findsOneWidget);
    expect(find.byIcon(Icons.search_off_rounded), findsOneWidget);
  });

  testWidgets('one chain: status icon and chain share one line', (t) async {
    useDelegates(three);
    await pump(t);
    final c = card('seed-fake-tas640-d1');
    final icon = find.descendant(of: c, matching: find.byType(Tooltip)).first;
    final chain = find.descendant(
      of: c,
      matching: find.text(formatChainDisplayName('Fake Chain A')),
    );
    expect(chain, findsOneWidget);
    expect((t.getCenter(icon).dy - t.getCenter(chain).dy).abs(), lessThan(12));
  });
}
