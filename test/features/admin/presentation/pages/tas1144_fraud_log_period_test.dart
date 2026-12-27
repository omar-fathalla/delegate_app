// TAS-1144: the fraud log screen opens on one period, says which, and never
// shows a failed read as a clean log.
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

Delegate _user({
  UserRole role = UserRole.hr,
  String company = _company,
  String org = 'seed-fake-hr-org',
}) => Delegate(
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
  organizationUID: org,
  organizationName: 'Fake Test Organization',
  companyUID: company,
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
  role: role,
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

final _now = DateTime(2026, 12, 27, 14);

/// Counts the reads of every delegate.
class _CountingDelegates extends FakeFirebaseFirestore {
  int reads = 0;

  @override
  CollectionReference<Map<String, dynamic>> collectionGroup(String path) {
    if (path == 'delegates') reads++;
    return super.collectionGroup(path);
  }
}

/// While [fail] is on, the period query answers with an error.
class _FailingPeriod extends FakeFirebaseFirestore {
  bool fail = false;

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) {
    final real = super.collection(path);
    return fail && path == 'security_audit_logs' ? _FailingLogs(real) : real;
  }
}

// ignore: subtype_of_sealed_class
class _FailingLogs extends Fake
    implements CollectionReference<Map<String, dynamic>> {
  _FailingLogs(this.real);
  final CollectionReference<Map<String, dynamic>> real;

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => _FailingQuery();
}

// ignore: subtype_of_sealed_class
class _FailingQuery extends Fake implements Query<Map<String, dynamic>> {
  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => this;

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) => Stream.error(
    FirebaseException(plugin: 'firestore', code: 'failed-precondition'),
  );
}

Future<void> _log(
  FakeFirebaseFirestore db,
  String name,
  DateTime at, {
  String company = _company,
}) => db.collection('security_audit_logs').add({
  'companyUID': company,
  'companyName': 'Fake Company Alpha',
  'delegateUid': 'uid-$name',
  'delegateName': name,
  'deviceModel': 'Pixel',
  'branchName': 'Maadi',
  'actionType': 'x',
  'timestamp': Timestamp.fromDate(at),
});

Future<FakeFirebaseFirestore> _db() async {
  final db = FakeFirebaseFirestore();
  await _log(db, 'Today', DateTime(2026, 12, 27, 9));
  await _log(db, 'Midweek', DateTime(2026, 12, 23, 9));
  await _log(db, 'Early', DateTime(2026, 12, 5, 9));
  await _log(db, 'Ancient', DateTime(2026, 9, 1));
  await _log(db, 'Elsewhere', DateTime(2026, 12, 27, 9), company: 'co-other');
  return db;
}

Future<void> _pump(
  WidgetTester t,
  FakeFirebaseFirestore db,
  Delegate user,
) async {
  t.view.physicalSize = const Size(400, 3200);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  await t.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      locale: const Locale('en'),
      home: Scaffold(
        body: AntiFraudAuditScreen(
          delegate: user,
          firestore: db,
          now: () => _now,
        ),
      ),
    ),
  );
  await t.pump();
  await t.pump(const Duration(milliseconds: 300));
}

Set<String> _shown() => {
  for (final n in ['Today', 'Midweek', 'Early', 'Ancient', 'Elsewhere'])
    // The period button and the counters also say «Today».
    if (find
        .byWidgetPredicate(
          (w) => w is Text && w.data == n && w.style?.fontSize != null,
        )
        .evaluate()
        .isNotEmpty)
      n,
};

void main() {
  setUpAll(() async {
    setupFirebaseCoreMocks();
    await Firebase.initializeApp();
    _silenceFirestore();
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  final period = find.byKey(const Key('fraud_log_period'));

  Future<void> choose(WidgetTester t, String label) async {
    await t.tap(period);
    await t.pumpAndSettle();
    await t.tap(find.text(label).last);
    await t.pumpAndSettle();
  }

  testWidgets('super admin opens on today; the total counts everything', (
    t,
  ) async {
    await _pump(
      t,
      await _db(),
      _user(role: UserRole.superAdmin, company: '', org: ''),
    );
    expect(
      find.descendant(of: period, matching: find.text('Today')),
      findsOneWidget,
    );
    expect(_shown(), containsAll(['Today', 'Elsewhere']));
    expect(_shown(), isNot(contains('Midweek')));
    // Total attempts tile and the tab badge.
    expect(find.text('5'), findsWidgets);
  });

  testWidgets('company staff open on 7 days, own company, and can widen it', (
    t,
  ) async {
    await _pump(t, await _db(), _user());
    expect(_shown(), containsAll(['Today', 'Midweek']));
    expect(_shown(), isNot(contains('Early')));
    expect(_shown(), isNot(contains('Elsewhere')));

    await choose(t, 'Last 30 days');
    expect(_shown(), containsAll(['Today', 'Midweek', 'Early']));
    expect(_shown(), isNot(contains('Ancient')));
    expect(
      find.text(
        'List, search, export, delegates and devices cover: Last 30 days',
      ),
      findsOneWidget,
    );
  });

  testWidgets('a failed read is an error with a retry, never a clean log', (
    t,
  ) async {
    final db = _FailingPeriod();
    await _log(db, 'Midweek', DateTime(2026, 12, 23, 9));
    db.fail = true;
    await _pump(t, db, _user());
    expect(find.text('Could not load the fraud log'), findsOneWidget);
    expect(find.text('Security Log Clean'), findsNothing);

    // The devices tab does not depend on the log.
    await t.tap(find.byIcon(Icons.phonelink_lock_rounded));
    await t.pumpAndSettle();
    expect(find.text('Could not load the fraud log'), findsNothing);
    await t.tap(find.byIcon(Icons.security_rounded));
    await t.pump(const Duration(milliseconds: 300));

    db.fail = false;
    await t.tap(find.text('Retry'));
    await t.pumpAndSettle();
    expect(find.text('Could not load the fraud log'), findsNothing);
    expect(_shown(), contains('Midweek'));
  });

  testWidgets('every delegate is read for the devices tab only', (t) async {
    final db = _CountingDelegates();
    await _pump(t, db, _user(role: UserRole.superAdmin, company: '', org: ''));
    expect(db.reads, 0);
    await t.tap(find.byIcon(Icons.phonelink_lock_rounded));
    await t.pumpAndSettle();
    expect(db.reads, 1);
  });
}
