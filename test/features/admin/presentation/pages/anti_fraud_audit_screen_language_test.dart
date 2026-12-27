// TAS-775: the Security & Anti-Fraud screen follows the app language. In
// English no Arabic letter shows (mobile and wide, fraud log and device
// unbind requests); in Arabic the texts are the same as before.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/admin/presentation/pages/anti_fraud_audit_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
// Transitive test helper of firebase_core (fake Firebase app, no network).
// ignore: depend_on_referenced_packages
import 'package:firebase_core_platform_interface/test.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _company = 'seed-fake-co-alpha';

Delegate _supervisor() => Delegate(
  uid: 'seed-fake-hr',
  firstName: 'Fake',
  middleName: '',
  lastName: 'Supervisor',
  fullName: 'Fake Supervisor',
  nationalityID: '__firebase_auth__:fake@example.com',
  motherName: '',
  city: '',
  phoneNumber: '01000000006',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-hr-org',
  organizationName: 'Fake Test Organization',
  companyUID: _company,
  companyName: 'Fake Company Alpha',
  status: DelegateStatus.approved,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2026),
  createdBy: 'system_admin',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: UserRole.hr,
  email: 'fake@example.com',
);

/// Branches, companies and the delegate list read the default instance;
/// with no native side those reads never answer.
void _silenceFirestore() {
  const api =
      'dev.flutter.pigeon.cloud_firestore_platform_interface.FirebaseFirestoreHostApi';
  for (final method in const [
    'querySnapshot',
    'queryGet',
    'aggregateQuery',
    'documentReferenceSnapshot',
    'documentReferenceGet',
  ]) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler(
          '$api.$method',
          (_) => Completer<ByteData?>().future,
        );
  }
}

/// Logs with the Arabic values the app really stores: the «غير محدد»
/// branch sentinel, known `actionType` values, the device-switch
/// placeholder, an unknown `actionType`, and one delegate on two days.
Future<FakeFirebaseFirestore> _db() async {
  final db = FakeFirebaseFirestore();
  final logs = db.collection('security_audit_logs');
  await logs.add({
    'companyUID': _company,
    'companyName': 'Fake Company Alpha',
    'delegateUid': 'd1',
    'delegateName': 'Ahmed Salem',
    'delegatePhone': '01000000001',
    'deviceModel': 'Pixel 7',
    'branchName': 'غير محدد',
    'actionType': 'تسجيل حضور',
    'timestamp': Timestamp.fromDate(DateTime(2026, 11, 20, 10)),
  });
  await logs.add({
    'companyUID': _company,
    'companyName': 'Fake Company Alpha',
    'delegateUid': 'd1',
    'delegateName': 'Ahmed Salem',
    'delegatePhone': '01000000001',
    'deviceModel': 'Pixel 7',
    'actionType': 'تسجيل حضور/انصراف',
    'latitude': 30.0,
    'longitude': 31.2,
    'networkLocation': 'Cairo (ISP)',
    'timestamp': Timestamp.fromDate(DateTime(2026, 11, 21, 10)),
  });
  await logs.add({
    'companyUID': _company,
    'companyName': 'Fake Company Alpha',
    'delegateUid': 'd2',
    'delegateName': 'Mahmoud Fouad',
    'delegatePhone': '01000000002',
    'deviceModel': 'Galaxy A54',
    'branchName': 'محاولة تبديل جهاز',
    'actionType': 'محاولة تسجيل دخول من جهاز غير مصرح به',
    'timestamp': Timestamp.fromDate(DateTime(2026, 11, 20, 9)),
  });
  await logs.add({
    'companyUID': _company,
    'companyName': 'Fake Company Alpha',
    'delegateUid': 'd3',
    'delegateName': 'Sara Adel',
    'delegatePhone': '01000000003',
    'deviceModel': 'iPhone 15',
    'branchName': 'Maadi',
    'actionType': 'legacy_check',
    'timestamp': Timestamp.fromDate(DateTime(2026, 11, 19, 9)),
  });

  final requests = db.collection('device_unbind_requests');
  await requests.add({
    'companyUID': _company,
    'scopeKeys': ['co:$_company'],
    'status': 'pending',
    'delegateUid': 'd1',
    'delegateName': 'Ahmed Salem',
    'delegatePhone': '01000000001',
    'companyName': 'Fake Company Alpha',
    'boundDeviceModel': 'Pixel 7',
    'requestedDeviceModel': 'Pixel 8',
    'reason': 'New phone',
    'createdAt': Timestamp.fromDate(DateTime(2026, 11, 20, 9)),
  });
  await requests.add({
    'companyUID': _company,
    'scopeKeys': ['co:$_company'],
    'status': 'pending',
    'delegateUid': 'd2',
    'delegateName': 'Mahmoud Fouad',
    'delegatePhone': '01000000002',
    'createdAt': Timestamp.fromDate(DateTime(2026, 11, 20, 8)),
  });
  return db;
}

void _size(WidgetTester t, Size size) {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
}

