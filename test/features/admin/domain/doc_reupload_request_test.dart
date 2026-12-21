// TAS-534: the doc_reupload request type in the app.
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart'
    show UserRole;
import 'package:delegate_app/web/hr_system/delegate_subscription_requests_web.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('parses a doc_reupload request and names its documents', () {
    final r = DelegateSubscriptionRequest.fromMap({
      'requestType': 'doc_reupload',
      'status': 'pending',
      'fullName': 'مندوب',
      'docKeys': ['nationalityId', 'personalPhoto'],
    }, 'r1');
    expect(r.isDocReuploadRequest, isTrue);
    expect(r.isNationalIdUpdateRequest, isFalse);
    expect(r.docKeys, ['nationalityId', 'personalPhoto']);
    expect(r.docReuploadLabel, 'البطاقة والصورة الشخصية');
    expect(r.toMap()['docKeys'], ['nationalityId', 'personalPhoto']);
  });

  test('other requests have no document keys', () {
    final r = DelegateSubscriptionRequest.fromMap({
      'requestType': 'new_delegate',
    }, 'x');
    expect(r.isDocReuploadRequest, isFalse);
    expect(r.docKeys, isEmpty);
    expect(r.toMap().containsKey('docKeys'), isFalse);
  });

  test(
    'company and chain admin badges skip doc_reupload (user decision 2026-11-29)',
    () {
      expect(
        shownToScopedStaff({
          'requestType': 'doc_reupload',
          'status': 'pending',
        }),
        isFalse,
      );
      expect(
        shownToScopedStaff({
          'requestType': 'new_delegate',
          'status': 'pending',
        }),
        isTrue,
      );
      expect(
        shownToScopedStaff({'status': 'pending'}),
        isTrue,
        reason: 'other collections',
      );
    },
  );

  // TAS-534 review (1): the reviewer sees what they approve.
  group('doc_reupload images and approve', () {
    DelegateSubscriptionRequest req(Map<String, dynamic> extra) =>
        DelegateSubscriptionRequest.fromMap({
          'requestType': 'doc_reupload',
          'status': 'pending',
          'fullName': 'مندوب',
          'docKeys': ['nationalityId'],
          ...extra,
        }, 'r1');

    test('approvable only with an uploaded file on the request', () {
      expect(req({}).hasDocReuploadImages, isFalse);
      expect(req({}).docReuploadApprovable, isFalse);
      for (final f in [
        'nationalIdFrontUrl',
        'nationalIdBackUrl',
        'profileImageUrl',
        'receiptImageUrl',
      ]) {
        expect(
          req({f: 'https://x/y.jpg'}).docReuploadApprovable,
          isTrue,
          reason: f,
        );
      }
      expect(
        req({
          'nationalIdBackPath': 'delegates/u/id_back.jpg',
        }).docReuploadApprovable,
        isTrue,
      );
      expect(
        DelegateSubscriptionRequest.fromMap({
          'requestType': 'new_delegate',
          'status': 'pending',
        }, 'x').docReuploadApprovable,
        isTrue,
        reason: 'other request types are not gated',
      );
    });

    Future<void> pumpBar(WidgetTester tester, DelegateSubscriptionRequest r) {
      return tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body:
                decisionBarFor(
                  r,
                  role: UserRole.superAdmin,
                  deciding: false,
                  compact: false,
                  onApprove: () {},
                  onReject: () {},
                ) ??
                const SizedBox(),
          ),
        ),
      );
    }

    testWidgets('web decision bar hides approve without an image', (
      tester,
    ) async {
      await pumpBar(tester, req({}));
      expect(find.text('اعتماد'), findsNothing);
      expect(find.text('رفض'), findsOneWidget);
      expect(find.textContaining('مفيهوش صورة المستند'), findsOneWidget);
    });

    testWidgets('web decision bar shows approve with the ID card front', (
      tester,
    ) async {
      await pumpBar(tester, req({'nationalIdFrontUrl': 'https://x/f.jpg'}));
      expect(find.text('اعتماد'), findsOneWidget);
    });
  });
}
