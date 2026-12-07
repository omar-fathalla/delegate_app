import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/tracking/data/models/delegate_tracking_session_model.dart';
import 'package:delegate_app/features/tracking/data/services/delegate_tracking_service.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-732: an organization admin pauses / resumes tracking; the audit log
// carries the caller's scope; a missing isTrackingEnabled reads as on (as
// the delegate's engine reads it).
void main() {
  group('isTrackingEnabled default', () {
    DelegateTrackingSessionModel parse(Map<String, dynamic> extra) =>
        DelegateTrackingSessionModel.fromJson(
            {'delegateName': 'fake', ...extra}, 'seed-fake-tas732-d1');

    test('missing or null reads as on', () {
      expect(parse({}).isTrackingEnabled, isTrue);
      expect(parse({'isTrackingEnabled': null}).isTrackingEnabled, isTrue);
    });

    test('explicit values are kept', () {
      expect(parse({'isTrackingEnabled': true}).isTrackingEnabled, isTrue);
      expect(parse({'isTrackingEnabled': false}).isTrackingEnabled, isFalse);
    });
  });

  group('trackingAuditScope', () {
    test('company staff log with company and organization', () {
      expect(trackingAuditScope('co-1', 'org-1'),
          {'companyUID': 'co-1', 'organizationUID': 'org-1'});
    });

    test('an organization admin logs with its organization only', () {
      expect(trackingAuditScope('', 'org-1'), {'organizationUID': 'org-1'});
    });

    test('a super admin logs without a scope', () {
      expect(trackingAuditScope('', ' '), isEmpty);
    });
  });

  group('isTrackingPermissionDenied', () {
    test('only the rules refusal', () {
      expect(
          isTrackingPermissionDenied(FirebaseException(
              plugin: 'cloud_firestore', code: 'permission-denied')),
          isTrue);
      expect(
          isTrackingPermissionDenied(
              FirebaseException(plugin: 'cloud_firestore', code: 'unavailable')),
          isFalse);
      expect(isTrackingPermissionDenied(Exception('x')), isFalse);
    });
  });
}
