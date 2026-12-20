// TAS-838: «متابعة اعتمادات وطلبات المناديب» follows the app language. In
// English no Arabic letter is left on the list, the cards (every request
// type, payment method and payment state), the approve / reject dialogs and
// the failure texts; in Arabic the texts stay as they were (Maestro
// dev-supervisor-2-delegates waits for the Arabic title). Fake data only.
import 'package:dartz/dartz.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/domain/repositories/delegate_subscription_repository.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/injection_container.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

final _arabic = RegExp('[؀-ۿ]');

class _FakeRepo extends Fake implements DelegateSubscriptionRepository {
  _FakeRepo(this.requests);

  final List<DelegateSubscriptionRequest> requests;
  Either<Failure, void> approveResult = const Right(null);
  Either<Failure, void> rejectResult = const Right(null);

  @override
  Stream<List<DelegateSubscriptionRequest>> getSubscriptionRequestsStream({
    SubscriptionRequestStatus? statusFilter,
    String? organizationUID,
    String? companyUID,
    int? limit,
  }) => _stream;

  /// One stream for every build, like a live query the page keeps: the page
  /// asks again on each rebuild (search focus, filter taps).
  late final Stream<List<DelegateSubscriptionRequest>> _stream = Stream.value(
    requests,
  ).asBroadcastStream();

  @override
  Future<Either<Failure, void>> approveSubscriptionRequest({
    required DelegateSubscriptionRequest request,
    required String reviewerUid,
    required String reviewerName,
    String? reviewerRole,
  }) async => approveResult;

  @override
  Future<Either<Failure, void>> rejectSubscriptionRequest({
    required DelegateSubscriptionRequest request,
    required String reason,
    required String reviewerUid,
    required String reviewerName,
  }) async => rejectResult;
}

