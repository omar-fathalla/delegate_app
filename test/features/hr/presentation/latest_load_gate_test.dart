import 'dart:async';
import 'dart:io';

import 'package:delegate_app/features/hr/presentation/latest_load_gate.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-819: when the HR attendance tab's day changes (or it refreshes)
/// while a load is running, only the newest load writes the records, the
/// error, or the end of the spinner.
void main() {
  group('LatestLoadGate.run', () {
    late LatestLoadGate gate;
    late List<String> applied;
    late List<Object> errors;
    late bool mounted;

    setUp(() {
      gate = LatestLoadGate();
      applied = [];
      errors = [];
      mounted = true;
    });

    Future<bool> start(Completer<String> c, {List<bool>? staleSeen}) =>
        gate.run<String>(
          isMounted: () => mounted,
          load: (stale) async {
            final v = await c.future;
            staleSeen?.add(stale());
            return stale() ? null : v;
          },
          apply: applied.add,
          fail: errors.add,
        );

    test('older day finishing after the newer one is dropped', () async {
      final day1 = Completer<String>();
      final day2 = Completer<String>();
      final seen1 = <bool>[];
      final r1 = start(day1, staleSeen: seen1);
      final r2 = start(day2);
      day2.complete('day2');
      expect(await r2, isTrue);
      day1.complete('day1');
      expect(await r1, isFalse);
      expect(applied, ['day2'], reason: 'the screen keeps the newest day');
      expect(seen1, [true], reason: 'the old load stops at its next check');
    });

    test('older day finishing first does not end the newer load', () async {
      final day1 = Completer<String>();
      final day2 = Completer<String>();
      final r1 = start(day1);
      final r2 = start(day2);
      day1.complete('day1');
      expect(await r1, isFalse);
      expect(applied, isEmpty, reason: 'spinner stays: day2 still loading');
      day2.complete('day2');
      expect(await r2, isTrue);
      expect(applied, ['day2']);
    });

    test(
      'an older load that fails after a newer one writes no error',
      () async {
        final day1 = Completer<String>();
        final day2 = Completer<String>();
        final r1 = start(day1);
        final r2 = start(day2);
        day2.complete('day2');
        await r2;
        day1.completeError(StateError('network'));
        expect(await r1, isFalse);
        expect(errors, isEmpty);
        expect(applied, ['day2']);
      },
    );

    test('the newest load reports its own error', () async {
      final day1 = Completer<String>();
      final r1 = start(day1);
      day1.completeError(StateError('network'));
      expect(await r1, isFalse);
      expect(errors, hasLength(1));
    });

    test('three quick changes: only the last one is shown', () async {
      final days = List.generate(3, (_) => Completer<String>());
      final runs = [for (final d in days) start(d)];
      days[2].complete('d3');
      days[0].complete('d1');
      days[1].complete('d2');
      await Future.wait(runs);
      expect(applied, ['d3']);
    });

    test('a reload (begin) makes a running load stale', () async {
      final day1 = Completer<String>();
      final r1 = start(day1);
      gate.begin(); // _loadInitialData before its own reads
      day1.completeError(StateError('network'));
      expect(await r1, isFalse);
      expect(errors, isEmpty);
      expect(applied, isEmpty);
    });

    test('an error thrown by apply is not reported as a load error', () async {
      final day1 = Completer<String>()..complete('day1');
      final run = gate.run<String>(
        isMounted: () => true,
        load: (_) => day1.future,
        apply: (_) => throw StateError('ui'),
        fail: errors.add,
      );
      await expectLater(run, throwsStateError);
      expect(errors, isEmpty);
    });

    test('nothing is written after the tab is gone', () async {
      final day1 = Completer<String>();
      final r1 = start(day1);
      mounted = false;
      day1.complete('day1');
      expect(await r1, isFalse);
      expect(applied, isEmpty);
    });
  });

  // TAS-819: the tab's day load uses the day fixed at its start and stops
  // after each read once a newer load began (the reads go straight to
  // Firestore, so this is checked on the source).
  test(
    'the attendance tab day load reads a fixed day and checks after each await',
    () {
      final src = File(
        'lib/features/hr/presentation/pages/tabs/hr_attendance_tab.dart',
      ).readAsStringSync();
      final start = src.indexOf('Future<_HrDayLoad?> _loadDay(');
      final end = src.indexOf(
        'return (records: list, branchNames: branchNames);',
      );
      expect(start, greaterThan(0));
      expect(end, greaterThan(start));
      final body = src.substring(start, end);
      expect(
        body.contains('_selectedDate'),
        isFalse,
        reason: 'use the day fixed when the load started',
      );
      final awaits = RegExp(r'\bawait\b').allMatches(body).length;
      final checks = 'if (stale()) return null;'.allMatches(body).length;
      expect(awaits, greaterThan(0));
      expect(
        checks,
        greaterThanOrEqualTo(awaits),
        reason: 'a stale check after every read',
      );
      expect(src.contains('_dayLoads.run<_HrDayLoad>('), isTrue);
      // A reload makes a running day load stale before its own reads.
      final reload = src.indexOf('Future<void> _loadInitialData() async {');
      expect(src.indexOf('_dayLoads.begin();', reload), greaterThan(reload));
      expect(
        src.indexOf('_dayLoads.begin();', reload),
        lessThan(src.indexOf('BranchesSessionCache.load(', reload)),
      );
    },
  );
}
