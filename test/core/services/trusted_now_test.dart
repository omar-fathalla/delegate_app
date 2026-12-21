// TAS-556: a permission photo's time and whether it is trusted, from one
// reading (TrustedTimeService.nowWithTrust). `now` is not changed.
import 'package:delegate_app/core/services/clock/boot_clock.dart';
import 'package:delegate_app/core/services/trusted_time_anchor.dart';
import 'package:delegate_app/core/services/trusted_time_service.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Clock implements BootClock {
  _Clock(this.ms, {this.step = 0});
  int? ms;

  /// Added after every read (to tell reads apart).
  final int step;
  int reads = 0;

  @override
  int? elapsedMs() {
    reads++;
    final v = ms;
    if (v != null && step != 0) ms = v + step;
    return v;
  }
}

const hour = 3600 * 1000;
const minute = 60 * 1000;

void main() {
  final server = DateTime.utc(2026, 12, 10, 8).millisecondsSinceEpoch;

  group('decideTrustedNow', () {
    OfflineTimeCapture? noOffline() =>
        fail('the saved anchor must not be read when synced in this run');

    test('synced, boot clock: time from the boot clock, not the stopwatch', () {
      // The phone slept 2 h: the boot clock counted it, the stopwatch not.
      final t = decideTrustedNow(
        syncedThisRun: true,
        baseServerMs: server,
        bootAtSyncMs: 5 * hour,
        bootNowMs: 7 * hour,
        stopwatchMs: 1 * minute,
        wallNowMs: server + 2 * hour,
        offline: noOffline,
      );
      expect(t.trusted, isTrue);
      expect(t.at.millisecondsSinceEpoch, server + 2 * hour);
      expect(t.at.isUtc, isTrue);
    });

    test(
      'synced, phone clock moved by more than 10 minutes: still trusted',
      () {
        final t = decideTrustedNow(
          syncedThisRun: true,
          baseServerMs: server,
          bootAtSyncMs: 5 * hour,
          bootNowMs: 5 * hour + 3 * minute,
          stopwatchMs: 3 * minute,
          wallNowMs: server - 5 * hour, // user set the clock back 5 h
          offline: noOffline,
        );
        expect(t.trusted, isTrue);
        expect(t.at.millisecondsSinceEpoch, server + 3 * minute);
      },
    );

    test('synced, no boot clock (web, tests): stopwatch, trusted', () {
      final t = decideTrustedNow(
        syncedThisRun: true,
        baseServerMs: server,
        bootAtSyncMs: null,
        bootNowMs: null,
        stopwatchMs: 4 * minute,
        wallNowMs: 0,
        offline: noOffline,
      );
      expect(t.trusted, isTrue);
      expect(t.at.millisecondsSinceEpoch, server + 4 * minute);
      expect(t.at.isUtc, isTrue);
    });

    final anchor = TrustedTimeAnchor(
      serverMs: server,
      bootMs: 5 * hour,
      wallMs: server,
    );

    TrustedNow offline({
      required int bootNow,
      required int wallNow,
      TrustedTimeAnchor? a,
    }) => decideTrustedNow(
      syncedThisRun: false,
      baseServerMs: 0,
      bootAtSyncMs: null,
      bootNowMs: null,
      stopwatchMs: 0,
      wallNowMs: wallNow,
      offline: () => decideOfflineCapture(
        anchor: a,
        bootNowMs: bootNow,
        wallNowMs: wallNow,
      ),
    );

    test('not synced, trusted anchor: anchor time, trusted', () {
      final t = offline(
        a: anchor,
        bootNow: 6 * hour,
        wallNow: server + 1 * hour + 10,
      );
      expect(t.trusted, isTrue);
      expect(t.at.millisecondsSinceEpoch, server + 1 * hour);
      expect(t.at.isUtc, isTrue);
    });

    test('not synced, rebooted since the anchor: phone clock, not trusted', () {
      final wall = server + 1 * hour;
      final t = offline(a: anchor, bootNow: 2 * minute, wallNow: wall);
      expect(t.trusted, isFalse);
      expect(t.at.millisecondsSinceEpoch, wall);
      expect(t.at.isUtc, isTrue);
    });

    test('not synced, no anchor: phone clock, not trusted', () {
      final t = offline(bootNow: 6 * hour, wallNow: server + 7);
      expect(t.trusted, isFalse);
      expect(t.at.millisecondsSinceEpoch, server + 7);
    });

    test('not synced, no anchor store: phone clock, not trusted', () {
      final t = decideTrustedNow(
        syncedThisRun: false,
        baseServerMs: 0,
        bootAtSyncMs: null,
        bootNowMs: null,
        stopwatchMs: 0,
        wallNowMs: server + 9,
        offline: () => null,
      );
      expect(t.trusted, isFalse);
      expect(t.at.millisecondsSinceEpoch, server + 9);
      expect(t.at.isUtc, isTrue);
    });

    test('TrustedNow.at is always UTC', () {
      final local = DateTime.fromMillisecondsSinceEpoch(server);
      final t = TrustedNow(at: local, trusted: true);
      expect(t.at.isUtc, isTrue);
      expect(t.at.millisecondsSinceEpoch, server);
    });
  });

  group('TrustedTimeService', () {
    late SharedPreferences prefs;
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      prefs = await SharedPreferences.getInstance();
    });

    test('never synced, no anchor: not trusted, now unchanged', () {
      final s = TrustedTimeService(
        anchorStore: TrustedTimeAnchorStore(prefs),
        bootClock: _Clock(5 * hour),
        autoSync: false,
      );
      addTearDown(s.dispose);
      final t = s.nowWithTrust();
      expect(t.trusted, isFalse);
      expect(t.at.isUtc, isTrue);
      expect(
        t.at.difference(DateTime.now()).inSeconds.abs(),
        lessThanOrEqualTo(2),
      );
      expect(
        s.now.difference(DateTime.now()).inSeconds.abs(),
        lessThanOrEqualTo(2),
      );
    });

    test('synced, then the phone sleeps 2 h: nowWithTrust and now count it '
        '(TAS-1042)', () async {
      final clock = _Clock(5 * hour);
      final s = TrustedTimeService(
        firestore: FakeFirebaseFirestore(),
        anchorStore: TrustedTimeAnchorStore(prefs),
        bootClock: clock,
        autoSync: false,
      );
      addTearDown(s.dispose);
      await s.syncServerTime();
      expect(s.isSynced, isTrue);
      final pair = s.syncPairForTest;
      expect(pair.bootAtSyncMs, 5 * hour);

      clock.ms = 7 * hour; // 2 h of deep sleep
      final t = s.nowWithTrust();
      expect(t.trusted, isTrue);
      expect(t.at.isUtc, isTrue);
      expect(t.at.millisecondsSinceEpoch, pair.baseServerMs + 2 * hour);

      // TAS-1042: `now` counts the sleep too, and stays local time.
      final now = s.now;
      expect(now.isUtc, isFalse);
      expect(now.millisecondsSinceEpoch, pair.baseServerMs + 2 * hour);
    });

    test('TAS-1042: no boot clock or a reboot: now falls back to the '
        'stopwatch', () async {
      final clock = _Clock(5 * hour);
      final s = TrustedTimeService(
        firestore: FakeFirebaseFirestore(),
        anchorStore: TrustedTimeAnchorStore(prefs),
        bootClock: clock,
        autoSync: false,
      );
      addTearDown(s.dispose);
      await s.syncServerTime();
      final pair = s.syncPairForTest;
      clock.ms = 1 * hour; // rebooted: the boot clock went back
      final now = s.now.millisecondsSinceEpoch;
      expect((now - pair.baseServerMs).abs(), lessThan(2000));
    });

    test('a sync stores one probe\'s server time and boot clock together, '
        'in memory and in the saved anchor', () async {
      // Each read of the boot clock gives a new value, so a second read
      // (another moment) would not match.
      final clock = _Clock(5 * hour, step: 1000);
      final store = TrustedTimeAnchorStore(prefs);
      final s = TrustedTimeService(
        firestore: FakeFirebaseFirestore(),
        anchorStore: store,
        bootClock: clock,
        autoSync: false,
      );
      addTearDown(s.dispose);

      // Two syncs at the same time (app start + resume).
      await Future.wait([s.syncServerTime(), s.syncServerTime()]);

      expect(clock.reads, 2, reason: 'one boot clock read per probe');
      final pair = s.syncPairForTest;
      final saved = store.read()!;
      expect(saved.bootMs, pair.bootAtSyncMs);
      expect(saved.serverMs, pair.baseServerMs);
      expect([5 * hour, 5 * hour + 1000], contains(pair.bootAtSyncMs));
    });
  });
}
