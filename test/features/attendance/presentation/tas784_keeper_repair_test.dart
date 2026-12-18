import 'package:delegate_app/features/attendance/domain/entities/attendance.dart';
import 'package:delegate_app/features/attendance/presentation/shift_tracking_keeper.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeTracking implements KeptTracking {
  @override
  bool isTracking = false;
  @override
  int session = 0;

  @override
  bool isStaleAt(DateTime now) => false;

  @override
  Future<void> start({
    required String delegateId,
    DateTime? shiftCheckInTime,
  }) async {
    session++;
    isTracking = true;
  }

  @override
  Future<void> restart({
    required String delegateId,
    DateTime? shiftCheckInTime,
  }) async {}

  @override
  void stop() {
    session++;
    isTracking = false;
  }
}

/// TAS-784: the keeper moves a tracking doc left on the last shift to the
/// open one, then hands the engine the server's check-in time.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final checkIn = DateTime.now().subtract(const Duration(hours: 1));
  final serverTime = checkIn.subtract(const Duration(minutes: 10));
  final open = Attendance(
    id: 'a1',
    userId: 'd1',
    organizationId: 'o1',
    checkInTime: checkIn,
  );

  late _FakeTracking tracking;
  late List<String> repaired;
  late List<DateTime> adopted;
  setUp(() {
    tracking = _FakeTracking();
    repaired = [];
    adopted = [];
  });

  ShiftTrackingKeeper keeper({
    Attendance? shift,
    bool queued = false,
    Future<DateTime?> Function(Attendance)? repair,
  }) => ShiftTrackingKeeper(
    delegateId: 'd1',
    loadOpenShift: () async => shift,
    tracking: tracking,
    locationAllowed: () async => true,
    checkInQueued: (_) => queued,
    repairTrackingDoc:
        repair ??
        (a) async {
          repaired.add(a.id);
          return serverTime;
        },
    adoptCheckInTime: (_, t) => adopted.add(t),
  );

  test('an open shift: the doc is repaired after the start and the engine '
      "takes the server's time", () async {
    await keeper(shift: open).check();
    expect(tracking.isTracking, isTrue);
    expect(repaired, ['a1']);
    expect(adopted, [serverTime]);
  });

  test('a check-in still queued: no repair, no adopt', () async {
    await keeper(shift: open, queued: true).check();
    expect(repaired, isEmpty);
    expect(adopted, isEmpty);
  });

  test('nothing repaired or checked (null): no adopt', () async {
    await keeper(shift: open, repair: (_) async => null).check();
    expect(adopted, isEmpty);
  });

  test('a failing repair changes nothing and does not throw', () async {
    await keeper(
      shift: open,
      repair: (_) async => throw StateError('offline'),
    ).check();
    expect(tracking.isTracking, isTrue);
    expect(adopted, isEmpty);
  });

  test('no open shift: no repair', () async {
    await keeper().check();
    expect(repaired, isEmpty);
  });

  test('the engine stopped while the repair ran: no adopt', () async {
    tracking.isTracking = true;
    await keeper(
      shift: open,
      repair: (_) async {
        tracking.stop();
        return serverTime;
      },
    ).check();
    expect(adopted, isEmpty);
  });
}
