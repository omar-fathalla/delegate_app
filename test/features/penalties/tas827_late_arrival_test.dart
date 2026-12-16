// TAS-827: «تأخير عن الحضور» / «Late arrival» is a penalty category
// (LATE_ARRIVAL). The supervisor sheet offers it and sends it, the rules
// catalog has a filter chip and an icon for it, and a category this app
// version does not know is written back unchanged instead of as OTHER.
// Fake data only.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/features/penalties/data/datasources/penalty_remote_data_source.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_model.dart';
import 'package:delegate_app/features/penalties/data/models/penalty_rule_model.dart';
import 'package:delegate_app/features/penalties/domain/entities/penalty_entity.dart';
import 'package:delegate_app/features/penalties/presentation/pages/penalty_rules_catalog_page.dart';
import 'package:delegate_app/features/penalties/presentation/widgets/supervisor_penalty_sheet.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

class _MockDoc extends Mock implements DocumentSnapshot<Map<String, dynamic>> {}

Delegate _d({
  String uid = 'seed-fake-tas827-d1',
  DelegatePosition position = DelegatePosition.promoter,
  UserRole role = UserRole.delegate,
}) => Delegate(
  uid: uid,
  firstName: 'a',
  middleName: 'b',
  lastName: 'c',
  fullName: 'مندوب $uid',
  nationalityID: '1',
  motherName: 'm',
  city: 'cairo',
  phoneNumber: '010',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-tas827-o1',
  organizationName: 'O',
  companyUID: 'seed-fake-tas827-c1',
  companyName: 'C',
  status: DelegateStatus.active,
  delegatePublicId: 'p',
  allReceiptCodes: const [],
  createdAt: DateTime(2020),
  createdBy: 'x',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
  allOrganizationNames: const [],
);

PenaltyModel _penaltyFrom(String? category) {
  final doc = _MockDoc();
  when(() => doc.id).thenReturn('p1');
  when(() => doc.data()).thenReturn({
    'companyId': 'c1',
    'companyName': 'C',
    'createdById': 'u1',
    'createdByName': 'U',
    'title': 'تأخير',
    'category': ?category,
    'fineAmount': 10,
    'status': 'ISSUED',
  });
  return PenaltyModel.fromFirestore(doc);
}

