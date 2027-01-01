// TAS-1191: «فتح الله» in «الطلبات», the fix screen, and which way a request
// on a delegate goes from its card and its profile. Fake data only.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/platform/web_runtime_policy.dart';
import 'package:delegate_app/features/admin/data/datasources/storage_upload_intent.dart';
import 'package:delegate_app/features/fathalla_requests/data/fathalla_followup_repository.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_draft.dart';
import 'package:delegate_app/features/fathalla_requests/domain/fathalla_request.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_delegate_requests.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_edit_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_lost_card_screen.dart';
import 'package:delegate_app/features/fathalla_requests/presentation/fathalla_requests_tab.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fathalla_test_data.dart';

const _co = 'organizations/base/companies/co1';
const _uid = 'seed-fake-d1190';

Future<void> _settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 100));
  }
}

Finder _key(String k) => find.byKey(ValueKey(k));

/// A list that loads, then fails when the test says so.
class _BrokenRepository extends FathallaFollowupRepository {
  _BrokenRepository(FakeFirebaseFirestore db) : super(firestore: db);

  // `onCancel`: without one, cancel answers outside the test's clock.
  final requests = StreamController<List<FathallaRequest>>(
    onCancel: () async {},
  );
  bool fixed = false;

  @override
  Stream<List<FathallaRequest>> watchRequests(String org, String co) {
    if (fixed) return super.watchRequests(org, co);
    super.watchRequests(org, co).first.then(requests.add);
    return requests.stream;
  }
}

