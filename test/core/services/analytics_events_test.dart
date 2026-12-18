import 'dart:io';

import 'package:delegate_app/core/services/analytics_events.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-683: GA4 name rules and the no-personal-data guard.
void main() {
  final snake = RegExp(r'^[a-z][a-z0-9_]*$');
  const reserved = ['firebase_', 'google_', 'ga_'];

  void checkName(String name, {int max = 40}) {
    expect(name.length, lessThanOrEqualTo(max), reason: name);
    expect(snake.hasMatch(name), isTrue, reason: '$name is not snake_case');
    for (final p in reserved) {
      expect(name.startsWith(p), isFalse, reason: '$name uses reserved $p');
    }
  }

  test('event names: snake_case, <= 40 chars, no reserved prefix, unique', () {
    for (final e in AnalyticsEvents.all) {
      checkName(e);
    }
    expect(AnalyticsEvents.all.toSet().length, AnalyticsEvents.all.length);
  });

  test('parameter names: snake_case, <= 40 chars, no reserved prefix', () {
    for (final p in AnalyticsParams.allowed.keys) {
      checkName(p);
    }
  });

  test('user property names: <= 24 chars, snake_case, no reserved prefix', () {
    for (final p in AnalyticsUserProperties.all) {
      checkName(p, max: 24);
    }
  });

  test('every allowed value is a short fixed token (<= 100 chars)', () {
    AnalyticsParams.allowed.forEach((param, values) {
      for (final v in values) {
        expect(v.length, lessThanOrEqualTo(100), reason: '$param=$v');
        expect(snake.hasMatch(v), isTrue, reason: '$param=$v');
      }
    });
  });

  test(
    'no personal data: no uid / phone / national id / name / branch param',
    () {
      const forbidden = {
        'uid',
        'id',
        'user',
        'phone',
        'mobile',
        'national',
        'nid',
        'name',
        'branch',
        'email',
        'lat',
        'lng',
        'location',
        'address',
      };
      for (final p in [
        ...AnalyticsParams.allowed.keys,
        ...AnalyticsUserProperties.all.where((p) => p != 'company_id_hash'),
      ]) {
        for (final word in p.split('_')) {
          expect(forbidden.contains(word), isFalse, reason: 'name $p');
        }
      }
      AnalyticsParams.allowed.forEach((param, values) {
        for (final v in values) {
          expect(RegExp(r'\d{5,}').hasMatch(v), isFalse, reason: '$param=$v');
        }
      });
    },
  );

  test('only analytics_ops.dart touches the Firebase Analytics API', () {
    // Every call site goes through AnalyticsService.logEvent, which drops
    // unknown params and replaces unknown values with `other`. This guard
    // keeps the raw Firebase API out of the rest of the app.
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      if (f.path.endsWith('analytics_ops.dart')) continue;
      final src = f.readAsStringSync();
      if (src.contains('FirebaseAnalytics.') ||
          src.contains('package:firebase_analytics/')) {
        offenders.add(f.path);
      }
    }
    expect(offenders, isEmpty);
  });

  test('snakeCase', () {
    expect(AnalyticsParams.snakeCase('tooManyAttempts'), 'too_many_attempts');
    expect(AnalyticsParams.snakeCase('noInternet'), 'no_internet');
  });

  test('docs/analytics-events.md lists every event and property', () {
    final doc = File('docs/analytics-events.md').readAsStringSync();
    for (final e in [...AnalyticsEvents.all, ...AnalyticsUserProperties.all]) {
      expect(doc, contains('`$e`'), reason: '$e missing from the docs');
    }
  });
}
