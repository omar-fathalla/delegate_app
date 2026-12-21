import 'package:delegate_app/core/services/clock/boot_clock.dart';
import 'package:delegate_app/core/services/trusted_time_service.dart';
import 'package:delegate_app/core/utils/subscription_cycle_helper.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';

class _NoBootClock implements BootClock {
  @override
  int? elapsedMs() => null;
}

/// TAS-537: the stored capture time is the calibrated instant (UTC), not
/// Cairo wall time read as a local DateTime. TAS-556: with whether it is
/// trusted, from the same reading.
void main() {
  tearDown(() => SubscriptionCycleHelper.nowOverride = null);

  test('without the time service: currentTime(), UTC, not trusted', () {
    expect(GetIt.I.isRegistered<TrustedTimeService>(), isFalse);
    final now = DateTime.utc(2026, 11, 29, 21, 50, 7);
    SubscriptionCycleHelper.nowOverride = () => now;
    final t = photoTakenAtNow();
    expect(t.at.isUtc, isTrue);
    expect(t.at.millisecondsSinceEpoch, now.millisecondsSinceEpoch);
    expect(t.trusted, isFalse);
  });

  test('with the time service: its nowWithTrust() reading', () {
    final service = TrustedTimeService(
      bootClock: _NoBootClock(),
      autoSync: false,
    );
    GetIt.I.registerSingleton<TrustedTimeService>(service);
    addTearDown(() {
      GetIt.I.unregister<TrustedTimeService>();
      service.dispose();
    });
    // Never synced, no anchor store: the phone's clock, not trusted.
    final t = photoTakenAtNow();
    expect(t.trusted, isFalse);
    expect(t.at.isUtc, isTrue);
    expect(
      t.at.difference(DateTime.now()).inSeconds.abs(),
      lessThanOrEqualTo(2),
    );
  });

  test('the stamp still reads Cairo wall time for the same instant', () {
    final now = DateTime.utc(2026, 11, 29, 21, 50); // 23:50 in Cairo (UTC+2)
    SubscriptionCycleHelper.nowOverride = () => now;
    final wall = SubscriptionCycleHelper.cairoTime(photoTakenAtNow().at);
    expect([wall.hour, wall.minute], [23, 50]);
    expect(wall.isUtc, isFalse);
  });
}