void main() {
  late FakeFirebaseFirestore db;
  late List<Map<String, dynamic>> resubmits;

  FathallaFollowupRepository repo() => FathallaFollowupRepository(
    firestore: db,
    files: FakeFileStore(),
    duplicateCheck: (_) async => const {'duplicate': false},
    resubmit: (d) async => resubmits.add(d),
    uploadIntent: (_, _) async => const StorageIntentResult.ok(),
  );

  Future<void> request(
    String id,
    String action,
    String status, {
    String name = 'أحمد علي',
    Map<String, dynamic> extra = const {},
  }) => db.doc('$_co/requests/$id').set({
    'uid': id,
    'actionType': action,
    'status': status,
    'targetDelegateId': _uid,
    'targetDelegateName': name,
    'organizationUID': 'base',
    'companyUID': 'co1',
    'updatedAt': Timestamp.fromDate(DateTime(2027)),
    ...extra,
  });

  setUp(() async {
    WebRuntimePolicy.debugIsWebOverride = false;
    db = FakeFirebaseFirestore();
    resubmits = [];
    await db.doc('config/subscriptions').set({
      'freeChainOrgUids': ['base', 'other'],
    });
    await db.doc('organizations/base').set({'name': 'Fathalla Fake'});
    await db.doc(_co).set({'name': 'Fake Co', 'type': 'Product'});
    final fixture = jsonDecode(
      File('test/fixtures/fathalla_create_request.json').readAsStringSync(),
    );
    await db.doc('$_co/delegates/$_uid').set({
      ...Map<String, dynamic>.from(fixture['delegate'] as Map),
      'status': 'active',
    });
    FathallaDelegate.debugRepository = repo;
  });
  tearDown(() {
    WebRuntimePolicy.debugReset();
    FathallaDelegate.debugRepository = null;
  });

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
        theme: AppTheme.lightTheme(),
        locale: locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        builder: (c, child) => MediaQuery(
          data: MediaQuery.of(c).copyWith(textScaler: TextScaler.linear(scale)),
          child: child!,
        ),
        home: home,
      ),
    );
    await _settle(t);
  }

  Widget tab() => Scaffold(
    body: FathallaRequestsTab(supervisor: fakeSupervisor, repository: repo()),
  );

  Future<void> tapOn(WidgetTester t, Finder f) async {
    await t.ensureVisible(f);
    await t.pump();
    await t.tap(f);
    await _settle(t);
  }

  group('the tab', () {
    testWidgets('reason and fix on what was sent back; cancel on open ones', (
      t,
    ) async {
      await request(
        'back',
        'create',
        'action_required',
        extra: {'rejectionReason': 'صورة البطاقة مش واضحة'},
      );
      await request('wait', 'suspend', 'pending', name: 'سعيد');
      await request('done', 'delete', 'approved', name: 'منى');
      await pump(t, tab());
      expect(find.text('الأدمن: صورة البطاقة مش واضحة'), findsOneWidget);
      expect(_key('fathalla_fix_back'), findsOneWidget);
      expect(_key('fathalla_cancel_back'), findsOneWidget);
      expect(_key('fathalla_fix_wait'), findsNothing);
      expect(_key('fathalla_cancel_wait'), findsOneWidget);
      await tapOn(t, _key('fathalla_filter_action_required'));
      expect(find.text('سعيد'), findsNothing);
      await tapOn(t, _key('fathalla_filter_all'));
      await t.enterText(find.byType(TextField), 'منى');
      await _settle(t);
      expect(_key('fathalla_request_done'), findsOneWidget);
      expect(_key('fathalla_cancel_done'), findsNothing);
      expect(_key('fathalla_request_back'), findsNothing);
    });

    testWidgets('cancel asks first, then the request is cancelled', (t) async {
      await request('wait', 'suspend', 'pending');
      await pump(t, tab());
      await tapOn(t, _key('fathalla_cancel_wait'));
      expect(find.text('تلغي الطلب؟'), findsOneWidget);
      await tapOn(t, find.text('سيبه'));
      expect((await db.doc('$_co/requests/wait').get())['status'], 'pending');
      await tapOn(t, _key('fathalla_cancel_wait'));
      await tapOn(t, _key('fathalla_confirm'));
      expect(find.text('الطلب اتلغى'), findsOneWidget);
      expect((await db.doc('$_co/requests/wait').get())['status'], 'cancelled');
    });

    testWidgets('empty, and a failed load offers a retry', (t) async {
      await pump(t, tab());
      expect(find.text('مفيش طلبات عند فتح الله'), findsOneWidget);
      var fail = true;
      await pump(
        t,
        Scaffold(
          body: FathallaRequestsTab(
            key: UniqueKey(),
            supervisor: fakeSupervisor,
            repository: repo(),
            loadChain: () =>
                fail ? Future.error('offline') : repo().baseChain(),
          ),
        ),
      );
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      fail = false;
      await tapOn(t, find.text('إعادة المحاولة'));
      expect(find.text('مفيش طلبات عند فتح الله'), findsOneWidget);
    });
  });

  testWidgets('a list whose listener stopped says so, and a retry works', (
    t,
  ) async {
    await request('wait', 'suspend', 'pending');
    final broken = _BrokenRepository(db);
    await pump(
      t,
      Scaffold(
        body: FathallaRequestsTab(
          supervisor: fakeSupervisor,
          repository: broken,
        ),
      ),
    );
    expect(_key('fathalla_request_wait'), findsOneWidget);
    broken.requests.addError(StateError('permission-denied'));
    await _settle(t);
    expect(_key('fathalla_request_wait'), findsNothing);
    broken.fixed = true;
    await tapOn(t, find.text('إعادة المحاولة'));
    expect(_key('fathalla_request_wait'), findsOneWidget);
  });

  group('fix a request', () {
    Future<void> openFix(
      WidgetTester t, {
      String refused = 'nationalityId',
    }) async {
      await request(
        'back',
        'create',
        'action_required',
        extra: {
          'review': {
            'documents': [
              {
                'documentKey': refused,
                'status': 'rejected',
                'reason': 'مش واضحة',
              },
              {'documentKey': 'personalPhoto', 'status': 'approved'},
            ],
          },
        },
      );
      final data = (await db.doc('$_co/requests/back').get()).data()!;
      await pump(
        t,
        Scaffold(
          body: Builder(
            builder: (c) => TextButton(
              onPressed: () => Navigator.of(c).push(
                MaterialPageRoute<bool>(
                  builder: (_) => FathallaEditScreen.fix(
                    ctx: fakeContext,
                    repository: repo(),
                    request: FathallaRequest('back', data),
                    picker: (_) async => fakeFile('id.jpg'),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tapOn(t, find.text('open'));
    }

    testWidgets('the refused paper blocks until a new file, then it is sent', (
      t,
    ) async {
      await openFix(t);
      expect(find.text('محتاج يتغيّر'), findsOneWidget);
      expect(find.text('مرفوض: مش واضحة'), findsOneWidget);
      expect(find.textContaining('موجود عند فتح الله'), findsWidgets);
      await tapOn(t, _key('fathalla_edit_send'));
      expect(resubmits, isEmpty);
      expect(find.text('ارفع ملف جديد للورقة دي'), findsOneWidget);
      await tapOn(t, _key('fathalla_pick_nationalityId'));
      await tapOn(t, find.text('صورة من المعرض'));
      await tapOn(t, _key('fathalla_edit_send'));
      expect(resubmits, hasLength(1));
      expect(find.text('open'), findsOneWidget);
      expect(find.text('الطلب رجع لأدمن فتح الله'), findsOneWidget);
    });

    testWidgets('a refused receipt the company pays can go back', (t) async {
      await db.doc('$_co/delegates/$_uid').update({
        'isDeductedFromCompany': true,
      });
      await openFix(t, refused: 'paymentReceipt');
      await tapOn(t, _key('fathalla_edit_send'));
      expect(resubmits, hasLength(1));
      expect(resubmits.single['receiptCode'], '');
    });

    testWidgets('leaving with a new file asks first', (t) async {
      await openFix(t);
      await tapOn(t, _key('fathalla_pick_nationalityId'));
      await tapOn(t, find.text('صورة من المعرض'));
      await t.binding.handlePopRoute();
      await _settle(t);
      expect(find.byType(AlertDialog), findsOneWidget);
    });
  });

  testWidgets('a new update: nothing changed is not sent; a mobile is', (
    t,
  ) async {
    final d = (await db.doc('$_co/delegates/$_uid').get()).data()!;
    await pump(
      t,
      FathallaEditScreen.update(
        ctx: fakeContext,
        repository: repo(),
        delegate: {...d, 'uid': _uid},
      ),
    );
    await tapOn(t, _key('fathalla_edit_send'));
    expect(find.text('لسه ماغيرتش حاجة'), findsOneWidget);
    expect((await db.collection('$_co/requests').get()).docs, isEmpty);
    final phone = find.byWidgetPredicate(
      (w) => w is EditableText && w.controller.text == '01000001190',
    );
    await t.ensureVisible(phone);
    await t.enterText(phone, '01000001199');
    await tapOn(t, _key('fathalla_edit_send'));
    final r = (await db.collection('$_co/requests').get()).docs.single;
    expect(r['requestedData'], containsPair('phoneNumber', '01000001199'));
  });

  testWidgets('lost card: receipt and number are both needed', (t) async {
    await pump(
      t,
      FathallaLostCardScreen(
        ctx: fakeContext,
        repository: repo(),
        delegateUid: _uid,
        delegateName: 'أحمد',
        picker: (_) async => fakeFile('r.jpg'),
      ),
    );
    await tapOn(t, _key('fathalla_lost_send'));
    expect((await db.collection('$_co/requests').get()).docs, isEmpty);
    await tapOn(t, _key('fathalla_lost_pick'));
    await tapOn(t, find.text('صورة من المعرض'));
    await t.enterText(find.byType(TextField), '٧٧٧');
    await tapOn(t, _key('fathalla_lost_send'));
    final r = (await db.collection('$_co/requests').get()).docs.single;
    expect((r['requestedData'] as Map)['lostIdReceiptCode'], '777');
  });

  group('a request on a delegate', () {
    late int general;
    setUp(() => general = 0);

    Widget card(FathallaAction action, {String uid = _uid}) => Scaffold(
      body: Builder(
        builder: (c) => TextButton(
          onPressed: () => openDelegateRequest(
            c,
            supervisor: fakeSupervisor,
            delegateUid: uid,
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

    testWidgets('card, papers delegate: delete goes to the base chain', (
      t,
    ) async {
      await pump(t, card(FathallaAction.delete));
      await tapOn(t, find.text('go'));
      expect(find.text('تطلب حذف المندوب؟'), findsOneWidget);
      expect(find.textContaining('من فتح الله بس'), findsOneWidget);
      await tapOn(t, _key('fathalla_confirm'));
      final r = (await db.collection('$_co/requests').get()).docs.single;
      expect(r['actionType'], 'delete');
      expect(general, 0);
    });

    testWidgets('card, papers delegate: edit opens the base-chain screen', (
      t,
    ) async {
      await pump(t, card(FathallaAction.update));
      await tapOn(t, find.text('go'));
      expect(find.byType(FathallaEditScreen), findsOneWidget);
      expect(general, 0);
    });

    testWidgets('card, any other delegate keeps the general way', (t) async {
      await db.doc('$_co/delegates/linked').set({'uid': 'linked'});
      for (final uid in ['linked', 'not-there']) {
        await pump(t, card(FathallaAction.delete, uid: uid));
        await tapOn(t, find.text('go'));
      }
      expect(general, 2);
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a failed check opens neither way', (t) async {
      FathallaDelegate.debugRepository = () => throw StateError('offline');
      await pump(t, card(FathallaAction.delete));
      await tapOn(t, find.text('go'));
      expect(general, 0);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.textContaining('ماقدرناش نحمّل'), findsOneWidget);
    });

    Widget section(String uid) => Scaffold(
      body: SingleChildScrollView(
        child: FathallaDelegateSection(
          supervisor: fakeSupervisor,
          delegateUid: uid,
          sourceOrg: 'other',
          general: const Text('general section'),
        ),
      ),
    );

    testWidgets('profile: one delete either way', (t) async {
      await pump(t, section(_uid));
      expect(_key('fathalla_do_delete'), findsOneWidget);
      expect(find.text('general section'), findsNothing);
      await pump(t, KeyedSubtree(key: UniqueKey(), child: section('x')));
      expect(_key('fathalla_do_delete'), findsNothing);
      expect(find.text('general section'), findsOneWidget);
    });

    testWidgets('profile: after a request, the open one takes the buttons\' '
        'place', (t) async {
      await pump(t, section(_uid));
      await tapOn(t, _key('fathalla_do_suspend'));
      await tapOn(t, _key('fathalla_confirm'));
      expect(
        find.text('فيه طلب مفتوح: إيقاف مندوب · قيد المراجعة'),
        findsOneWidget,
      );
      expect(_key('fathalla_do_delete'), findsNothing);
    });
  });

  for (final (name, home) in <(String, Widget Function())>[
    ('tab', tab),
    (
      'edit',
      () => FathallaEditScreen.fix(
        ctx: fakeContext,
        repository: repo(),
        request: FathallaRequest('back', const {
          'actionType': 'create',
          'status': 'action_required',
          'targetDelegateId': _uid,
          'targetDelegateName': 'Fake Delegate With A Long Name',
          'organizationUID': 'base',
          'companyUID': 'co1',
          'rejectionReason': 'Please send clearer papers',
          'review': {
            'documents': [
              {'documentKey': 'paymentReceipt', 'status': 'rejected'},
              {'documentKey': 'insuranceLetter', 'status': 'rejected'},
            ],
          },
        }),
      ),
    ),
    (
      'lost card',
      () => FathallaLostCardScreen(
        ctx: fakeContext,
        repository: repo(),
        delegateUid: _uid,
        delegateName: 'Fake',
      ),
    ),
    (
      'profile section',
      () => Scaffold(
        body: SingleChildScrollView(
          child: FathallaDelegateSection(
            supervisor: fakeSupervisor,
            delegateUid: _uid,
            sourceOrg: 'other',
            general: const SizedBox(),
          ),
        ),
      ),
    ),
  ]) {
    testWidgets('English at 200% text, $name: no overflow', (t) async {
      if (name != 'profile section') {
        await request(
          'back',
          'create',
          'action_required',
          extra: {'rejectionReason': 'Please send clearer papers'},
        );
      }
      await pump(t, home(), locale: const Locale('en'), scale: 2);
      expect(t.takeException(), isNull);
    });
  }

  test('files over the limit are refused by the shared check', () {
    expect(fathallaFileProblem(10, 'r.jpg', 11 << 20), isNotNull);
  });
}