Delegate _staff(UserRole role) => Delegate(
  uid: 'seed-fake-tas838-${role.name}',
  firstName: 'Khalid',
  middleName: '',
  lastName: 'Rahman',
  fullName: 'Khalid Rahman',
  nationalityID: '29001011234567',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: DelegatePosition.supervisor,
  birthDate: DateTime(1990),
  organizationUID: 'seed-fake-tas838-org',
  organizationName: 'Fake Org',
  companyUID: role == UserRole.admin ? 'seed-fake-tas838-co' : '',
  companyName: 'Fake Company',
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

DelegateSubscriptionRequest _req(String id, Map<String, dynamic> over) =>
    DelegateSubscriptionRequest.fromMap({
      'status': 'pending',
      'requestType': 'new_delegate',
      'fullName': 'Fake Delegate $id',
      'supervisorName': 'Fake Supervisor',
      'supervisorUid': 'seed-fake-tas838-sup',
      'companyUID': 'seed-fake-tas838-co',
      'companyName': 'Fake Company',
      'organizationUID': 'seed-fake-tas838-org',
      'organizationName': 'Fake Org',
      'phoneNumber': '01000000001',
      'nationalId': '29001011234567',
      'subscriptionCycle': 'H1-2027',
      'fee': 500,
      'remainingMonths': 6,
      'paymentMethod': 'paymob',
      'paymentStatus': 'paid',
      'createdAt': DateTime(2026, 12, 10, 15, 30).toIso8601String(),
      ...over,
    }, id);

/// Every request type, payment method and payment state the card shows.
List<DelegateSubscriptionRequest> _allKinds() => [
  _req('paid', {}),
  _req('paymob-unpaid', {'paymentStatus': 'pending'}),
  _req('paymob-failed', {'paymentStatus': 'failed'}),
  _req('paymob-refunded', {'paymentStatus': 'refunded'}),
  _req('paymob-voided', {'paymentStatus': 'voided'}),
  _req('paymob-blocked', {
    'autoApproveBlockedText': 'يوجد مندوب نشط بنفس الرقم القومي من طلب آخر.',
  }),
  _req('company-deduction', {
    'paymentMethod': 'company_deduction',
    'paymentStatus': 'pending',
  }),
  _req('instapay', {
    'paymentMethod': 'instapay',
    'paymentStatus': 'expired',
    'receiptImageUrl': 'https://cdn.example/instapay.jpg',
  }),
  _req('branch-receipt', {
    'paymentMethod': 'branch_receipt',
    'paymentStatus': 'not_required',
    'receiptCode': '12345',
    'receiptImageUrl': 'https://cdn.example/receipt.jpg',
    'remainingMonths': 1,
  }),
  _req('free-promo', {
    'paymentMethod': 'free_promotion',
    'paymentStatus': 'waived',
  }),
  _req('free-chain', {
    'paymentMethod': 'free_chain',
    'paymentStatus': 'waived',
  }),
  _req('renewal-paymob', {
    'requestType': 'renewal',
    'paymentStatus': 'pending',
    'items': [
      {'uid': 'd1', 'fullName': 'Fake One', 'fee': 250},
      {'uid': 'd2', 'fullName': 'Fake Two', 'fee': 250},
    ],
  }),
  _req('renewal-company', {
    'requestType': 'renewal',
    'paymentMethod': 'company_deduction',
    'paymentStatus': 'pending',
    'items': [
      {'uid': 'd1', 'fullName': 'Fake One', 'fee': 250},
    ],
  }),
  _req('add-org', {
    'requestType': 'add_organization',
    'paymentMethod': 'not_required',
    'paymentStatus': 'not_required',
    'currentOrganizationName': 'Fake Base Org',
  }),
  _req('add-org-no-current', {
    'requestType': 'add_organization',
    'paymentMethod': 'not_required',
    'paymentStatus': 'not_required',
  }),
  _req('doc-reupload', {
    'requestType': 'doc_reupload',
    'paymentMethod': 'not_required',
    'paymentStatus': 'not_required',
    'docKeys': ['nationalityId', 'personalPhoto', 'paymentReceipt'],
    'nationalIdFrontUrl': 'https://cdn.example/f.jpg',
    'nationalIdBackUrl': 'https://cdn.example/b.jpg',
    'profileImageUrl': 'https://cdn.example/p.jpg',
    'receiptImageUrl': 'https://cdn.example/r.jpg',
  }),
  _req('nid', {
    'requestType': 'update_national_id',
    'paymentMethod': 'not_required',
    'paymentStatus': 'not_required',
    'proposedNationalId': '29001011234568',
  }),
  _req('delete', {
    'requestType': 'delete_delegate',
    'paymentMethod': 'free_promotion',
    'rejectionReason': 'Left the company',
    'nationalIdFrontUrl': 'https://cdn.example/f.jpg',
    'nationalIdBackUrl': 'https://cdn.example/b.jpg',
  }),
  _req('delete-no-reason', {
    'requestType': 'delete_delegate',
    'paymentMethod': 'free_promotion',
  }),
  _req('approved', {'status': 'approved', 'reviewedBy': 'Fake Reviewer'}),
  _req('approved-delete', {
    'status': 'approved',
    'requestType': 'delete_delegate',
  }),
  _req('approved-nid', {
    'status': 'approved',
    'requestType': 'update_national_id',
    'proposedNationalId': '29001011234568',
  }),
  _req('approved-docs', {
    'status': 'approved',
    'requestType': 'doc_reupload',
    'docKeys': ['personalPhoto'],
  }),
  _req('rejected', {'status': 'rejected', 'rejectionReason': 'Bad photo'}),
  _req('rejected-delete', {
    'status': 'rejected',
    'requestType': 'delete_delegate',
  }),
  _req('cancelled', {'status': 'cancelled'}),
  _req('expired', {'status': 'expired'}),
  _req('cancelled-delete', {
    'status': 'cancelled',
    'requestType': 'delete_delegate',
  }),
];

late _FakeRepo _repo;

Future<void> _pump(
  WidgetTester tester, {
  required Locale locale,
  required UserRole role,
  List<DelegateSubscriptionRequest>? requests,
}) async {
  tester.view.physicalSize = const Size(1000, 30000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  _repo = _FakeRepo(requests ?? _allKinds());
  if (sl.isRegistered<DelegateSubscriptionRepository>()) {
    sl.unregister<DelegateSubscriptionRepository>();
  }
  sl.registerSingleton<DelegateSubscriptionRepository>(_repo);
  addTearDown(() => sl.unregister<DelegateSubscriptionRepository>());
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme(),
      locale: locale,
      localizationsDelegates: appLocalizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: DelegateSubscriptionRequestsPage(currentAdmin: _staff(role)),
    ),
  );
  await tester.pump();
  await tester.pump();
}

