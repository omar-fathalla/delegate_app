// TAS-534: the doc_reupload request type in the app.
import 'package:delegate_app/features/admin/domain/entities/delegate_subscription_request.dart';
import 'package:flutter_test/flutter_test.dart';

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
    final r = DelegateSubscriptionRequest.fromMap({'requestType': 'new_delegate'}, 'x');
    expect(r.isDocReuploadRequest, isFalse);
    expect(r.docKeys, isEmpty);
    expect(r.toMap().containsKey('docKeys'), isFalse);
  });

  test('company and chain admin badges skip doc_reupload (user decision 2026-11-29)', () {
    expect(shownToScopedStaff({'requestType': 'doc_reupload', 'status': 'pending'}), isFalse);
    expect(shownToScopedStaff({'requestType': 'new_delegate', 'status': 'pending'}), isTrue);
    expect(shownToScopedStaff({'status': 'pending'}), isTrue, reason: 'other collections');
  });
}
