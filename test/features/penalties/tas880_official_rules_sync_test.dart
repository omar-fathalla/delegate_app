import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/penalties/data/datasources/official_penalty_rules_seeder.dart';
import 'package:delegate_app/features/penalties/data/datasources/penalty_remote_data_source.dart';
import 'package:delegate_app/features/penalties/domain/entities/standard_violation.dart';
import 'package:delegate_app/features/penalties/presentation/pages/penalty_rules_settings_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:delegate_app/l10n/app_localizations_en.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-880: syncing the official schedule adds only the missing items and
/// never overwrites what the super admin edited; failures are reported, and
/// the page seeds an empty collection by itself once only.

class _MockStorage extends Mock implements FirebaseStorage {}

/// Counts transactions and can refuse them, like the server does when the
/// rules deny the write or there is no network.
class _Fs extends FakeFirebaseFirestore {
  _Fs({this.reject = false});

  bool reject;
  int transactions = 0;

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> transactionHandler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    transactions++;
    if (reject) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
        message: 'denied',
      );
    }
    return super.runTransaction(
      transactionHandler,
      timeout: timeout,
      maxAttempts: maxAttempts,
    );
  }
}

final _en = AppLocalizationsEn();
final _oldTime = Timestamp.fromDate(DateTime(2025, 1, 2, 3, 4, 5));

/// The super admin's edits on `standard_1`: fine, title, category and
/// confidentiality all differ from the official schedule.
Map<String, dynamic> _editedRule() => {
  'title': 'Edited title by super admin',
  'defaultFine': 999,
  'repeatedFine': 1999,
  'isConfidential': true,
  'category': 'THEFT',
  'createdAt': _oldTime,
  'updatedAt': _oldTime,
  'createdBy': 'super admin',
};

/// Every official item, with `standard_1` edited and `standard_5` missing.
Future<void> _seedAllButOne(FakeFirebaseFirestore fs) async {
  final ref = fs.collection('penalty_rules');
  for (final v in officialViolationsSchedule) {
    if (v.id == 5) continue;
    await ref
        .doc('standard_${v.id}')
        .set(
          v.id == 1
              ? _editedRule()
              : {
                  'title': v.title,
                  'defaultFine': v.defaultFine,
                  'isConfidential': false,
                  'category': 'OTHER',
                  'createdAt': _oldTime,
                  'updatedAt': _oldTime,
                  'createdBy': 'seed',
                },
        );
  }
}

Delegate _superAdmin() => Delegate(
  uid: 'seed-fake-tas880-sa',
  firstName: 'Super',
  middleName: 'x',
  lastName: 'Admin',
  fullName: 'Super Admin',
  nationalityID: '1',
  motherName: 'm',
  city: 'cairo',
  phoneNumber: '010',
  gender: DelegateGender.male,
  position: DelegatePosition.promoter,
  birthDate: DateTime(1990),
  organizationUID: '',
  organizationName: '',
  companyUID: '',
  companyName: '',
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
  role: UserRole.superAdmin,
  allOrganizationNames: const [],
);

