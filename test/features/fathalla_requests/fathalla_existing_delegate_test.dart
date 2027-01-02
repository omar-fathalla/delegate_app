// TAS-1193: the base chain's papers for a delegate who already works in the
// company's other chains: same uid, what stops it, and the two kinds of
// requests afterwards. Fake data only.
import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/data/base_chain.dart';
import 'package:delegate_app/features/admin/domain/subscription_submit_failure.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_draft_store.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_docs.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_request_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_delegate_requests.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_edit_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_failure_text.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_request_form_screen.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fathalla_test_data.dart';

const _co = 'organizations/base/companies/co1';
const _uid = 'seed-fake-d1193';
const _general = 'organizations/other/companies/co1/delegates/$_uid';
const _ids = FathallaRequestIds(request: 'seed-fake-r1193', delegate: _uid);
final _now = DateTime(2027, 1, 1, 12);

/// As the app's own registration writes it (other field names).
const _generalCopy = {
  'uid': _uid,
  'companyUID': 'co1',
  'organizationUID': 'other',
  'status': 'active',
  'firstName': 'أحمد',
  'secondName': 'محمد',
  'thirdName': 'علي',
  'nationalId': '29901010100000',
  'phoneNumber': '01000001193',
  'gender': 'male',
  'city': 'مدينة مش في القايمة',
};

/// Only the papers check loses the network.
class _FlakyRepository extends FathallaFollowupRepository {
  _FlakyRepository({
    super.firestore,
    super.files,
    super.now,
    required this.offline,
  });

  final bool Function() offline;

  @override
  Future<FathallaExistingDelegate> existingDelegate({
    required String org,
    required String co,
    required String uid,
    required String sourceOrg,
  }) => offline()
      ? Future.error(StateError('offline'))
      : super.existingDelegate(
          org: org,
          co: co,
          uid: uid,
          sourceOrg: sourceOrg,
        );
}