/// Every text on screen: Text / RichText data, tooltips, hints and labels.
List<String> _texts(WidgetTester tester) {
  final out = <String>[];
  for (final w in tester.allWidgets) {
    if (w is Text) out.add(w.data ?? w.textSpan?.toPlainText() ?? '');
    if (w is RichText) out.add(w.text.toPlainText());
    if (w is Tooltip) out.add(w.message ?? '');
    if (w is IconButton) out.add(w.tooltip ?? '');
    if (w is TextField) {
      out
        ..add(w.decoration?.hintText ?? '')
        ..add(w.decoration?.labelText ?? '');
    }
  }
  return out.where((t) => t.trim().isNotEmpty).toList();
}

void _expectNoArabic(WidgetTester tester, String where) {
  final arabic = _texts(tester).where(_arabic.hasMatch).toSet();
  expect(arabic, isEmpty, reason: '$where still shows Arabic: $arabic');
}

Finder _card(String name) => find.ancestor(
  of: find.text(name),
  matching: find.byType(SubscriptionRequestListCard),
);

Future<void> _tapOnCard(WidgetTester tester, String name, String button) async {
  await tester.tap(
    find.descendant(of: _card(name), matching: find.text(button)),
  );
  await tester.pumpAndSettle();
}

Future<void> _filter(WidgetTester tester, String label) async {
  await tester.tap(find.textContaining(label).first);
  await tester.pump();
}

