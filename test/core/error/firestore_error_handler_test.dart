import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/core/error/firestore_error_handler.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('throwFirestoreFailure', () {
    test('throws ServerFailure with the provided message', () {
      final exception = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'not-found',
      );

      expect(
        () => throwFirestoreFailure(exception, 'فشل في تسجيل الحضور.'),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            'فشل في تسجيل الحضور. [رمز الخطأ: not-found]',
          ),
        ),
      );
    });

    test('surfaces permission-denied without a session-renewal hint', () {
      final permissionDenied = FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );

      expect(
        () => throwFirestoreFailure(permissionDenied, 'غير مصرح'),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            'غير مصرح (خطأ في الصلاحيات)',
          ),
        ),
      );
    });
  });

  // TAS-978: the server was not reached: a ServerFailure subclass with the
  // reason (screens translate it), the same Arabic text for everyone else.
  group('unreachable codes', () {
    const cases = {
      'unavailable': ServerUnreachableReason.network,
      'network-request-failed': ServerUnreachableReason.network,
      'deadline-exceeded': ServerUnreachableReason.deadline,
    };
    test('the cases cover kFirestoreUnreachableCodes', () {
      expect(cases.keys.toSet(), kFirestoreUnreachableCodes);
    });
    for (final entry in cases.entries) {
      test('${entry.key} -> ServerUnreachableFailure(${entry.value.name})', () {
        expect(
          () => throwFirestoreFailure(
            FirebaseException(plugin: 'cloud_firestore', code: entry.key),
            'x',
          ),
          throwsA(
            isA<ServerUnreachableFailure>()
                .having((f) => f.reason, 'reason', entry.value)
                .having(
                  (f) => f.message,
                  'message',
                  firestoreUnreachableMessage(entry.key),
                )
                .having((f) => f, 'is ServerFailure', isA<ServerFailure>())
                .having(
                  (f) => f,
                  'not NetworkFailure',
                  isNot(isA<NetworkFailure>()),
                ),
          ),
        );
      });
    }
    test('a callable FirebaseFunctionsException (unavailable) too', () {
      expect(
        () => throwFirestoreFailure(
          FirebaseException(plugin: 'cloud_functions', code: 'unavailable'),
          'x',
        ),
        throwsA(
          isA<ServerUnreachableFailure>().having(
            (f) => f.message,
            'message',
            'لا يوجد اتصال بالإنترنت أو الخادم غير متاح مؤقتاً. يرجى التحقق من الشبكة.',
          ),
        ),
      );
    });
    test('other codes are not ServerUnreachableFailure', () {
      for (final code in ['not-found', 'internal', 'permission-denied']) {
        try {
          throwFirestoreFailure(
            FirebaseException(plugin: 'cloud_firestore', code: code),
            'x',
          );
        } on ServerFailure catch (f) {
          expect(f, isNot(isA<ServerUnreachableFailure>()), reason: code);
        }
      }
    });
    test('firestoreUnreachableReason is null outside the list', () {
      expect(firestoreUnreachableReason('not-found'), isNull);
    });
  });

  group('throwTimeoutFailure', () {
    test('TAS-978: a ServerUnreachableFailure with reason timeout', () {
      expect(
        () => throwTimeoutFailure(),
        throwsA(
          isA<ServerUnreachableFailure>().having(
            (f) => f.reason,
            'reason',
            ServerUnreachableReason.timeout,
          ),
        ),
      );
    });

    test('throws ServerFailure with default timeout message', () {
      expect(
        () => throwTimeoutFailure(),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            'انتهت مهلة الاتصال بالخادم. يرجى التحقق من الإنترنت.',
          ),
        ),
      );
    });

    test('throws ServerFailure with custom message', () {
      expect(
        () => throwTimeoutFailure('انتهت المهلة المخصصة.'),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            'انتهت المهلة المخصصة.',
          ),
        ),
      );
    });
  });

  group('throwUnexpectedFailure', () {
    test('throws ServerFailure with default message', () {
      expect(
        () => throwUnexpectedFailure(),
        throwsA(
          isA<ServerFailure>().having(
            (f) => f.message,
            'message',
            'حدث خطأ غير متوقع.',
          ),
        ),
      );
    });

    test('throws ServerFailure with custom message', () {
      expect(
        () => throwUnexpectedFailure('خطأ مخصص'),
        throwsA(
          isA<ServerFailure>().having((f) => f.message, 'message', 'خطأ مخصص'),
        ),
      );
    });
  });

  // TAS-451 review: one list of codes with their own message; attendance
  // gives a problem number to every other code.
  test('every code in kFirestoreCodesWithMessage has its own message', () {
    for (final code in kFirestoreCodesWithMessage) {
      try {
        throwFirestoreFailure(
          FirebaseException(plugin: 'cloud_firestore', code: code),
          'x',
        );
      } on ServerFailure catch (f) {
        expect(f.message, isNot(contains('رمز الخطأ')), reason: code);
      }
    }
  });
}
