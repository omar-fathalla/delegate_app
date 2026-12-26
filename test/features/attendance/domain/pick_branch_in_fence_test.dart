import 'dart:io';

import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/domain/branch_auto_locator.dart';
import 'package:flutter_test/flutter_test.dart';

/// 1 degree of latitude = 1000 m in these tests (flat fake distance).
double _flat(double lat1, double lng1, double lat2, double lng2) =>
    ((lat1 - lat2) * 1000).abs();

Branch _b(String id, double lat, {double radius = 300}) => Branch(
  id: id,
  branchName: 'فرع $id',
  latitude: lat,
  longitude: 0.001,
  geofenceRadius: radius,
  organizationUID: 'gomla',
);

BranchFenceResult _pick(
  List<Branch> branches, {
  double lat = 0,
  double accuracy = 10,
  String? activeId,
}) => pickBranchInFence(
  latitude: lat,
  longitude: 0.001,
  branches: branches,
  accuracy: accuracy,
  isActiveBranch: activeId == null ? null : (b) => b.id == activeId,
  distance: _flat,
);

void main() {
  group('BranchFenceResult.displayDistance (TAS-982)', () {
    test('session on A (44 m), B nearer (6 m): card shows 44 m', () {
      // A at 0.044, B at -0.006: both inside, B is the nearest.
      final r = _pick([_b('A', 0.044), _b('B', -0.006)], activeId: 'A');
      expect(r.best!.branch.id, 'A');
      expect(r.displayDistance(6), closeTo(44, 0.001));
    });

    test('ambiguous keeps the nearest distance', () {
      final r = _pick([_b('A', 0.044), _b('B', -0.006)]);
      expect(r.outcome, BranchFenceOutcome.ambiguous);
      expect(r.displayDistance(6), closeTo(6, 0.001));
    });

    test('outside every branch falls back to the nearest distance', () {
      final r = _pick([_b('far', 5)]);
      expect(r.outcome, BranchFenceOutcome.none);
      expect(r.displayDistance(5000), 5000);
      expect(r.displayDistance(null), isNull);
    });
  });

  group('pickBranchInFence (TAS-734)', () {
    test('two overlapping branches, farther one listed last: nearest wins', () {
      // Old screen loop kept the LAST branch inside the fence ("far").
      final r = _pick([_b('near', 0.05), _b('far', 0.30)]);
      expect(r.outcome, BranchFenceOutcome.picked);
      expect(r.best!.branch.id, 'near');
      expect(r.best!.distance, closeTo(50, 0.001));
      expect(r.candidates.map((c) => c.branch.id), ['near', 'far']);
    });

    test('list order does not matter', () {
      final r = _pick([_b('far', 0.30), _b('near', 0.05)]);
      expect(r.best!.branch.id, 'near');
    });

    test('open session on the farther branch inside the fence wins', () {
      final r = _pick([_b('near', 0.05), _b('far', 0.30)], activeId: 'far');
      expect(r.outcome, BranchFenceOutcome.picked);
      expect(r.best!.branch.id, 'far');
    });

    test('open session on a branch outside the fence is ignored', () {
      final r = _pick([_b('near', 0.05), _b('gone', 5)], activeId: 'gone');
      expect(r.best!.branch.id, 'near');
    });

    test('gap below 100 m between the nearest two: ambiguous', () {
      // 51 m apart, like Fathalla Panorama / Gomla Salah Salem.
      final r = _pick([_b('a', 0.10), _b('b', 0.151)]);
      expect(r.outcome, BranchFenceOutcome.ambiguous);
      expect(r.best!.branch.id, 'a');
      expect(r.candidates.length, 2);
      expect(r.isInside, isTrue);
    });

    test('gap above 100 m but below a poor GPS accuracy: ambiguous', () {
      final near = _b('a', 0.05);
      final far = _b('b', 0.20); // 150 m apart
      expect(_pick([near, far]).outcome, BranchFenceOutcome.picked);
      expect(
        _pick([near, far], accuracy: 200).outcome,
        BranchFenceOutcome.ambiguous,
      );
    });

    test('open session inside the fence is never ambiguous', () {
      final r = _pick([_b('a', 0.10), _b('b', 0.151)], activeId: 'b');
      expect(r.outcome, BranchFenceOutcome.picked);
      expect(r.best!.branch.id, 'b');
    });

    test('single branch inside the fence: picked', () {
      final r = _pick([_b('a', 0.10), _b('b', 2)]);
      expect(r.outcome, BranchFenceOutcome.picked);
      expect(r.candidates.length, 1);
    });

    test('distance tie: the earlier branch in the list wins', () {
      final many = [for (var i = 0; i < 40; i++) _b('t$i', 0.10)];
      final r = _pick(many);
      expect(r.best!.branch.id, 't0');
      expect(r.candidates.map((c) => c.branch.id).toList(), [
        for (var i = 0; i < 40; i++) 't$i',
      ]);
    });

    test('outside every branch: none', () {
      final r = _pick([_b('a', 1), _b('b', 2)]);
      expect(r.outcome, BranchFenceOutcome.none);
      expect(r.best, isNull);
      expect(r.isInside, isFalse);
    });

    test('branches without coordinates are skipped', () {
      final noCoords = Branch(
        id: 'zero',
        branchName: 'x',
        latitude: 0,
        longitude: 0,
        geofenceRadius: 300,
        organizationUID: 'gomla',
      );
      final r = _pick([noCoords, _b('a', 0.10)]);
      expect(r.candidates.map((c) => c.branch.id), ['a']);
    });
  });

  test('attendance screen picks the branch through pickBranchInFence', () {
    // Guards against the old "last branch inside the fence wins" loop.
    final src = File(
      'lib/features/attendance/presentation/pages/attendance_screen.dart',
    ).readAsStringSync();
    expect(src, contains('pickBranchInFence('));
    expect(src, isNot(contains('matched = branch;')));
    expect(src, contains('BranchFenceOutcome.ambiguous'));
    // A session left open from an earlier day never pulls today's pick.
    expect(src, contains('activeToday'));
  });
}
