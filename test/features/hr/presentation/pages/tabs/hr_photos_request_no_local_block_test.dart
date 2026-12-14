import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// TAS-932: the HR photos tab had the same check as the supervisor screen:
/// a pending or active request in the loaded (one-chain, not live) list
/// refused a new request without asking the server. The callable decides
/// now; an already-exists answer shows the message and reloads.
void main() {
  test('the HR tab opens the request sheet without a local block', () {
    final src = File(
      'lib/features/hr/presentation/pages/tabs/hr_photos_tab.dart',
    ).readAsStringSync();
    final start = src.indexOf('void _showCreateRequestSheet(');
    expect(start, isNot(-1));
    final body = src.substring(
      start,
      src.indexOf('showModalBottomSheet', start),
    );
    expect(body, isNot(contains('hasActiveOrPending')));
    expect(body, isNot(contains('hrTabsPhotoPermissionExists')));
    // The already-exists answer still reloads the list.
    expect(src, contains('if (state.alreadyExists) _refreshData();'));
  });
}
