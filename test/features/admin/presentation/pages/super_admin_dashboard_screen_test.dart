// TAS-994: the super admin / technical support home renders with injected
// fakes (FakeFirebaseFirestore + MockFirebaseAuth), so the real screen is
// checked in English and Arabic:
// - English: no Arabic letter in any visible text except data (the name);
// - Arabic: the texts are unchanged, character for character;
// - a load error shows a translated message without the exception text;
// - the delegates chip pluralises 0 / 1 / 5 in English.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/admin/presentation/pages/super_admin_dashboard_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_ar.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _arabic = RegExp('[\\u0600-\\u06FF]');

/// Data, not UI text: allowed to stay Arabic in English.
const _name = 'أحمد';
const _org = 'seed-fake-tas994-org';
const _rawError = 'permission-denied: TAS994 raw exception detail';

Delegate _person(UserRole role) => Delegate(
  uid: 'seed-fake-tas994-${role.name}',
  firstName: _name,
  middleName: '',
  lastName: 'Fake',
  fullName: '$_name Fake',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000994',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: role == UserRole.superAdmin ? _org : '',
  organizationName: '',
  companyUID: '',
  companyName: '',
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

Future<FakeFirebaseFirestore> _seed({int delegates = 3}) async {
  final db = FakeFirebaseFirestore();
  for (var i = 0; i < delegates; i++) {
    await db
        .collection('organizations')
        .doc(_org)
        .collection('companies')
        .doc('seed-fake-tas994-co')
        .collection('delegates')
        .doc('seed-fake-tas994-d$i')
        .set({'organizationUID': _org, 'isDeductedFromCompany': i == 0});
  }
  await db.collection('feedbacks').doc('seed-fake-tas994-fb').set({
    'userId': 'seed-fake-tas994-user',
    'userName': 'Fake User',
    'userEmail': 'fake-tas994@example.com',
    'type': 'other',
    'content': 'Fake feedback',
    'status': 'pending',
    'createdAt': Timestamp.fromDate(DateTime(2026, 12, 1)),
  });
  return db;
}

/// Every collection read fails, like a rules denial or no network.
class _FailingFirestore extends Fake implements FirebaseFirestore {
  @override
  CollectionReference<Map<String, dynamic>> collection(String path) =>
      throw FirebaseException(plugin: 'cloud_firestore', message: _rawError);

  @override
  Query<Map<String, dynamic>> collectionGroup(String path) =>
      throw FirebaseException(plugin: 'cloud_firestore', message: _rawError);
}

Future<void> _pump(
  WidgetTester t, {
  required UserRole role,
  required Locale locale,
  required FirebaseFirestore db,
}) async {
  // Tall view: the ListView builds every card and quick action.
  t.view.physicalSize = const Size(400, 4000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final original = FlutterError.onError;
  FlutterError.onError = (details) {
    // The test font draws every glyph as a full square (layout at 360dp is
    // checked on the emulator, not here).
    if (details.exceptionAsString().contains('overflowed')) return;
    original?.call(details);
  };
  addTearDown(() => FlutterError.onError = original);
  await t.pumpWidget(
    MaterialApp(
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        body: SuperAdminDashboardScreen(
          delegate: _person(role),
          firestore: db,
          auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser()),
        ),
      ),
    ),
  );
  for (var i = 0; i < 10; i++) {
    await t.pump(const Duration(milliseconds: 50));
  }
}

/// Unmount so dispose() cancels the periodic pending-requests timer.
Future<void> _unmount(WidgetTester t) async {
  await t.pumpWidget(const SizedBox());
}

List<String> _texts(WidgetTester t) => [
  for (final w in t.widgetList<Text>(find.byType(Text)))
    w.data ?? w.textSpan?.toPlainText() ?? '',
];

void main() {
  setUp(SuperAdminDashboardScreen.resetCacheForTesting);

  for (final role in [UserRole.superAdmin, UserRole.technicalSupport]) {
    testWidgets('${role.name}: English home has no Arabic except data', (
      t,
    ) async {
      await _pump(t, role: role, locale: const Locale('en'), db: await _seed());
      final en = AppLocalizationsEn();
      final texts = _texts(t);
      expect(texts, contains(en.sadWelcome(_name)));
      expect(texts, contains(en.sadQuickActions));
      if (role == UserRole.technicalSupport) {
        // Latest feedback card: type / status labels follow the language.
        expect(texts, containsAll(['Other', 'Pending']));
      }
      final offenders = texts
          .map((s) => s.replaceAll(_name, ''))
          .where(_arabic.hasMatch)
          .toList();
      expect(offenders, isEmpty);
      await _unmount(t);
    });

    testWidgets('${role.name}: Arabic home keeps the Arabic texts', (t) async {
      await _pump(t, role: role, locale: const Locale('ar'), db: await _seed());
      final ar = AppLocalizationsAr();
      final texts = _texts(t);
      // Character-for-character, as Maestro flows match them.
      expect(texts, contains('أهلاً بك، $_name'));
      expect(texts, contains('إجراءات سريعة'));
      expect(texts, contains(ar.sadQuickActions));
      if (role == UserRole.superAdmin) {
        expect(texts, contains('إحصائيات إيصالات الدفع'));
        expect(texts, contains('3 مندوب'));
      } else {
        expect(texts, contains(ar.sadFeedbackStatsTitle));
        // Latest feedback card: type / status labels stay Arabic.
        expect(texts, containsAll(['أخرى', 'قيد المراجعة']));
      }
      await _unmount(t);
    });
  }

  testWidgets('load error in English: translated, no exception text', (
    t,
  ) async {
    await _pump(
      t,
      role: UserRole.technicalSupport,
      locale: const Locale('en'),
      db: _FailingFirestore(),
    );
    final en = AppLocalizationsEn();
    expect(find.text(en.sadStatsLoadFailed), findsOneWidget);
    expect(find.text(en.retry), findsOneWidget);
    final texts = _texts(t);
    expect(texts.where((s) => s.contains('TAS994')), isEmpty);
    expect(texts.where((s) => s.contains('permission-denied')), isEmpty);
    expect(texts.where(_arabic.hasMatch), isEmpty);
    await _unmount(t);
  });

  testWidgets('load error in Arabic keeps the Arabic message', (t) async {
    await _pump(
      t,
      role: UserRole.technicalSupport,
      locale: const Locale('ar'),
      db: _FailingFirestore(),
    );
    expect(find.text('فشل تحميل الإحصائيات'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    await _unmount(t);
  });

  for (final (count, label) in [
    (0, '0 delegates'),
    (1, '1 delegate'),
    (5, '5 delegates'),
  ]) {
    testWidgets('delegates chip in English: $count → $label', (t) async {
      await _pump(
        t,
        role: UserRole.superAdmin,
        locale: const Locale('en'),
        db: await _seed(delegates: count),
      );
      expect(find.text(label), findsOneWidget);
      await _unmount(t);
    });
  }
}
