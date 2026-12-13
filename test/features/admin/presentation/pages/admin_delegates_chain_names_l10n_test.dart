// TAS-881: chain names on the Delegates screen follow the app language
// (card badge, linked-chains sheet, chain filter), while the filter and the
// counts still compare the same chain across languages («كارفور» and
// «Carrefour» are one chain) and a delegate linked to both copies shows the
// chain once.
import 'package:bloc_test/bloc_test.dart';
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
  List<String> allOrganizationNames = const [],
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
  allOrganizationNames: allOrganizationNames,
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

// Linked to Carrefour twice (Arabic and English copies) and to Zahran.
final _d1 = _person(
  uid: 'seed-fake-tas881-d1',
  fullName: 'Delegate One',
  role: UserRole.delegate,
  position: DelegatePosition.promoter,
  organizationUID: 'org-carrefour',
  organizationName: 'كارفور',
  allOrganizationNames: const ['كارفور', 'Carrefour', 'زهران'],
);
final _d2 = _person(
  uid: 'seed-fake-tas881-d2',
  fullName: 'Delegate Two',
  role: UserRole.delegate,
  position: DelegatePosition.promoter,
  organizationUID: 'org-zahran',
  organizationName: 'زهران',
);
final _d3 = _person(
  uid: 'seed-fake-tas881-d3',
  fullName: 'Delegate Three',
  role: UserRole.delegate,
  position: DelegatePosition.promoter,
  organizationUID: 'org-zahran',
  organizationName: 'Zahran Market',
);

Future<void> _pumpScreen(WidgetTester t, Locale locale) async {
  t.view.physicalSize = const Size(700, 1400);
  t.view.devicePixelRatio = 1.0;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: AdminDelegatesScreen(adminDelegate: _supervisor),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 500));
}

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

/// Opens the chain filter (showing [current]) and picks [label]; the menu
/// copy of an item is the last one in the tree.
Future<void> _pickChain(WidgetTester t, String current, String label) async {
  await t.tap(find.text(current).first);
  await _settle(t);
  await t.tap(find.text(label).last);
  await _settle(t);
}

