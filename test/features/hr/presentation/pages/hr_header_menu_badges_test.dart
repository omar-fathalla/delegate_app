import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-1087: in the HR phone header menu (360dp, font 200%) the pending
/// counts of «Leave and excuse requests» and «Device unlink and link
/// requests» sat on the row's icon and covered the label. The rows now pass
/// the count as a trailing Badge at the end of the row.
void main() {
  test('HR header menu shows pending counts at the row end', () {
    final src = File(
      'lib/features/hr/presentation/pages/hr_main_screen.dart',
    ).readAsStringSync();
    final leaves = src.substring(
      src.indexOf("value: 'leaves_and_excuses',"),
      src.indexOf("value: 'monthly_payroll'"),
    );
    expect(leaves, isNot(contains('icon: _buildLeaveRequestsBadge(')));
    expect(leaves, contains('trailing: _buildPendingCountBadge('));
    final devices = src.substring(
      src.indexOf("value: 'device_unbind_requests',"),
      src.indexOf("value: 'anti_fraud'"),
    );
    expect(devices, isNot(contains('icon: _buildDeviceRequestsBadge(')));
    expect(devices, contains('trailing: _buildPendingCountBadge('));
  });
}
