import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-537: the stored capture time is the calibrated instant (UTC), not
/// Cairo wall time read as a local DateTime.
void main() {
  tearDown(() => SubscriptionCycleHelper.nowOverride = null);

  test('photoTakenAtNow is currentTime(), a UTC instant', () {
    final now = DateTime.utc(2026, 11, 29, 21, 50, 7);
    SubscriptionCycleHelper.nowOverride = () => now;
    final t = photoTakenAtNow();
    expect(t.isUtc, isTrue);
    expect(t.millisecondsSinceEpoch, now.millisecondsSinceEpoch);
    expect(t, SubscriptionCycleHelper.currentTime());
  });

  test('the stamp still reads Cairo wall time for the same instant', () {
    final now = DateTime.utc(2026, 11, 29, 21, 50); // 23:50 in Cairo (UTC+2)
    SubscriptionCycleHelper.nowOverride = () => now;
    final wall = SubscriptionCycleHelper.cairoTime(photoTakenAtNow());
    expect([wall.hour, wall.minute], [23, 50]);
    expect(wall.isUtc, isFalse);
  });
}