void main() {
  for (final role in [UserRole.admin, UserRole.superAdmin]) {
    testWidgets('English (${role.name}): no Arabic on the list and cards', (
      tester,
    ) async {
      await _pump(tester, locale: const Locale('en'), role: role);
      expect(
        find.text(
          role == UserRole.admin
              ? 'Delegate approvals and requests'
              : 'Delegate registration and subscription requests',
        ),
        findsOneWidget,
      );
      _expectNoArabic(tester, 'pending list');
      await _filter(tester, 'All');
      expect(find.text('Fake Delegate expired'), findsOneWidget);
      expect(find.textContaining('EGP 500 (6 months)'), findsWidgets);
      expect(find.textContaining('(1 mo)'), findsOneWidget);
      expect(find.textContaining('PM'), findsWidgets);
      // The server's (Arabic) block reason is not mixed into English.
      expect(find.text('Paid — needs review'), findsOneWidget);
      expect(
        find.textContaining('Renewal request (2 delegates)'),
        findsOneWidget,
      );
      if (role == UserRole.superAdmin) {
        expect(
          find.text(
            'The supervisor replaced ID card and profile photo and '
            'payment receipt; awaiting review',
          ),
          findsOneWidget,
        );
        expect(find.byTooltip('Financial and inventory report'), findsOne);
        expect(find.byTooltip('Company dues'), findsOne);
      }
      _expectNoArabic(tester, 'all requests');
    });
  }

  testWidgets('English: empty states and search have no Arabic', (
    tester,
  ) async {
    await _pump(
      tester,
      locale: const Locale('en'),
      role: UserRole.superAdmin,
      requests: const [],
    );
    expect(find.text('No pending subscription requests'), findsOneWidget);
    expect(find.text('Show all requests'), findsOneWidget);
    _expectNoArabic(tester, 'empty pending');
    for (final label in ['Approved', 'Rejected', 'All']) {
      await _filter(tester, label);
      _expectNoArabic(tester, 'empty $label');
    }
    await tester.enterText(find.byType(TextField), 'nobody');
    await tester.pump();
    expect(find.text('No matching results'), findsOneWidget);
    _expectNoArabic(tester, 'empty search');
  });

  testWidgets('English: approve and reject dialogs have no Arabic', (
    tester,
  ) async {
    await _pump(tester, locale: const Locale('en'), role: UserRole.superAdmin);
    const cases = <(String, String)>[
      ('Fake Delegate paid', 'Approve and activate'),
      ('Fake Delegate paid', 'Reject request'),
      ('Fake Delegate branch-receipt', 'Approve and activate'),
      ('Fake Delegate company-deduction', 'Approve company deduction'),
      ('Fake Delegate renewal-company', 'Approve company deduction'),
      ('Fake Delegate add-org', 'Approve and activate'),
      ('Fake Delegate doc-reupload', 'Approve documents'),
      ('Fake Delegate doc-reupload', 'Reject documents'),
      ('Fake Delegate nid', 'Approve national ID change'),
      ('Fake Delegate nid', 'Reject national ID change'),
      ('Fake Delegate delete', 'Approve permanent deletion'),
      ('Fake Delegate delete', 'Reject delete request'),
    ];
    for (final (card, button) in cases) {
      await _tapOnCard(tester, card, button);
      expect(find.byType(AlertDialog), findsOneWidget, reason: '$card $button');
      _expectNoArabic(tester, '$card / $button dialog');
      await tester.tap(find.text('Cancel').last);
      await tester.pumpAndSettle();
    }
  });

  testWidgets(
    'English: a failed approve / reject shows English, no raw error',
    (tester) async {
      await _pump(
        tester,
        locale: const Locale('en'),
        role: UserRole.superAdmin,
      );
      _repo.approveResult = const Left(
        SubscriptionDecisionFailure(
          'فشل اعتماد طلب المندوب. حاول مرة أخرى.',
          SubscriptionDecisionReason.approveFailed,
        ),
      );
      await _tapOnCard(tester, 'Fake Delegate paid', 'Approve and activate');
      await tester.tap(find.text('Approve and activate').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Could not approve the delegate request. Try again.'),
        findsOneWidget,
      );
      _expectNoArabic(tester, 'approve failure');

      // A server text (Arabic) falls back to the English text.
      _repo.rejectResult = const Left(
        SubscriptionDecisionFailure(
          'الطلب اتراجع خلاص.',
          SubscriptionDecisionReason.serverMessage,
        ),
      );
      await _tapOnCard(tester, 'Fake Delegate paid', 'Reject request');
      await tester.enterText(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(TextField),
        ),
        'Bad photo',
      );
      await tester.tap(find.text('Confirm rejection'));
      await tester.pumpAndSettle();
      expect(
        find.text('Could not reject the request. Try again.'),
        findsOneWidget,
      );
      _expectNoArabic(tester, 'reject failure');
    },
  );

  testWidgets('Arabic: the texts stay as they were', (tester) async {
    await _pump(tester, locale: const Locale('ar'), role: UserRole.admin);
    expect(find.text('متابعة اعتمادات وطلبات المناديب'), findsOneWidget);
    expect(find.textContaining('قيد الانتظار'), findsWidgets);
    expect(
      find.text('البحث باسم المندوب، الشركة، أو الهاتف...'),
      findsOneWidget,
    );
    await _filter(tester, 'الكل');
    expect(find.textContaining('500 ج.م (6 أشهر) • مدفوع'), findsWidgets);
    expect(find.textContaining('(1 ش)'), findsOneWidget);
    expect(
      find.textContaining('طلب تجديد (2 مندوب) • بانتظار الدفع'),
      findsOneWidget,
    );
    expect(find.text('طلب حذف مقدم من المشرف بدون سبب إضافي'), findsWidgets);
    expect(
      find.text('طلب ربط بسلسلة إضافية: المنظمة الحالية ➔ Fake Org'),
      findsOneWidget,
    );
    expect(
      find.text('تم اعتماد وتفعيل المندوب بنجاح (Fake Reviewer)!'),
      findsOneWidget,
    );
    expect(find.text('تم رفض الطلب: Bad photo'), findsOneWidget);
    expect(
      find.text(
        'مدفوع — يحتاج مراجعة: يوجد مندوب نشط بنفس الرقم القومي من طلب آخر.',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Arabic super admin: dialog and server failure text as before', (
    tester,
  ) async {
    await _pump(tester, locale: const Locale('ar'), role: UserRole.superAdmin);
    expect(find.text('طلبات تسجيل واشتراك المناديب'), findsOneWidget);
    await _tapOnCard(tester, 'Fake Delegate paid', 'اعتماد وتفعيل');
    expect(
      find.text(
        'هل أنت متأكد من اعتماد المندوب "Fake Delegate paid" وتفعيل اشتراكه '
        'بقيمة 500 ج.م (6 أشهر، مدفوع) حتى نهاية دورة H1-2027؟\n\n'
        'طريقة الدفع: دفع إلكتروني (Paymob)',
      ),
      findsOneWidget,
    );
    _repo.approveResult = const Left(
      SubscriptionDecisionFailure(
        'الطلب اتراجع خلاص.',
        SubscriptionDecisionReason.serverMessage,
      ),
    );
    await tester.tap(find.text('اعتماد وتفعيل').last);
    await tester.pumpAndSettle();
    expect(find.text('الطلب اتراجع خلاص.'), findsOneWidget);
  });
}