void main() {
  late _FakeBloc bloc;

  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    registerFallbackValue(
      const LoadCompanyDelegates(organizationUID: '', companyUID: ''),
    );
  });

  setUp(() {
    bloc = _FakeBloc();
    whenListen(
      bloc,
      const Stream<AdminDelegatesState>.empty(),
      initialState: AdminDelegatesLoaded(delegates: [_d1, _d2, _d3]),
    );
    if (sl.isRegistered<AdminDelegatesBloc>()) {
      sl.unregister<AdminDelegatesBloc>();
    }
    sl.registerFactory<AdminDelegatesBloc>(() => bloc);
  });

  testWidgets('English: badges, sheet and filter show English chain names', (
    t,
  ) async {
    await _pumpScreen(t, const Locale('en'));

    // Card badges: Delegate One shows Carrefour once (no «+N» badge for the
    // duplicate copy) and Zahran; no Arabic chain name anywhere.
    expect(find.text('Carrefour'), findsWidgets);
    expect(find.text('Zahran Market'), findsWidgets);
    expect(find.text('كارفور'), findsNothing);
    expect(find.text('زهران ماركت'), findsNothing);
    expect(find.text('+1'), findsNothing);
    expect(find.text('+2'), findsNothing);

    // Linked-chains sheet of Delegate One.
    await t.tap(find.text('Carrefour').first);
    await _settle(t);
    expect(find.text('Carrefour'), findsWidgets);
    expect(find.text('Zahran Market'), findsWidgets);
    expect(find.text('كارفور'), findsNothing);
    await t.binding.handlePopRoute();
    await _settle(t);

    // Filter: counts compare the chain, not the display text.
    await t.tap(find.text('All chains (3)').first);
    await _settle(t);
    expect(find.text('Carrefour (1)'), findsWidgets);
    expect(find.text('Zahran Market (3)'), findsWidgets);
    await t.tap(find.text('Zahran Market (3)').last);
    await _settle(t);
    expect(find.text('Delegate One'), findsWidgets);
    expect(find.text('Delegate Two'), findsWidgets);
    expect(find.text('Delegate Three'), findsWidgets);

    await _pickChain(t, 'Zahran Market (3)', 'Carrefour (1)');
    expect(find.text('Delegate One'), findsWidgets);
    expect(find.text('Delegate Two'), findsNothing);
    expect(find.text('Delegate Three'), findsNothing);
  });

  testWidgets('Arabic: same chains, same counts, Arabic names', (t) async {
    await _pumpScreen(t, const Locale('ar'));

    expect(find.text('كارفور'), findsWidgets);
    expect(find.text('زهران ماركت'), findsWidgets);
    expect(find.text('Carrefour'), findsNothing);
    expect(find.text('Zahran Market'), findsNothing);

    await _pickChain(t, 'جميع السلاسل (3)', 'كارفور (1)');
    expect(find.text('Delegate One'), findsWidgets);
    expect(find.text('Delegate Two'), findsNothing);
    expect(find.text('Delegate Three'), findsNothing);
  });

  // TAS-922: two org docs that are the same chain («فتح الله (تجريبي)» and
  // «فتح الله ماركت (تجريبي)», both Fathalla) show as one filter entry. The
  // count and the filter already merged them, so two identical entries with
  // the same count looked like two chains.
  group('two docs of one chain', () {
    final f1 = _person(
      uid: 'seed-fake-tas922-d1',
      fullName: 'Fathalla One',
      role: UserRole.delegate,
      position: DelegatePosition.promoter,
      organizationUID: 'org-fathalla-demo',
      organizationName: 'فتح الله (تجريبي)',
    );
    final f2 = _person(
      uid: 'seed-fake-tas922-d2',
      fullName: 'Fathalla Two',
      role: UserRole.delegate,
      position: DelegatePosition.promoter,
      organizationUID: 'org-fathalla-market-demo',
      organizationName: 'فتح الله ماركت (تجريبي)',
    );

    // Matches its chain only by the doc id (no org name on the delegate).
    final f3 = _person(
      uid: 'seed-fake-tas922-d3',
      fullName: 'Fathalla Three',
      role: UserRole.delegate,
      position: DelegatePosition.promoter,
      organizationUID: 'org-fathalla-market-demo',
      organizationName: '',
    );

    setUp(() {
      whenListen(
        bloc,
        const Stream<AdminDelegatesState>.empty(),
        initialState: AdminDelegatesLoaded(delegates: [f1, f2, _d2, f3]),
      );
    });

    for (final (locale, all, fathalla, zahran) in [
      (
        const Locale('en'),
        'All chains (4)',
        'Fathalla Market (3)',
        'Zahran Market (1)',
      ),
      (
        const Locale('ar'),
        'جميع السلاسل (4)',
        'فتح الله ماركت (3)',
        'زهران ماركت (1)',
      ),
    ]) {
      testWidgets('one entry, union count (${locale.languageCode})', (t) async {
        await _pumpScreen(t, locale);
        await t.tap(find.text(all).first);
        await _settle(t);
        final menu = t.widget<DropdownMenu<String>>(
          find.byType(DropdownMenu<String>).first,
        );
        final labels = menu.dropdownMenuEntries.map((e) => e.label).toList();
        expect(labels, [all, fathalla, zahran]);

        await t.tap(find.text(fathalla).last);
        await _settle(t);
        expect(find.text('Fathalla One'), findsWidgets);
        expect(find.text('Fathalla Two'), findsWidgets);
        expect(find.text('Fathalla Three'), findsWidgets);
        expect(find.text('Delegate Two'), findsNothing);
      });
    }
  });
}
