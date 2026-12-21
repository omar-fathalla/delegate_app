// TAS-666 (user decision 2026-12-10): a supervisor's delete request is
// decided on the server (approveDelegateDeleteRequest) by the super admin,
// technical support or the delegate's chain admin. The app never deletes the
// delegate itself, and the chain admin sees the delete requests of its chain
// through deleteApproverOrgUids. Fake data only.
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'dart:async';
import 'package:firebase_core/firebase_core.dart';

import 'package:cloud_functions/cloud_functions.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/constants/cloud_functions.dart';
import 'package:delegate_app/features/admin/data/repositories/delegate_subscription_repository_impl.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/presentation/widgets/subscription_request_status_widgets.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

class _MockStorage extends Mock implements FirebaseStorage {}

class _MockFunctions extends Mock implements FirebaseFunctions {}

class _MockCallable extends Mock implements HttpsCallable {}

class _MockResult extends Mock implements HttpsCallableResult<dynamic> {}

const _copy = 'organizations/o1/companies/c1/delegates/d1';

Map<String, dynamic> _deleteReq({String type = 'delete_delegate'}) => {
  'status': 'pending',
  'requestType': type,
  'existingDelegateUid': 'd1',
  'supervisorUid': 'sup',
  'supervisorName': 'مشرف تجريبي',
  'companyUID': 'c1',
  'companyName': 'شركة تجريبية',
  'organizationUID': 'base',
  'organizationName': 'Base',
  'fullName': 'مندوب تجريبي',
  'paymentMethod': 'free_promotion',
  'rejectionReason': 'طلب حذف',
  'createdAt': DateTime(2026, 12, 10).toIso8601String(),
};

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('ar'),
  localizationsDelegates: appLocalizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  theme: AppTheme.lightTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: child),
  ),
);

