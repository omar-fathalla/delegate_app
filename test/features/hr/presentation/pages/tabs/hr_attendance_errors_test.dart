import 'dart:io';

import 'package:delegate_app/features/hr/presentation/pages/tabs/hr_attendance_tab.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-830: a failed day load left its error on screen after another day
/// loaded fine; only «إعادة المحاولة» cleared it.
void main() {
  group('HrAttendanceErrors', () {
    test('a failed day, then another day that loads: no error', () {
      final e = HrAttendanceErrors();
      e.dayLoadStarted();
      e.dayError = 'تعذّر تحديث السجل';
      expect(e.text, 'تعذّر تحديث السجل');

      e.dayLoadStarted(); // the person picks another day
      expect(e.text, isNull);
      e.dayLoaded();
      expect(e.text, isNull);
    });

    test('a day that loads keeps the delegates error', () {
      final e = HrAttendanceErrors()..delegatesError = 'فشل تحميل المناديب';
      e.dayLoadStarted();
      e.dayLoaded();
      expect(e.text, 'فشل تحميل المناديب');
    });

    test('the delegates error wins over a day error', () {
      final e = HrAttendanceErrors()
        ..delegatesError = 'مناديب'
        ..dayError = 'يوم';
      expect(e.text, 'مناديب');
    });

    test('reload clears both', () {
      final e = HrAttendanceErrors()
        ..delegatesError = 'مناديب'
        ..dayError = 'يوم';
      e.reload();
      expect(e.text, isNull);
    });
  });

  test('the tab wires the day load to the day error only', () {
    // The tab reads Firebase directly; this guards the wiring around
    // HrAttendanceErrors (the shared _errorMessage is gone).
    final src = File(
      'lib/features/hr/presentation/pages/tabs/hr_attendance_tab.dart',
    ).readAsStringSync();
    expect(src, isNot(contains('_errorMessage')));
    expect(src, contains('_errors.dayLoadStarted()'));
    expect(src, contains('_errors.dayLoaded()'));
    expect(src, contains('_errors.dayError = switch (e)'));
    expect(src, contains('_errors.delegatesError = failure.message'));
  });
}
