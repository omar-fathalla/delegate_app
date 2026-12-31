// TAS-754: the supervisor's Delegates tab is fully English when the app is
// English (Serco demo: Delegates ← ⋮ ← Suspend). Renders the real screen and
// card, opens ⋮ and every sheet or dialog it opens, and fails on any Arabic
// letter. The Arabic run pins the texts the Maestro journeys match
// (dev-supervisor-2-delegates, dev-supervisor-6-penalties-devices-photos).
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

import '../../../../helpers/server_unreachable_failures.dart';

class _FakeBloc extends MockBloc<AdminDelegatesEvent, AdminDelegatesState>
    implements AdminDelegatesBloc {}

final _arabic = RegExp('[؀-ۿ]');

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
  uid: 'seed-fake-tas754-del',
  fullName: 'Fake Delegate TAS-754',
  role: UserRole.delegate,
  position: DelegatePosition.promoter,
);

/// Every visible string: Text / RichText content and tooltip messages.
List<String> _visibleStrings(WidgetTester t) {
  final out = <String>[];
  for (final w in t.widgetList<Text>(find.byType(Text))) {
    out.add(w.data ?? w.textSpan?.toPlainText() ?? '');
  }
  for (final w in t.widgetList<RichText>(find.byType(RichText))) {
    out.add(w.text.toPlainText());
  }
  for (final w in t.widgetList<Tooltip>(find.byType(Tooltip))) {
    out.add(w.message ?? '');
  }
  return out;
}

void _expectNoArabic(WidgetTester t, String where) {
  final bad = _visibleStrings(t).where(_arabic.hasMatch).toSet();
  expect(bad, isEmpty, reason: 'Arabic text on $where: $bad');
}

Future<void> _pumpScreen(WidgetTester t, Locale locale) async {
  t.view.physicalSize = const Size(700, 1000);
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

Future<void> _openMenu(WidgetTester t) async {
  await t.tap(find.byKey(const Key('delegate_actions_menu')));
  await _settle(t);
}

Future<void> _closeOverlay(WidgetTester t) async {
  await t.binding.handlePopRoute();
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
    // TAS-1191: no base chain here, so edit and delete open the general way.
    FathallaDelegate.debugRepository = () =>
        FathallaFollowupRepository(firestore: FakeFirebaseFirestore());
    addTearDown(() => FathallaDelegate.debugRepository = null);
    bloc = _FakeBloc();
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

  testWidgets(
    'English: tab, ⋮ menu, suspend dialog and sheets have no Arabic',
    (t) async {
      await _pumpScreen(t, const Locale('en'));
      expect(find.text('Fake Delegate TAS-754'), findsWidgets);
      expect(
        find.text(
          'Follow up approval requests and new delegates (pending / approved)',
        ),
        findsOneWidget,
      );
      expect(find.text('All chains (1)'), findsWidgets);
      // TAS-640: status filter is FilterChips with counts (no «all» entry).
      expect(find.text('Active (1)'), findsOneWidget);
      _expectNoArabic(t, 'the Delegates tab');

      // ⋮ menu.
      await _openMenu(t);
      expect(find.text('Edit details'), findsOneWidget);
      expect(find.text('Add penalty'), findsOneWidget);
      expect(find.text('Suspend delegate'), findsOneWidget);
      _expectNoArabic(t, 'the ⋮ menu');

      // Suspend → confirm dialog (the demo step).
      await t.tap(find.byKey(const Key('delegate_action_hold')));
      await _settle(t);
      expect(find.text('Confirm suspend'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(
        find.textContaining('Suspend delegate "Fake Delegate TAS-754"?'),
        findsOneWidget,
      );
      _expectNoArabic(t, 'the suspend dialog');
      await t.tap(find.text('Cancel'));
      await _settle(t);

      // Add penalty sheet, with the violation types opened.
      await _openMenu(t);
      await t.tap(find.byKey(const Key('delegate_action_penalty')));
      await _settle(t);
      await t.tap(find.byKey(const Key('supervisor_penalty_category')));
      await _settle(t);
      expect(find.text('Branch rule violation'), findsWidgets);
      expect(find.text('Other'), findsWidgets);
      _expectNoArabic(t, 'the penalty sheet');
      await _closeOverlay(t); // dropdown
      await _closeOverlay(t); // sheet

      // Edit delegate details screen.
      await _openMenu(t);
      await t.tap(find.byKey(const Key('delegate_action_edit')));
      await _settle(t);
      expect(find.text('Edit delegate details'), findsOneWidget);
      expect(find.text('ID number'), findsOneWidget);
      _expectNoArabic(t, 'the edit delegate screen');
      await _closeOverlay(t);

      // Delete request sheet.
      await _openMenu(t);
      await t.tap(find.byKey(const Key('delegate_action_delete_request')));
      await _settle(t);
      expect(find.text('Send deletion request'), findsOneWidget);
      _expectNoArabic(t, 'the delete request sheet');
      await _closeOverlay(t);
    },
  );

  testWidgets('Arabic keeps the texts the Maestro journeys match', (t) async {
    await _pumpScreen(t, const Locale('ar'));
    expect(
      find.text(
        'متابعة طلبات الاعتمادات والمناديب الجدد (قيد الانتظار / المعتمدة)',
      ),
      findsOneWidget,
    );
    expect(find.text('جميع السلاسل (1)'), findsWidgets);
    expect(find.text('نشط (1)'), findsOneWidget);
    await _openMenu(t);
    expect(find.text('تعديل البيانات'), findsOneWidget);
    expect(find.text('الاسم أو الموبايل أو الصور'), findsOneWidget);
    expect(find.text('إضافة جزاء'), findsOneWidget);
    expect(find.text('إيقاف المندوب'), findsOneWidget);
    expect(find.text('بيوقف الحساب ويسجّل خروجه'), findsOneWidget);
    expect(find.text('طلب حذف'), findsOneWidget);
    await t.tap(find.byKey(const Key('delegate_action_hold')));
    await _settle(t);
    expect(find.text('إيقاف المندوب'), findsOneWidget); // dialog title
    expect(find.text('تأكيد إيقاف'), findsOneWidget);
    expect(find.text('إلغاء'), findsOneWidget);
    expect(
      find.text(
        'هل تريد إيقاف المندوب "Fake Delegate TAS-754"؟\n\n'
        'سيتم إيقاف حساب المندوب وتسجيل خروجه. إذا كان عليه إيقاف آخر '
        '(مثل انتهاء الاشتراك) فسيبقى موقوفاً حتى تُرفع كل أسباب الإيقاف.',
      ),
      findsOneWidget,
    );
  });

  // TAS-1093: offline, the load error is the data layer's «server not
  // reached» text, in English in English and the same Arabic in Arabic.
  group('server not reached (TAS-1093)', () {
    void listenError() {
      whenListen(
        bloc,
        const Stream<AdminDelegatesState>.empty(),
        initialState: AdminDelegatesError(
          message: firestoreUnreachableFailure().message,
        ),
      );
    }

    testWidgets('English: the error is English', (t) async {
      useAppLanguage('en');
      listenError();
      await _pumpScreen(t, const Locale('en'));
      expect(
        find.text(
          'No internet connection, or the server is temporarily unavailable. '
          'Check your network.',
        ),
        findsOneWidget,
      );
      _expectNoArabic(t, 'the offline error');
    });

    testWidgets('Arabic: the error is the same Arabic text', (t) async {
      listenError();
      await _pumpScreen(t, const Locale('ar'));
      expect(
        find.text(
          'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. '
          'يرجى التحقق من الشبكة.',
        ),
        findsOneWidget,
      );
    });
  });
}