void main() {
  final en = lookupAppLocalizations(const Locale('en'));
  final ar = lookupAppLocalizations(const Locale('ar'));

  group('ViolationCategory.lateArrival', () {
    test('round-trips through Firestore and reads any case', () {
      expect(ViolationCategory.lateArrival.toFirestoreString(), 'LATE_ARRIVAL');
      expect(
        ViolationCategory.fromString('LATE_ARRIVAL'),
        ViolationCategory.lateArrival,
      );
      expect(
        ViolationCategory.fromString('late_arrival'),
        ViolationCategory.lateArrival,
      );
      for (final c in ViolationCategory.values) {
        expect(ViolationCategory.fromString(c.toFirestoreString()), c);
      }
    });

    test('labels: English, Arabic, and the Arabic displayName', () {
      expect(ViolationCategory.lateArrival.localizedName(en), 'Late arrival');
      expect(
        ViolationCategory.lateArrival.localizedName(ar),
        'تأخير عن الحضور',
      );
      expect(ViolationCategory.lateArrival.displayName, 'تأخير عن الحضور');
    });
  });

  group('an unknown stored category is kept on save', () {
    test('penalty: unknown value is read as other and written back as is', () {
      final p = _penaltyFrom('FUTURE_TYPE');
      expect(p.category, ViolationCategory.other);
      expect(p.toJson()['category'], 'FUTURE_TYPE');
      // Through the entity, as the edit page and the bloc do.
      expect(PenaltyModel.fromEntity(p).toJson()['category'], 'FUTURE_TYPE');
    });

    test('penalty: a known value, OTHER, or no value is written normally', () {
      expect(_penaltyFrom('LATE_ARRIVAL').toJson()['category'], 'LATE_ARRIVAL');
      expect(_penaltyFrom('late_arrival').toJson()['category'], 'LATE_ARRIVAL');
      expect(_penaltyFrom('OTHER').toJson()['category'], 'OTHER');
      expect(_penaltyFrom(null).toJson()['category'], 'OTHER');
    });

    test('a changed category replaces the unknown value', () {
      expect(
        ViolationCategory.storedValue(
          ViolationCategory.lateArrival,
          'FUTURE_TYPE',
        ),
        'LATE_ARRIVAL',
      );
      expect(
        ViolationCategory.storedValue(ViolationCategory.other, 'FUTURE_TYPE'),
        'FUTURE_TYPE',
      );
    });

    test('rule: unknown value survives fromMap -> toJson and copyWith', () {
      final r = PenaltyRuleModel.fromMap({
        'title': 'بند',
        'defaultFine': 50,
        'category': 'FUTURE_TYPE',
      }, 'r1');
      expect(r.category, ViolationCategory.other);
      expect(r.toJson()['category'], 'FUTURE_TYPE');
      expect(
        PenaltyRuleModel.fromEntity(
          r.copyWith(defaultFine: 60),
        ).toJson()['category'],
        'FUTURE_TYPE',
      );
    });
  });

  test(
    'a penalty marked confidential by its rule keeps the unknown category',
    () async {
      final fs = FakeFirebaseFirestore();
      await fs.collection('penalty_rules').doc('seed-fake-tas827-r1').set({
        'title': 'بند سري',
        'defaultFine': 50,
        'isConfidential': true,
      });
      await fs.collection('penalties').doc('seed-fake-tas827-p1').set({
        'companyId': 'seed-fake-tas827-c1',
        'companyName': 'C',
        'createdById': 'u1',
        'createdByName': 'U',
        'title': 'بند سري',
        'category': 'FUTURE_TYPE',
        'fineAmount': 10,
        'status': 'ISSUED',
        'createdAt': DateTime(2026, 12, 1).toIso8601String(),
        'updatedAt': DateTime(2026, 12, 1).toIso8601String(),
      });
      final ds = PenaltyRemoteDataSourceImpl(
        firestore: fs,
        storage: _MockStorage(),
      );
      final list = await ds.getCompanyPenalties('seed-fake-tas827-c1');
      expect(list, hasLength(1));
      expect(list.single.isConfidential, isTrue);
      expect(list.single.toJson()['category'], 'FUTURE_TYPE');
    },
  );

  group('supervisor sheet offers and sends LATE_ARRIVAL', () {
    final sup = _d(
      uid: 'seed-fake-tas827-s1',
      position: DelegatePosition.supervisor,
      role: UserRole.admin,
    );

    for (final (locale, label) in [
      (const Locale('en'), 'Late arrival'),
      (const Locale('ar'), 'تأخير عن الحضور'),
    ]) {
      testWidgets('${locale.languageCode}: «$label»', (tester) async {
        Map<String, dynamic>? sent;
        await tester.pumpWidget(
          MaterialApp(
            localizationsDelegates: appLocalizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: locale,
            home: Scaffold(
              body: SingleChildScrollView(
                child: SupervisorPenaltySheet(
                  delegate: _d(),
                  supervisor: sup,
                  submitOverride: (p) async => sent = p,
                ),
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('supervisor_penalty_category')));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label).last);
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const Key('supervisor_penalty_title')),
          'تأخير 30 دقيقة',
        );
        await tester.enterText(
          find.byKey(const Key('supervisor_penalty_amount')),
          '25',
        );
        await tester.tap(find.byKey(const Key('supervisor_penalty_submit')));
        await tester.pump();
        expect(sent, isNotNull);
        expect(sent!['category'], 'LATE_ARRIVAL');
      });
    }
  });

  testWidgets('rules catalog has a late-arrival chip with the schedule icon', (
    t,
  ) async {
    t.view.physicalSize = const Size(420, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: PenaltyRulesCatalogPage(currentDelegate: _d()),
      ),
    );
    await t.pumpAndSettle();
    final chip = find.widgetWithText(FilterChip, 'Late arrival');
    expect(chip, findsOneWidget);
    expect(
      find.descendant(of: chip, matching: find.byIcon(Icons.schedule_rounded)),
      findsOneWidget,
    );
  });
}