void main() {
  late FakeFirebaseFirestore db;
  late _MockFunctions functions;
  late _MockCallable callable;
  late DelegateSubscriptionRepositoryImpl repo;

  setUpAll(() => registerFallbackValue(<String, dynamic>{}));

  setUp(() async {
    db = FakeFirebaseFirestore();
    functions = _MockFunctions();
    callable = _MockCallable();
    when(
      () => functions.httpsCallable(
        CloudCallableNames.approveDelegateDeleteRequest,
      ),
    ).thenReturn(callable);
    repo = DelegateSubscriptionRepositoryImpl(
      firestore: db,
      storage: _MockStorage(),
      functions: functions,
    );
    await db.doc('delegate_requests/r1').set(_deleteReq());
    await db.doc(_copy).set({
      'uid': 'd1',
      'companyUID': 'c1',
      'status': 'active',
    });
    await db.doc('users/d1').set({'role': 'delegate'});
  });

  group('approve / reject go through the callable', () {
    test(
      'approve: callable with approve true, the app deletes nothing',
      () async {
        when(
          () => callable.call<dynamic>(any()),
        ).thenAnswer((_) async => _MockResult());
        final result = await repo.approveSubscriptionRequest(
          request: DelegateSubscriptionRequest.fromMap(_deleteReq(), 'r1'),
          reviewerUid: 'oa1',
          reviewerName: 'أدمن السلسلة',
          reviewerRole: 'organizationAdmin',
        );
        expect(result.isRight(), isTrue);
        final payload =
            verify(() => callable.call<dynamic>(captureAny())).captured.single
                as Map;
        expect(payload, {
          'requestId': 'r1',
          'approve': true,
          'reason': '',
          'reviewerName': 'أدمن السلسلة',
        });
        // The server deletes; the client wrote nothing (the mock did nothing).
        expect((await db.doc(_copy).get()).exists, isTrue);
        expect((await db.doc('users/d1').get()).exists, isTrue);
        expect(
          (await db.doc('delegate_requests/r1').get()).data()!['status'],
          'pending',
        );
      },
    );

    test(
      'reject: callable with approve false and the reason, no client write',
      () async {
        when(
          () => callable.call<dynamic>(any()),
        ).thenAnswer((_) async => _MockResult());
        final result = await repo.rejectSubscriptionRequest(
          request: DelegateSubscriptionRequest.fromMap(_deleteReq(), 'r1'),
          reason: 'المندوب لسه شغال',
          reviewerUid: 'oa1',
          reviewerName: 'أدمن السلسلة',
        );
        expect(result.isRight(), isTrue);
        final payload =
            verify(() => callable.call<dynamic>(captureAny())).captured.single
                as Map;
        expect(payload['approve'], isFalse);
        expect(payload['reason'], 'المندوب لسه شغال');
        final req = (await db.doc('delegate_requests/r1').get()).data()!;
        expect(req['status'], 'pending');
        expect(req['rejectionReason'], 'طلب حذف');
        final alerts = await db.collection('notifications').get();
        expect(alerts.docs, isEmpty);
      },
    );

    test('server refusal: its Arabic message is shown', () async {
      when(() => callable.call<dynamic>(any())).thenThrow(
        FirebaseFunctionsException(
          code: 'permission-denied',
          message: 'المندوب ده مش في سلسلتك، فالطلب مش ليك.',
          details: {'reason': 'org_not_approver'},
        ),
      );
      final result = await repo.approveSubscriptionRequest(
        request: DelegateSubscriptionRequest.fromMap(_deleteReq(), 'r1'),
        reviewerUid: 'oa3',
        reviewerName: 'OA3',
      );
      expect(
        result.fold((f) => f.message, (_) => ''),
        'المندوب ده مش في سلسلتك، فالطلب مش ليك.',
      );
      expect((await db.doc(_copy).get()).exists, isTrue);
    });

    test(
      'function not deployed or network: generic text, retry finishes the delete',
      () {
        expect(
          deleteDecisionCallableMessage(
            FirebaseFunctionsException(code: 'not-found', message: 'NOT_FOUND'),
            approve: true,
          ),
          'خدمة طلبات الحذف غير متاحة حالياً. حاول لاحقاً.',
        );
        expect(
          deleteDecisionCallableMessage(
            FirebaseFunctionsException(code: 'internal', message: 'boom'),
            approve: true,
          ),
          contains('أعد المحاولة'),
        );
        expect(
          deleteDecisionCallableMessage(
            FirebaseFunctionsException(code: 'unavailable', message: ''),
            approve: false,
          ),
          'تعذّر رفض طلب الحذف. حاول مرة أخرى.',
        );
      },
    );

    test('another request type never calls the delete callable', () async {
      final result = await repo.rejectSubscriptionRequest(
        request: DelegateSubscriptionRequest.fromMap(
          _deleteReq(type: 'new_delegate'),
          'r1',
        ),
        reason: 'x',
        reviewerUid: 'sa',
        reviewerName: 'SA',
      );
      expect(result.isRight(), isTrue);
      verifyNever(
        () => functions.httpsCallable(
          CloudCallableNames.approveDelegateDeleteRequest,
        ),
      );
      expect(
        (await db.doc('delegate_requests/r1').get()).data()!['status'],
        'rejected',
      );
    });
  });

  group('the chain admin\'s list', () {
    test(
      'its chain\'s requests plus the delete requests it reviews, once each',
      () async {
        await db.doc('delegate_requests/own').set({
          ..._deleteReq(type: 'new_delegate'),
          'organizationUID': 'o1',
          'createdAt': DateTime(2026, 12, 9).toIso8601String(),
        });
        await db.doc('delegate_requests/r1').update({
          'deleteApproverOrgUids': ['o1', 'o2'],
        });
        await db.doc('delegate_requests/other').set({
          ..._deleteReq(),
          'deleteApproverOrgUids': ['o3'],
        });
        final list = await repo
            .getSubscriptionRequestsStream(organizationUID: 'o1')
            .first;
        expect(list.map((r) => r.id), ['r1', 'own']);
      },
    );

    DelegateSubscriptionRequest r(String id, int day) =>
        DelegateSubscriptionRequest.fromMap({
          ..._deleteReq(),
          'createdAt': DateTime(2026, 12, day).toIso8601String(),
        }, id);

    test(
      'mergeRequestStreams: waits for both, dedupes by id, newest first',
      () async {
        final main = StreamController<List<DelegateSubscriptionRequest>>();
        final extra = StreamController<List<DelegateSubscriptionRequest>>();
        final out = <List<String>>[];
        final sub = mergeRequestStreams(
          main.stream,
          extra.stream,
        ).listen((l) => out.add(l.map((e) => e.id).toList()));
        extra.add([r('x', 9)]);
        await Future<void>.delayed(Duration.zero);
        expect(out, isEmpty, reason: 'waits for the main list');
        main.add([r('a', 8), r('x', 9)]);
        await Future<void>.delayed(Duration.zero);
        extra.add([r('y', 10)]);
        await Future<void>.delayed(Duration.zero);
        expect(out, [
          ['x', 'a'],
          ['y', 'x', 'a'],
        ]);
        await sub.cancel();
        await main.close();
        await extra.close();
      },
    );

    test(
      'mergeRequestStreams: a denied extra query (rules not deployed) shows the main list',
      () async {
        final main = StreamController<List<DelegateSubscriptionRequest>>();
        final extra = StreamController<List<DelegateSubscriptionRequest>>();
        final out = <List<String>>[];
        final errors = <Object>[];
        final sub = mergeRequestStreams(main.stream, extra.stream).listen(
          (l) => out.add(l.map((e) => e.id).toList()),
          onError: errors.add,
        );
        main.add([r('a', 8)]);
        await Future<void>.delayed(Duration.zero);
        expect(out, isEmpty, reason: 'waits for the extra answer');
        extra.addError(Exception('permission-denied'));
        await Future<void>.delayed(Duration.zero);
        expect(out, [
          ['a'],
        ]);
        expect(errors, isEmpty);
        await sub.cancel();
        await main.close();
        await extra.close();
      },
    );
  });

  group('TAS-867 base chain with config unreadable', () {
    DelegateSubscriptionRequest r(String id, int day) =>
        DelegateSubscriptionRequest.fromMap({
          ..._deleteReq(),
          'createdAt': DateTime(2026, 12, day).toIso8601String(),
        }, id);

    test(
      'mergeRequestStreams(tolerateMainDenied): a denied chain query shows the delete requests',
      () async {
        final main = StreamController<List<DelegateSubscriptionRequest>>();
        final extra = StreamController<List<DelegateSubscriptionRequest>>();
        final out = <List<String>>[];
        final errors = <Object>[];
        var done = false;
        final sub =
            mergeRequestStreams(
              main.stream,
              extra.stream,
              tolerateMainDenied: true,
            ).listen(
              (l) => out.add(l.map((e) => e.id).toList()),
              onError: errors.add,
              onDone: () => done = true,
            );
        main.addError(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
        await main.close(); // Firestore closes a denied listener.
        extra.add([r('del1', 5)]);
        await Future<void>.delayed(Duration.zero);
        expect(errors, isEmpty);
        expect(out, [
          ['del1'],
        ]);
        expect(done, isFalse, reason: 'still follows the delete requests');
        extra.add([r('del1', 5), r('del2', 9)]);
        await Future<void>.delayed(Duration.zero);
        expect(out.last, ['del2', 'del1']);
        await extra.close();
        await Future<void>.delayed(Duration.zero);
        expect(done, isTrue);
        await sub.cancel();
      },
    );

    test(
      'mergeRequestStreams(tolerateMainDenied): another main error still reaches the screen',
      () async {
        final main = StreamController<List<DelegateSubscriptionRequest>>();
        final extra = StreamController<List<DelegateSubscriptionRequest>>();
        final errors = <Object>[];
        final sub = mergeRequestStreams(
          main.stream,
          extra.stream,
          tolerateMainDenied: true,
        ).listen((_) {}, onError: errors.add);
        main.addError(
          FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'),
        );
        await Future<void>.delayed(Duration.zero);
        expect(errors, hasLength(1));
        await sub.cancel();
        await main.close();
        await extra.close();
      },
    );

    test(
      'mergeRequestStreams without the flag: a denied chain query is an error (known non-base chain)',
      () async {
        final main = StreamController<List<DelegateSubscriptionRequest>>();
        final extra = StreamController<List<DelegateSubscriptionRequest>>();
        final errors = <Object>[];
        final sub = mergeRequestStreams(
          main.stream,
          extra.stream,
        ).listen((_) {}, onError: errors.add);
        main.addError(
          FirebaseException(
            plugin: 'cloud_firestore',
            code: 'permission-denied',
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(errors, hasLength(1));
        await sub.cancel();
        await main.close();
        await extra.close();
      },
    );
  });

  group('approve / reject buttons', () {
    // The server wrote o1 as the reviewing chain (deleteApproverOrgUids).
    Future<void> pump(
      WidgetTester t,
      UserRole role, {
      String type = 'delete_delegate',
      String viewerOrg = 'o1',
      bool checked = true,
      List<String> approvers = const ['o1'],
    }) => t.pumpWidget(
      _app(
        SubscriptionRequestPendingActions(
          request: DelegateSubscriptionRequest.fromMap({
            ..._deleteReq(type: type),
            if (checked) 'deleteCheck': 'ok',
            if (checked) 'deleteApproverOrgUids': approvers,
          }, 'r1'),
          role: role,
          viewerOrganizationUID: viewerOrg,
          onApprove: () {},
          onReject: () {},
        ),
      ),
    );

    testWidgets('chain admin approves or rejects a delete request', (t) async {
      await pump(t, UserRole.organizationAdmin);
      expect(find.text('اعتماد الحذف النهائي'), findsOneWidget);
      expect(find.text('رفض طلب الحذف'), findsOneWidget);
    });

    // TAS-858: the server lists the base chain when it holds the delegate in
    // the request's company; then its admin decides like any listed chain.
    testWidgets('base chain admin listed by the server approves or rejects', (
      t,
    ) async {
      await pump(
        t,
        UserRole.organizationAdmin,
        viewerOrg: 'base',
        approvers: const ['base', 'o1'],
      );
      expect(find.text('اعتماد الحذف النهائي'), findsOneWidget);
      expect(find.text('رفض طلب الحذف'), findsOneWidget);
    });

    // Grok review: a chain admin outside deleteApproverOrgUids (e.g. the
    // base chain when it does not hold the delegate) gets no buttons; the
    // server would refuse it with org_not_approver.
    for (final org in ['base', '']) {
      testWidgets(
        'chain admin of "$org" not in deleteApproverOrgUids only waits',
        (t) async {
          await pump(t, UserRole.organizationAdmin, viewerOrg: org);
          expect(find.text('اعتماد الحذف النهائي'), findsNothing);
          expect(find.text('رفض طلب الحذف'), findsNothing);
        },
      );
    }

    // code-review: a request sent before the trigger was deployed has no
    // deleteCheck; the chain admin keeps the buttons and the server decides.
    testWidgets('chain admin keeps the buttons on a request not checked yet', (
      t,
    ) async {
      await pump(
        t,
        UserRole.organizationAdmin,
        viewerOrg: 'base',
        checked: false,
      );
      expect(find.text('اعتماد الحذف النهائي'), findsOneWidget);
      expect(find.text('رفض طلب الحذف'), findsOneWidget);
    });

    test('deleteApproverOrgUids is read from the request map', () {
      final r = DelegateSubscriptionRequest.fromMap({
        ..._deleteReq(),
        'deleteApproverOrgUids': ['o1', 'o2'],
        'deleteCheck': 'ok',
      }, 'r1');
      expect(r.deleteApproverOrgUids, ['o1', 'o2']);
      expect(r.deleteChecked, isTrue);
      expect(
        r
            .copyWith(status: SubscriptionRequestStatus.approved)
            .deleteApproverOrgUids,
        ['o1', 'o2'],
      );
      expect(
        DelegateSubscriptionRequest.fromMap(
          _deleteReq(),
          'r2',
        ).deleteApproverOrgUids,
        isEmpty,
      );
    });

    testWidgets('chain admin only waits on any other request', (t) async {
      await pump(t, UserRole.organizationAdmin, type: 'new_delegate');
      expect(find.text('اعتماد وتفعيل'), findsNothing);
      expect(find.text('رفض الطلب'), findsNothing);
      expect(find.textContaining('قيد الانتظار'), findsOneWidget);
    });

    testWidgets('supervisor and company admin only wait', (t) async {
      for (final role in [UserRole.admin, UserRole.hr]) {
        await pump(t, role);
        expect(
          find.text('اعتماد الحذف النهائي'),
          findsNothing,
          reason: role.name,
        );
        expect(find.text('رفض طلب الحذف'), findsNothing, reason: role.name);
      }
    });

    testWidgets('super admin keeps both buttons', (t) async {
      await pump(t, UserRole.superAdmin);
      expect(find.text('اعتماد الحذف النهائي'), findsOneWidget);
      expect(find.text('رفض طلب الحذف'), findsOneWidget);
    });
  });
}
