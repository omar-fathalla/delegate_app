// TAS-1139 (as TAS-403, TAS-670): the Delegates search must not keep its
// focus once a menu, sheet, dialog or page opens, or Flutter hands the focus
// back when that route closes and the keyboard reopens over the bottom tabs.
import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_bloc.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_event.dart';
import 'package:delegate_app/features/admin/presentation/bloc/admin_delegates_state.dart';
import 'package:delegate_app/features/admin/presentation/pages/admin_delegates_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_delegate_requests.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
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
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: 'seed-fake-co-alpha',
  companyName: 'Fake Company Alpha',
  status: DelegateStatus.active,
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
final _delegate = _person(
  uid: 'seed-fake-tas1139-del',
  fullName: 'Fake Delegate TAS-1139',
  role: UserRole.delegate,
  position: DelegatePosition.promoter,
);

const _search = ValueKey('admin_delegates_search');

bool _searchHasFocus(WidgetTester t) => t
    .widget<EditableText>(
      find.descendant(
        of: find.byKey(_search, skipOffstage: false),
        matching: find.byType(EditableText, skipOffstage: false),
        skipOffstage: false,
      ),
    )
    .focusNode
    .hasFocus;

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _pumpAndSearch(WidgetTester t) async {
  t.view.physicalSize = const Size(700, 1000);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      locale: const Locale('ar'),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AdminDelegatesScreen(adminDelegate: _supervisor),
    ),
  );
  await _settle(t);
  await t.enterText(find.byKey(_search), 'Fake');
  await _settle(t);
  expect(_searchHasFocus(t), isTrue);
}

void main() {
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    registerFallbackValue(
      const LoadCompanyDelegates(organizationUID: '', companyUID: ''),
    );
  });

  setUp(() {
    // TAS-1191: no base chain here, so edit and delete open the general way.
    FathallaDelegate.debugRepository = () =>
        FathallaFollowupRepository(firestore: FakeFirebaseFirestore());
    addTearDown(() => FathallaDelegate.debugRepository = null);
    final bloc = _FakeBloc();
    whenListen(
      bloc,
      const Stream<AdminDelegatesState>.empty(),
      initialState: AdminDelegatesLoaded(delegates: [_delegate]),
    );
    if (sl.isRegistered<AdminDelegatesBloc>()) {
      sl.unregister<AdminDelegatesBloc>();
    }
    sl.registerFactory<AdminDelegatesBloc>(() => bloc);
  });

  for (final action in [
    'delegate_action_penalty',
    'delegate_action_edit',
    'delegate_action_hold',
    'delegate_action_delete_request',
  ]) {
    testWidgets('$action closed after a search: no focus back', (t) async {
      await _pumpAndSearch(t);
      await t.tap(find.byKey(const Key('delegate_actions_menu')));
      await _settle(t);
      await t.tap(find.byKey(Key(action)));
      await _settle(t);
      await t.binding.handlePopRoute();
      await _settle(t);

      expect(find.byKey(const Key('delegate_actions_menu')), findsOneWidget);
      expect(_searchHasFocus(t), isFalse);
      expect(find.text('Fake'), findsOneWidget);
    });
  }

  testWidgets('the menu dismissed after a search: no focus back', (t) async {
    await _pumpAndSearch(t);
    await t.tap(find.byKey(const Key('delegate_actions_menu')));
    await _settle(t);
    await t.binding.handlePopRoute();
    await _settle(t);
    expect(_searchHasFocus(t), isFalse);
  });

  testWidgets('clearing the search drops the focus', (t) async {
    await _pumpAndSearch(t);
    await t.tap(find.byIcon(Icons.clear_rounded));
    await _settle(t);
    expect(_searchHasFocus(t), isFalse);
    expect(find.text('Fake'), findsNothing);
  });
}
