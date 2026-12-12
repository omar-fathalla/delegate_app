// TAS-534 review (Grok on ccd3c114): the mobile request card shows the files
// a doc_reupload request carries (each only when present), and hides approve
// when it carries none.
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/admin/presentation/pages/delegate_subscription_requests_page.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import '../../../support/promo_screenshot_harness.dart';

DelegateSubscriptionRequest _req(Map<String, dynamic> files) =>
    DelegateSubscriptionRequest.fromMap({
      'requestType': 'doc_reupload',
      'actionType': 'doc_reupload',
      'status': 'pending',
      'paymentStatus': 'not_required',
      'paymentMethod': 'not_required',
      'supervisorUid': 's1',
      'supervisorName': 'مشرف',
      'companyUID': 'c1',
      'companyName': 'شركة التجربة',
      'organizationUID': 'o1',
      'organizationName': 'لولو',
      'existingDelegateUid': 'd1',
      'fullName': 'أحمد محمود',
      'docKeys': ['paymentReceipt'],
      'fee': 0,
      'remainingMonths': 0,
      'createdAt': '2026-11-30T09:00:00.000Z',
      ...files,
    }, 'r1');

Delegate _admin() => Delegate(
      uid: 'sa1',
      firstName: 'سوبر',
      middleName: '',
      lastName: '',
      fullName: 'سوبر أدمن',
      nationalityID: '',
      motherName: '',
      city: '',
      phoneNumber: '01000000000',
      gender: DelegateGender.male,
      position: DelegatePosition.supervisor,
      birthDate: DateTime(1990),
      organizationUID: '',
      organizationName: '',
      companyUID: '',
      companyName: '',
      status: DelegateStatus.active,
      delegatePublicId: '',
      allReceiptCodes: const [],
      createdAt: DateTime(2026),
      createdBy: '',
      hasPendingUpdate: false,
      isDeductedFromCompany: false,
      isPrinted: false,
      isProfileComplete: true,
      numberOfDocuments: 0,
      paymentAmount: 0,
      version: 1,
      documents: const [],
      role: UserRole.superAdmin,
    );

Future<void> _pump(WidgetTester tester, DelegateSubscriptionRequest r) async {
  final theme = await promoTestTheme();
  await tester.pumpWidget(
    promoTestApp(
      theme: theme,
      child: SizedBox(
        width: 360,
        child: SingleChildScrollView(
          child: SubscriptionRequestListCard(
            request: r,
            currentAdmin: _admin(),
            onApprove: () {},
            onReject: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

/// TAS-838: stable key ids (front / back / photo / receipt), not the label.
Finder _doc(String id) => find.byKey(ValueKey('doc_reupload_$id'));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(loadPromoTestFonts);
  setUp(SubscriptionCycleHelper.resetConfigForTest);
  tearDown(SubscriptionCycleHelper.resetConfigForTest);

  testWidgets('receipt only: the receipt button shows, no empty ID buttons, approve shows',
      (tester) async {
    await _pump(tester, _req({'receiptImageUrl': 'https://cdn.example/r.jpg'}));
    expect(tester.takeException(), isNull);
    expect(_doc('receipt'), findsOneWidget);
    expect(_doc('front'), findsNothing);
    expect(_doc('back'), findsNothing);
    expect(find.byTooltip('وجه البطاقة'), findsNothing);
    expect(find.text('اعتماد المستندات'), findsOneWidget);
  });

  testWidgets('photo only: no ID card buttons', (tester) async {
    await _pump(tester, _req({
      'docKeys': ['personalPhoto'],
      'profileImageUrl': 'https://cdn.example/p.jpg',
    }));
    expect(tester.takeException(), isNull);
    expect(_doc('photo'), findsOneWidget);
    expect(find.byTooltip('وجه البطاقة'), findsNothing);
    expect(find.byTooltip('ظهر البطاقة'), findsNothing);
    expect(_doc('receipt'), findsNothing);
  });

  testWidgets('ID front and back both show', (tester) async {
    await _pump(tester, _req({
      'docKeys': ['nationalityId'],
      'nationalIdFrontUrl': 'https://cdn.example/f.jpg',
      'nationalIdBackUrl': 'https://cdn.example/b.jpg',
    }));
    expect(_doc('front'), findsOneWidget);
    expect(_doc('back'), findsOneWidget);
  });

  testWidgets('no files: approve is hidden, reject stays', (tester) async {
    await _pump(tester, _req({}));
    expect(tester.takeException(), isNull);
    expect(find.text('اعتماد المستندات'), findsNothing);
    expect(find.text('رفض المستندات'), findsOneWidget);
  });
}