Future<void> _pump(WidgetTester tester, FakeFirebaseFirestore fs) async {
  tester.view.physicalSize = const Size(1200, 2400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: appLocalizationsDelegates,
      home: PenaltyRulesSettingsPage(
        adminDelegate: _superAdmin(),
        firestore: fs,
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _syncFromAppBar(WidgetTester tester) async {
  await tester.tap(find.byTooltip(_en.prsSyncTitle));
  await tester.pumpAndSettle();
  await tester.tap(find.text(_en.prsSyncAction));
  await tester.pumpAndSettle();
}

void main() {
  group('seedMissingOfficialPenaltyRules', () {
    test(
      '(أ)(ب) keeps an edited item as is and adds only the missing one',
      () async {
        final fs = _Fs();
        await _seedAllButOne(fs);
        final ref = fs.collection('penalty_rules');

        final added = await seedMissingOfficialPenaltyRules(
          fs,
          createdBy: 'tester',
        );

        expect(added, 1);
        final edited = (await ref.doc('standard_1').get()).data()!;
        expect(
          edited,
          _editedRule(),
          reason:
              'fine, title, category, confidentiality and createdAt '
              'must not change',
        );
        expect(edited['isConfidential'], isTrue);
        final restored = (await ref.doc('standard_5').get()).data()!;
        final official = officialViolationsSchedule.firstWhere(
          (v) => v.id == 5,
        );
        expect(restored['title'], official.title);
        expect(restored['isConfidential'], isFalse);
        expect(
          (await ref.get()).docs.length,
          officialViolationsSchedule.length,
        );
      },
    );

    test(
      'adds the whole schedule to an empty collection, then nothing',
      () async {
        final fs = _Fs();
        expect(
          await seedMissingOfficialPenaltyRules(fs, createdBy: 't'),
          officialViolationsSchedule.length,
        );
        expect(await seedMissingOfficialPenaltyRules(fs, createdBy: 't'), 0);
      },
    );

    test(
      '(ج) throws when the write is refused instead of swallowing it',
      () async {
        final fs = _Fs(reject: true);
        await expectLater(
          seedMissingOfficialPenaltyRules(fs, createdBy: 't'),
          throwsA(isA<FirebaseException>()),
        );
      },
    );
  });

  group('shouldAutoSeedPenaltyRules', () {
    test('(هـ) an empty cache snapshot never seeds', () {
      expect(
        shouldAutoSeedPenaltyRules(
          snapshotIsEmpty: true,
          snapshotIsFromCache: true,
          alreadyAttempted: false,
        ),
        isFalse,
      );
    });

    test('seeds once on an empty server snapshot, never twice', () {
      expect(
        shouldAutoSeedPenaltyRules(
          snapshotIsEmpty: true,
          snapshotIsFromCache: false,
          alreadyAttempted: false,
        ),
        isTrue,
      );
      expect(
        shouldAutoSeedPenaltyRules(
          snapshotIsEmpty: true,
          snapshotIsFromCache: false,
          alreadyAttempted: true,
        ),
        isFalse,
      );
      expect(
        shouldAutoSeedPenaltyRules(
          snapshotIsEmpty: false,
          snapshotIsFromCache: false,
          alreadyAttempted: false,
        ),
        isFalse,
      );
    });
  });

  group('PenaltyRemoteDataSourceImpl', () {
    test('(و) getPenaltyRules on an empty collection with a refused write '
        'returns the official schedule without throwing', () async {
      final fs = _Fs(reject: true);
      final ds = PenaltyRemoteDataSourceImpl(
        firestore: fs,
        storage: _MockStorage(),
        currentUid: () => 'seed-fake-tas880-sup',
      );
      final rules = await ds.getPenaltyRules();
      expect(rules.length, officialViolationsSchedule.length);
      expect(fs.transactions, 1);
    });

    test('seedDefaultPenaltyRules keeps edited items', () async {
      final fs = _Fs();
      await _seedAllButOne(fs);
      final ds = PenaltyRemoteDataSourceImpl(
        firestore: fs,
        storage: _MockStorage(),
        currentUid: () => 'seed-fake-tas880-sa',
      );
      await ds.seedDefaultPenaltyRules();
      final edited =
          (await fs.collection('penalty_rules').doc('standard_1').get())
              .data()!;
      expect(edited, _editedRule());
    });
  });

  group('PenaltyRulesSettingsPage', () {
    testWidgets('(أ) sync keeps the edited item and says how many were added', (
      tester,
    ) async {
      final fs = _Fs();
      await _seedAllButOne(fs);
      await _pump(tester, fs);
      expect(fs.transactions, 0, reason: 'no auto-seed on a full collection');

      await _syncFromAppBar(tester);

      expect(find.text(_en.prsSyncAddedSnack(1)), findsOneWidget);
      final edited =
          (await fs.collection('penalty_rules').doc('standard_1').get())
              .data()!;
      expect(edited, _editedRule());

      // A second sync finds nothing missing.
      await _syncFromAppBar(tester);
      expect(find.text(_en.prsSyncNothingMissingSnack), findsOneWidget);
    });

    testWidgets('(ج) a failed sync shows an error, not success', (
      tester,
    ) async {
      final fs = _Fs();
      await _seedAllButOne(fs);
      await _pump(tester, fs);
      fs.reject = true;

      await _syncFromAppBar(tester);

      expect(
        find.textContaining('Could not sync the official schedule'),
        findsOneWidget,
      );
      expect(find.text(_en.prsSyncAddedSnack(1)), findsNothing);
      expect(find.text(_en.prsSyncNothingMissingSnack), findsNothing);
    });

    testWidgets('(د) empty collection and a failed seed: spinner stops, one '
        'write only, retry shown', (tester) async {
      final fs = _Fs(reject: true);
      await _pump(tester, fs);
      // Let any further snapshots arrive; the page must not write again.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text(_en.prsSeedErrorTitle), findsOneWidget);
      expect(find.text(_en.retry), findsOneWidget);
      expect(fs.transactions, 1);

      // Retry once the server accepts: the schedule appears.
      fs.reject = false;
      await tester.tap(find.text(_en.retry));
      await tester.pumpAndSettle();
      expect(fs.transactions, 2);
      expect(find.text(_en.prsSeedErrorTitle), findsNothing);
      expect(
        (await fs.collection('penalty_rules').get()).docs.length,
        officialViolationsSchedule.length,
      );
    });

    testWidgets('empty collection: the page seeds once by itself', (
      tester,
    ) async {
      final fs = _Fs();
      await _pump(tester, fs);
      expect(fs.transactions, 1);
      expect(
        (await fs.collection('penalty_rules').get()).docs.length,
        officialViolationsSchedule.length,
      );
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });
  });
}