Future<void> _pump(
  WidgetTester t,
  FakeFirebaseFirestore db, {
  required Locale locale,
  String initialTab = 'violations',
}) async {
  await t.pumpWidget(
    MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: locale,
      home: Scaffold(
        body: AntiFraudAuditScreen(
          delegate: _supervisor(),
          initialTab: initialTab,
          firestore: db,
          // TAS-1144: the last 7 days are read; the logs are 19-21 Nov.
          now: () => DateTime(2026, 11, 21, 14),
        ),
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

final _arabic = RegExp(r'[؀-ۿ]');

/// Every visible string, tooltip and field hint/label on screen.
List<String> _texts(WidgetTester t) {
  final out = <String>[];
  for (final w in t.allWidgets) {
    if (w is Text) {
      out.add(w.data ?? w.textSpan?.toPlainText() ?? '');
    } else if (w is RichText) {
      out.add(w.text.toPlainText());
    } else if (w is Tooltip) {
      out.add(w.message ?? '');
    } else if (w is InputDecorator) {
      out
        ..add(w.decoration.hintText ?? '')
        ..add(w.decoration.labelText ?? '');
    }
  }
  return out;
}

void _expectNoArabic(WidgetTester t) {
  final hits = _texts(t).where(_arabic.hasMatch).toSet();
  expect(hits, isEmpty, reason: 'Arabic text in English mode: $hits');
}

void main() {
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    _silenceFirestore();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('English: no Arabic letter', () {
    for (final entry in {
      'mobile': const Size(400, 3200),
      'wide': const Size(1440, 3200),
    }.entries) {
      testWidgets('fraud log, ${entry.key}', (t) async {
        _size(t, entry.value);
        await _pump(t, await _db(), locale: const Locale('en'));

        expect(find.text('Anti-Fraud & Security Monitor'), findsOneWidget);
        expect(find.text('Total Attempts'), findsOneWidget);
        // Known stored values are translated, unknown ones shown as stored.
        expect(
          find.textContaining('Check-in', findRichText: true),
          findsWidgets,
        );
        expect(
          find.textContaining('Device switch attempt', findRichText: true),
          findsWidgets,
        );
        expect(
          find.textContaining('legacy_check', findRichText: true),
          findsWidgets,
        );
        // The «غير محدد» sentinel is shown as its English label.
        expect(
          find.textContaining('Not specified', findRichText: true),
          findsWidgets,
        );
        _expectNoArabic(t);
        expect(t.takeException(), isNull);
      });

      testWidgets('device unbind requests, ${entry.key}', (t) async {
        _size(t, entry.value);
        await _pump(
          t,
          await _db(),
          locale: const Locale('en'),
          initialTab: 'devices',
        );

        expect(find.text('Unbind requests under review (2)'), findsOneWidget);
        expect(find.text('Unbind'), findsNWidgets(2));
        expect(find.text('Reject'), findsNWidgets(2));
        expect(find.text('Reason: New phone'), findsOneWidget);
        // A request with no stored device models shows the English fallback.
        expect(find.text('Not specified'), findsNWidgets(2));
        _expectNoArabic(t);
        expect(t.takeException(), isNull);
      });
    }
  });

  group('Arabic: texts unchanged', () {
    testWidgets('fraud log, mobile', (t) async {
      _size(t, const Size(400, 3200));
      await _pump(t, await _db(), locale: const Locale('ar'));

      expect(find.text('منظومة كشف التزييف والأمان'), findsOneWidget);
      expect(find.text('إجمالي المحاولات'), findsOneWidget);
      expect(find.text('سجلات كشف التزييف'), findsOneWidget);
      expect(find.text('ربط أجهزة المناديب'), findsOneWidget);
      // Two logs resolve to no branch: the sentinel shows as stored.
      expect(find.text('الفرع: غير محدد'), findsNWidgets(2));
      expect(find.text('الفرع: محاولة تبديل جهاز'), findsOneWidget);
      expect(find.text('تسجيل حضور'), findsOneWidget);
      expect(
        find.text('محاولة تسجيل دخول من جهاز غير مصرح به'),
        findsOneWidget,
      );
      expect(find.text('legacy_check'), findsOneWidget);
      expect(find.text('نوع العملية: '), findsWidgets);
      expect(find.text('الجهاز المستخدم: Pixel 7'), findsWidgets);
      expect(find.text('محظورة'), findsWidgets);
      expect(t.takeException(), isNull);
    });

    testWidgets('device unbind requests, mobile', (t) async {
      _size(t, const Size(400, 3200));
      await _pump(
        t,
        await _db(),
        locale: const Locale('ar'),
        initialTab: 'devices',
      );

      expect(find.text('منظومة قفل وربط أجهزة المناديب'), findsOneWidget);
      expect(find.text('طلبات فك الارتباط قيد المراجعة (2)'), findsOneWidget);
      expect(find.text('تتطلب اتخاذ إجراء'), findsOneWidget);
      expect(find.text('فك الارتباط'), findsNWidgets(2));
      expect(find.text('رفض'), findsNWidgets(2));
      expect(find.text('السبب: New phone'), findsOneWidget);
      expect(find.text('الجهاز المقترن حالياً: '), findsNWidgets(2));
      expect(find.text('غير محدد'), findsNWidgets(2));
      expect(t.takeException(), isNull);
    });
  });
}