Finder _key(String k) => find.byKey(ValueKey(k));

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late FakeFileStore files;
  late List<Map<String, dynamic>> checks;
  Map<String, dynamic> duplicate = const {'duplicate': false};

  FathallaFollowupRepository repo() => FathallaFollowupRepository(
    firestore: db,
    files: files,
    duplicateCheck: (d) async {
      checks.add(d);
      return duplicate;
    },
    now: () => _now,
  );

  Future<FathallaExistingDelegate> entry({String source = 'other'}) => repo()
      .existingDelegate(org: 'base', co: 'co1', uid: _uid, sourceOrg: source);

  Future<void> closed(String action, String status, Duration ago) =>
      db.doc('$_co/requests/old').set({
        'actionType': action,
        'status': status,
        'targetDelegateId': _uid,
        'reviewedAt': Timestamp.fromDate(_now.subtract(ago)),
        'updatedAt': Timestamp.fromDate(_now.subtract(ago)),
      });

  Matcher fails(String reason) => throwsA(
    isA<SubscriptionSubmitFailure>().having((f) => f.reason, 'reason', reason),
  );

  setUp(() async {
    WebRuntimePolicy.debugIsWebOverride = false;
    SharedPreferences.setMockInitialValues({});
    db = FakeFirebaseFirestore();
    files = FakeFileStore();
    checks = [];
    duplicate = const {'duplicate': false};
    await db.doc('config/subscriptions').set({
      'freeChainOrgUids': ['base', 'other'],
    });
    await db.doc('organizations/base').set({'name': 'Fathalla Fake'});
    await db.doc('organizations/other').set({'name': 'Other Fake'});
    await db.doc('organizations/third').set({'name': 'Third Fake'});
    await db.doc(_co).set({'name': 'Fake Co', 'type': 'Product'});
    await db.doc(_general).set(_generalCopy);
    FathallaDelegate.debugRepository = repo;
  });
  tearDown(() {
    WebRuntimePolicy.debugReset();
    FathallaDelegate.debugRepository = null;
  });

  group('who can be sent', () {
    test('the form starts from the working copy', () async {
      final info = (await entry()).info;
      expect(
        [info.firstName, info.middleName, info.lastName],
        ['أحمد', 'محمد', 'علي'],
      );
      expect(info.cleanNationalId, '29901010100000');
      expect(info.cleanPhone, '01000001193');
      expect(info.gender, 'Male');
      expect(info.city, '', reason: 'not one of the form\'s cities');
    });

    test('another active copy when the one on the screen is not', () async {
      await db.doc(_general).update({'status': 'suspended'});
      await expectLater(entry(), fails(kFathallaNotActive));
      await db.doc('organizations/third/companies/co1/delegates/$_uid').set({
        ..._generalCopy,
        'organizationUID': 'third',
      });
      expect((await entry()).sourceOrg, 'third');
    });

    for (final status in ['pending', 'active', 'suspended']) {
      test('a $status copy at the base chain stops it', () async {
        await db.doc('$_co/delegates/$_uid').set({'status': status});
        await expectLater(entry(), fails(kFathallaAlreadyThere));
      });
    }

    test('a wrong stored ID or mobile, a company not registered', () async {
      await db.doc(_general).update({'nationalId': '12345'});
      await expectLater(entry(), fails(kFathallaBadNationalId));
      await db.doc(_general).update({
        'nationalId': '29901010100000',
        'phoneNumber': '123',
      });
      await expectLater(entry(), fails(kFathallaBadPhone));
      await db.doc(_co).delete();
      await expectLater(entry(), fails(kFathallaCompanyMissing));
    });

    for (final (action, status, waits) in [
      ('create', 'rejected', true),
      ('create', 'cancelled', true),
      ('delete', 'approved', true),
      ('delete', 'rejected', false),
      ('update', 'approved', false),
      ('create', 'approved', false),
    ]) {
      test('$action $status a moment ago: waits = $waits', () async {
        await closed(action, status, const Duration(minutes: 9));
        await expectLater(
          entry(),
          waits ? fails(kFathallaJustRemoved) : completes,
        );
        await closed(action, status, const Duration(minutes: 11));
        await expectLater(entry(), completes);
      });
    }
  });

  group('send', () {
    Future<bool> send({
      FathallaPersonalInfo info = fakeInfo,
      bool deducted = false,
    }) async => repo().submit(
      ctx: fakeContext,
      info: info,
      papers: fakePapers().copyWith(deductedFromCompany: deducted),
      ids: _ids,
      existing: await entry(),
    );

    test('same uid, the mark, and the ID and mobile of the delegate', () async {
      await send();
      final d = (await db.doc('$_co/delegates/$_uid').get()).data()!;
      expect(d[kFathallaExistingDelegate], isTrue);
      expect(d['status'], 'pending');
      expect(d['phoneNumber'], '01000001193', reason: 'not the form\'s');
      expect(d.containsKey('delegatePublicId'), isFalse);
      final r = (await db.doc('$_co/requests/${_ids.request}').get()).data()!;
      expect(r['targetDelegateId'], _uid);
      expect(checks.single['excludeDelegateUid'], _uid);
      expect((await db.doc(_general).get()).data(), _generalCopy);
    });

    test('the company never pays for this one', () async {
      await send(deducted: true);
      final d = (await db.doc('$_co/delegates/$_uid').get()).data()!;
      expect(d['isDeductedFromCompany'], isFalse);
      expect(d['receiptCode'], '11901');
    });

    test('checked again at the send: nothing is written', () async {
      final existing = await entry();
      await closed('delete', 'approved', const Duration(minutes: 1));
      await expectLater(
        repo().submit(
          ctx: fakeContext,
          info: fakeInfo,
          papers: fakePapers(),
          ids: _ids,
          existing: existing,
        ),
        fails(kFathallaJustRemoved),
      );
      expect((await db.doc('$_co/delegates/$_uid').get()).exists, isFalse);
      expect(files.stored, isEmpty);
      expect((await db.collection('used_receipt_codes').get()).docs, isEmpty);
    });

    test('a retry after a lost answer is not refused', () async {
      final existing = await entry();
      await send();
      expect(
        await repo().submit(
          ctx: fakeContext,
          info: fakeInfo,
          papers: fakePapers(),
          ids: _ids,
          existing: existing,
        ),
        isTrue,
      );
    });

    test('a second account in the company has its own message', () async {
      duplicate = const {'duplicate': true, 'reason': 'same_company'};
      await expectLater(send(), fails(kFathallaOldAccount));
      duplicate = const {'duplicate': true, 'reason': 'another_company'};
      await expectLater(send(), fails(kSubmitDuplicateOtherCompany));
    });

    test('a new delegate carries no mark', () async {
      await repo().submit(
        ctx: fakeContext,
        info: fakeInfo,
        papers: fakePapers(),
        ids: fakeIds,
      );
      final d = (await db.doc('$_co/delegates/${fakeIds.delegate}').get())
          .data()!;
      expect(d.containsKey(kFathallaExistingDelegate), isFalse);
      expect(checks.single.containsKey('excludeDelegateUid'), isFalse);
    });
  });

  // TAS-1202: two people of the company send the same delegate at once.
  group('two senders', () {
    const otherIds = FathallaRequestIds(
      request: 'seed-fake-r1202',
      delegate: _uid,
    );
    late FathallaExistingDelegate existing;
    setUp(() async => existing = await entry());

    FathallaRequestRepository on(
      FirebaseFirestore firestore,
      FakeFileStore store, {
      Duration timeout = const Duration(seconds: 40),
    }) => FathallaRequestRepository(
      firestore: firestore,
      files: store,
      duplicateCheck: (_) async => duplicate,
      now: () => _now,
      commitTimeout: timeout,
    );

    Future<bool> mine(FathallaRequestRepository r) => r.submit(
      ctx: fakeContext,
      info: fakeInfo,
      papers: fakePapers(),
      ids: _ids,
      existing: existing,
    );

    final winnerFiles = FakeFileStore();
    Future<void> theOther() => on(db, winnerFiles).submit(
      ctx: const FathallaRequestContext(
        organizationUID: 'base',
        organizationName: 'Fathalla Fake',
        companyUID: 'co1',
        companyName: 'Fake Co',
        companyType: 'Product',
        staffUid: 'sup2',
        staffName: 'Other Supervisor',
      ),
      info: fakeInfo,
      papers: fakePapers().copyWith(
        receiptCode: '12021',
        electronicCode: '12022',
      ),
      ids: otherIds,
      existing: existing,
    );

    Future<List<String>> codes() async => [
      for (final d in (await db.collection('used_receipt_codes').get()).docs)
        d.id,
    ];

    Future<void> onlyTheOther(FakeFileStore myFiles) async {
      final requests = await db.collection('$_co/requests').get();
      expect([for (final d in requests.docs) d.id], [otherIds.request]);
      final copy = (await db.doc('$_co/delegates/$_uid').get()).data()!;
      expect(copy['createdBy'], 'sup2');
      expect(await codes(), unorderedEquals(['12021', '12022']));
      expect(myFiles.stored, isEmpty);
      expect(
        winnerFiles.stored.keys.toSet().intersection(myFiles.deleted.toSet()),
        isEmpty,
      );
    }

    test('the other one lands while my files go up: mine is refused, my codes '
        'and files are given back', () async {
      Future<void>? other;
      final myFiles = FakeFileStore(onUpload: () => other ??= theOther());
      await expectLater(mine(on(db, myFiles)), fails(kFathallaSentByOther));
      expect(myFiles.deleted, hasLength(6));
      await onlyTheOther(myFiles);
    });

    test('the same when the rules refuse the write first', () async {
      final racing = RacingFirestore(db, (_) async {
        await theOther();
        throw FirebaseException(plugin: 'f', code: 'permission-denied');
      });
      final myFiles = FakeFileStore();
      await expectLater(mine(on(racing, myFiles)), fails(kFathallaSentByOther));
      await onlyTheOther(myFiles);
    });

    test(
      'sent before mine started: an earlier try gives its codes back',
      () async {
        await theOther();
        await db.doc('used_receipt_codes/11901').set({
          'requestId': _ids.request,
          'status': 'reserved',
        });
        final myFiles = FakeFileStore();
        await expectLater(mine(on(db, myFiles)), fails(kFathallaSentByOther));
        await onlyTheOther(myFiles);
      },
    );

    test('my own write that ran twice is not «someone else»', () async {
      final racing = RacingFirestore(db, (run) async {
        await run();
        await run();
      });
      final myFiles = FakeFileStore();
      expect(await mine(on(racing, myFiles)), isFalse);
      expect(myFiles.deleted, isEmpty);
      expect(await codes(), unorderedEquals(['11901', '11902']));
    });

    test(
      'no connection at the write: said, cleaned, and a retry sends',
      () async {
        final racing = RacingFirestore(
          db,
          (_) async =>
              throw FirebaseException(plugin: 'f', code: 'unavailable'),
        );
        final myFiles = FakeFileStore();
        await expectLater(mine(on(racing, myFiles)), fails(kSubmitSaveNetwork));
        expect(await codes(), isEmpty);
        expect(myFiles.stored, isEmpty);
        racing.onRequest = (run) => run();
        expect(await mine(on(racing, myFiles)), isFalse);
        expect(
          (await db.doc('$_co/requests/${_ids.request}').get()).exists,
          isTrue,
        );
      },
    );

    for (final silent in [true, false]) {
      test('no answer (silent: $silent): kept, and a retry is safe', () async {
        final racing = RacingFirestore(
          db,
          (_) async => silent
              ? await Completer<void>().future
              : throw FirebaseException(plugin: 'f', code: 'deadline-exceeded'),
        );
        final myFiles = FakeFileStore();
        final r = on(
          racing,
          myFiles,
          timeout: const Duration(milliseconds: 20),
        );
        await expectLater(mine(r), fails(kFathallaUnconfirmed));
        expect(await codes(), unorderedEquals(['11901', '11902']));
        expect(myFiles.deleted, isEmpty);
        racing.onRequest = (run) => run();
        expect(await mine(r), isFalse);
      });
    }

    test('a brand-new delegate still goes as one batch', () async {
      final racing = RacingFirestore(db, (_) async => fail('no transaction'));
      await on(racing, FakeFileStore()).submit(
        ctx: fakeContext,
        info: fakeInfo,
        papers: fakePapers(),
        ids: fakeIds,
      );
      expect([racing.transactions, racing.batches], [1, 1]);
    });
  });

  test('a draft of their own, apart from the new delegate\'s', () async {
    final dir = Directory.systemTemp.createTempSync('tas1193');
    addTearDown(() => dir.deleteSync(recursive: true));
    FathallaDraftStore store([String? uid]) => FathallaDraftStore(
      userUid: 'sup',
      companyUID: 'co1',
      delegateUid: uid,
      debugDirectory: dir,
    );
    await store(_uid).save(
      const FathallaSavedDraft(
        info: fakeInfo,
        papers: FathallaPapers(),
        ids: _ids,
      ),
    );
    expect(await store().load(), isNull);
    expect(await store('someone-else').load(), isNull);
    expect((await store(_uid).load())!.ids.delegate, _uid);
  });

  test('a waiting copy without an open request can still be removed', () {
    expect(
      fathallaDelegateActions({
        'status': 'pending',
        'statusReason': 'create',
        'documents': [
          {'documentKey': 'personalPhoto', 'documentStatus': 'pending'},
        ],
      }),
      [FathallaAction.delete],
    );
  });

  group('screens', () {
    Future<void> pump(
      WidgetTester t,
      Widget home, {
      Locale locale = const Locale('ar'),
      double scale = 1,
    }) async {
      t.view.physicalSize = const Size(360, 800);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      await t.pumpWidget(
        MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.lightTheme(),
          locale: locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: appLocalizationsDelegates,
          builder: (c, child) => MediaQuery(
            data: MediaQuery.of(
              c,
            ).copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: home,
        ),
      );
      await _settle(t);
    }

    Future<void> tapOn(WidgetTester t, Finder f) async {
      await t.ensureVisible(f);
      await t.pump();
      await t.tap(f);
      await _settle(t);
    }

    Widget section() => Scaffold(
      body: SingleChildScrollView(
        child: FathallaDelegateSection(
          supervisor: fakeSupervisor,
          delegateUid: _uid,
          sourceOrg: 'other',
          general: const Text('general section'),
        ),
      ),
    );

    Future<void> sent() => repo().submit(
      ctx: fakeContext,
      info: fakeInfo,
      papers: fakePapers(),
      ids: _ids,
      existing: const FathallaExistingDelegate(
        uid: _uid,
        sourceOrg: 'other',
        info: fakeInfo,
      ),
    );

    bool enabled(WidgetTester t) =>
        t.widget<ButtonStyleButton>(_key('fathalla_send_papers')).enabled;

    testWidgets('profile: the button opens the form with their details', (
      t,
    ) async {
      await pump(t, section());
      expect(find.text('general section'), findsOneWidget);
      expect(enabled(t), isTrue);
      await tapOn(t, _key('fathalla_send_papers'));
      expect(find.byType(FathallaRequestFormScreen), findsOneWidget);
      final id = t.widget<EditableText>(
        find.byWidgetPredicate(
          (w) => w is EditableText && w.controller.text == '29901010100000',
        ),
      );
      final phone = t.widget<EditableText>(
        find.byWidgetPredicate(
          (w) => w is EditableText && w.controller.text == '01000001193',
        ),
      );
      expect([id.readOnly, phone.readOnly], [true, true]);
      expect(find.text('نفس المسجل للمندوب، ومش بيتغير من هنا'), findsWidgets);
    });

    testWidgets('profile: off with the reason', (t) async {
      await closed('create', 'rejected', const Duration(minutes: 1));
      await pump(t, section());
      expect(enabled(t), isFalse);
      expect(find.textContaining('جرّب بعد 10 دقايق'), findsOneWidget);
      expect(find.text('general section'), findsOneWidget);
    });

    testWidgets('profile: a check that could not run keeps the general section '
        'and can be tried again', (t) async {
      var offline = true;
      FathallaDelegate.debugRepository = () => _FlakyRepository(
        firestore: db,
        files: files,
        now: () => _now,
        offline: () => offline,
      );
      await pump(t, section());
      expect(find.text('general section'), findsOneWidget);
      expect(_key('fathalla_send_papers'), findsNothing);
      offline = false;
      await tapOn(t, _key('fathalla_section_retry'));
      expect(enabled(t), isTrue);
      expect(find.text('general section'), findsOneWidget);
    });

    testWidgets('profile: sent by someone with both kinds of requests', (
      t,
    ) async {
      await sent();
      await db.doc('$_co/delegates/$_uid').update({'status': 'active'});
      await db.doc('$_co/requests/${_ids.request}').update({
        'status': 'approved',
      });
      await pump(t, section());
      expect(_key('fathalla_do_delete'), findsOneWidget);
      expect(find.text('general section'), findsOneWidget);
      expect(_key('fathalla_send_papers'), findsNothing);
    });

    testWidgets('sent by someone else meanwhile: says so, keeps the form, and '
        'the profile shows their request', (t) async {
      await pump(t, section());
      await tapOn(t, _key('fathalla_send_papers'));
      final form = t.widget<FathallaRequestFormScreen>(
        find.byType(FathallaRequestFormScreen),
      );
      await sent();
      final l = lookupAppLocalizations(const Locale('ar'));
      await expectLater(
        repo().submit(
          ctx: fakeContext,
          info: fakeInfo,
          papers: fakePapers(),
          ids: const FathallaRequestIds(
            request: 'seed-fake-r1202',
            delegate: _uid,
          ),
          existing: form.existing,
        ),
        throwsA(
          isA<SubscriptionSubmitFailure>().having(
            (f) => fathallaFailureText(l, f),
            'text',
            l.fatSentByOther,
          ),
        ),
      );
      expect(find.byType(FathallaRequestFormScreen), findsOneWidget);
      await t.binding.handlePopRoute();
      await _settle(t);
      expect(_key('fathalla_send_papers'), findsNothing);
      expect(_key('fathalla_delegate_section'), findsOneWidget);
    });

    testWidgets('the receipt asks no «who pays»', (t) async {
      await pump(
        t,
        FathallaRequestFormScreen(
          supervisor: fakeSupervisor,
          chain: const BaseChain(uid: 'base', name: 'Fathalla Fake'),
          repository: repo(),
          existing: const FathallaExistingDelegate(
            uid: _uid,
            sourceOrg: 'other',
            info: fakeInfo,
          ),
        ),
      );
      await tapOn(t, _key('fathalla_next'));
      expect(find.textContaining('من 7 أوراق جاهزة'), findsOneWidget);
      expect(_key('fathalla_choice_paymentReceipt'), findsNothing);
      expect(_key('fathalla_choice_insuranceLetter'), findsOneWidget);
    });

    testWidgets('a later fix or edit keeps the ID and the mobile', (t) async {
      await sent();
      final d = (await db.doc('$_co/delegates/$_uid').get()).data()!;
      for (final marked in [true, false]) {
        await pump(
          t,
          FathallaEditScreen.update(
            ctx: fakeContext,
            repository: repo(),
            delegate: {...d, 'uid': _uid, kFathallaExistingDelegate: marked},
          ),
        );
        final phone = t.widget<EditableText>(
          find.byWidgetPredicate(
            (w) => w is EditableText && w.controller.text == d['phoneNumber'],
          ),
        );
        expect(phone.readOnly, marked);
      }
    });

    group('card', () {
      late int general;
      setUp(() => general = 0);

      Widget card(FathallaAction action) => Scaffold(
        body: Builder(
          builder: (c) => TextButton(
            onPressed: () => openDelegateRequest(
              c,
              supervisor: fakeSupervisor,
              delegateUid: _uid,
              action: action,
              general: () async {
                general++;
                return true;
              },
            ),
            child: const Text('go'),
          ),
        ),
      );

      testWidgets('asks where, and goes there', (t) async {
        await sent();
        await pump(t, card(FathallaAction.delete));
        await tapOn(t, find.text('go'));
        expect(find.textContaining('ومنها فتح الله'), findsOneWidget);
        await tapOn(t, find.text('كل السلاسل'));
        expect(general, 1);
        expect(find.byType(AlertDialog), findsNothing);

        await tapOn(t, find.text('go'));
        await tapOn(t, find.text('فتح الله بس'));
        expect(general, 1);
        expect(find.byType(AlertDialog), findsOneWidget);
      });

      testWidgets('an edit before the approval has one place, so no question', (
        t,
      ) async {
        await sent();
        await pump(t, card(FathallaAction.update));
        await tapOn(t, find.text('go'));
        expect(find.text('تعديل إيه؟'), findsNothing);
        expect(general, 1);
      });

      testWidgets('closing the question sends nothing', (t) async {
        await sent();
        await db.doc('$_co/delegates/$_uid').update({'status': 'active'});
        await pump(t, card(FathallaAction.update));
        await tapOn(t, find.text('go'));
        expect(find.text('تعديل إيه؟'), findsOneWidget);
        await t.binding.handlePopRoute();
        await _settle(t);
        expect(general, 0);
        expect(find.byType(FathallaEditScreen), findsNothing);
      });
    });

    for (final blocked in [false, true]) {
      testWidgets('English at 200% text, blocked $blocked: no overflow', (
        t,
      ) async {
        if (blocked) await db.doc(_general).update({'status': 'suspended'});
        await pump(t, section(), locale: const Locale('en'), scale: 2);
        expect(t.takeException(), isNull);
        expect(enabled(t), !blocked);
      });
    }
  });
}
