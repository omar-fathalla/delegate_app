import 'package:delegate_app/features/marketing/domain/supervisor_contact_resolver.dart';
import 'package:flutter_test/flutter_test.dart';

// TAS-612 review 3: name, phone and role are merged and cached as one pair,
// so the second tap never shows the supervisor's name with another admin's
// number. Same calls as _contactSupervisor in branch_home_screen.dart.
SupervisorContactView tap(
  Map<String, dynamic> record, {
  Map<String, dynamic>? delegateData,
  SupervisorContact? resolved,
}) {
  var view = supervisorContactForRecord(record, delegateData: delegateData);
  if (!view.hasPhone) {
    view = supervisorContactForRecord(
      record,
      delegateData: delegateData,
      resolved: resolved,
    );
    cacheSupervisorContact(record, view);
  }
  return view;
}

void main() {
  const otherAdmin = SupervisorContact(phone: '01000000099');

  test('another admin without a name: no supervisor name on both taps', () {
    final record = <String, dynamic>{kSupervisorNameKey: 'المشرف الأصلي'};
    final delegateData = {'supervisorName': 'المشرف الأصلي'};

    final first = tap(record, delegateData: delegateData, resolved: otherAdmin);
    expect(first.phone, '01000000099');
    expect(first.name, isNull);
    expect(first.isOwnSupervisor, isFalse);

    // Second tap: the cache answers, the resolver is not needed.
    final second = tap(record, delegateData: delegateData);
    expect(second.phone, '01000000099');
    expect(second.name, isNull, reason: 'not delegateData\'s supervisorName');
    expect(second.isOwnSupervisor, isFalse);
  });

  test('another admin with a name: that name on both taps', () {
    final record = <String, dynamic>{kSupervisorNameKey: 'المشرف الأصلي'};
    const admin = SupervisorContact(phone: '01000000099', name: 'أدمن');
    expect(tap(record, resolved: admin).name, 'أدمن');
    final second = tap(record);
    expect(second.name, 'أدمن');
    expect(second.isOwnSupervisor, isFalse);
  });

  test('the supervisor\'s own admins doc: record name kept, own role', () {
    final record = <String, dynamic>{kSupervisorNameKey: 'المشرف الأصلي'};
    const own = SupervisorContact(
      phone: '01000000005',
      name: 'من admins',
      isSupervisor: true,
    );
    final first = tap(record, resolved: own);
    expect(first.name, 'المشرف الأصلي');
    expect(first.isOwnSupervisor, isTrue);
    final second = tap(record);
    expect(second.phone, '01000000005');
    expect(second.name, 'المشرف الأصلي');
    expect(second.isOwnSupervisor, isTrue);
  });

  test('supervisorPhone on the delegate: own supervisor, no lookup', () {
    final view = tap(
      <String, dynamic>{},
      delegateData: {
        'supervisorPhone': '01000000005',
        'supervisorName': 'المشرف',
      },
    );
    expect(view.phone, '01000000005');
    expect(view.name, 'المشرف');
    expect(view.isOwnSupervisor, isTrue);
  });

  test('nothing found: no phone, nothing cached', () {
    final record = <String, dynamic>{};
    final view = tap(record, resolved: const SupervisorContact());
    expect(view.hasPhone, isFalse);
    expect(record.containsKey(kSupervisorIsOwnKey), isFalse);
  });
}
