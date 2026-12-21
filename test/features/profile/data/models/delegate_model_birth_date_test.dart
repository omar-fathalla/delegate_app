// TAS-899: delegates added from the company web (TAS-898) have no birthDate.
// The model must keep it null instead of falling back to "today".
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _base() => {
  'uid': 'seed-fake-tas899-d1',
  'firstName': 'Fake',
  'middleName': '',
  'lastName': 'Delegate',
  'fullName': 'Fake Delegate',
  'phoneNumber': '01000000899',
  'role': 'delegate',
  'createdAt': '2026-12-13T00:00:00.000',
};

void main() {
  group('DelegateModel.birthDate (TAS-899)', () {
    test('missing birthDate stays null', () {
      final d = DelegateModel.fromJson(_base(), 'seed-fake-tas899-d1');
      expect(d.birthDate, isNull);
    });

    test('empty string birthDate stays null', () {
      final d = DelegateModel.fromJson({
        ..._base(),
        'birthDate': '',
      }, 'seed-fake-tas899-d1');
      expect(d.birthDate, isNull);
    });

    test('Timestamp and ISO string birthDate are parsed', () {
      final ts = DelegateModel.fromJson({
        ..._base(),
        'birthDate': Timestamp.fromDate(DateTime(1993, 7, 30)),
      }, 'x');
      expect(ts.birthDate, DateTime(1993, 7, 30));

      final iso = DelegateModel.fromJson({
        ..._base(),
        'birthDate': '1990-05-04T00:00:00.000',
      }, 'x');
      expect(iso.birthDate, DateTime(1990, 5, 4));
    });

    test('toJson leaves the key out when birthDate is null', () {
      final d = DelegateModel.fromJson(_base(), 'seed-fake-tas899-d1');
      expect(d.toJson().containsKey('birthDate'), isFalse);

      final withDate = DelegateModel.fromJson({
        ..._base(),
        'birthDate': Timestamp.fromDate(DateTime(1993, 7, 30)),
      }, 'x');
      expect(
        withDate.toJson()['birthDate'],
        Timestamp.fromDate(DateTime(1993, 7, 30)),
      );
    });

    test('local cache round-trip keeps null and keeps a real date', () {
      final none = DelegateModel.fromJson(_base(), 'seed-fake-tas899-d1');
      final cached = jsonDecode(jsonEncode(none.toLocalJson()));
      expect(cached['birthDate'], isNull);
      expect(
        DelegateModel.fromJson(
          Map<String, dynamic>.from(cached),
          'seed-fake-tas899-d1',
        ).birthDate,
        isNull,
      );

      final dated = DelegateModel.fromJson({
        ..._base(),
        'birthDate': Timestamp.fromDate(DateTime(1993, 7, 30)),
      }, 'x');
      final cached2 = jsonDecode(jsonEncode(dated.toLocalJson()));
      expect(
        DelegateModel.fromJson(
          Map<String, dynamic>.from(cached2),
          'x',
        ).birthDate,
        DateTime(1993, 7, 30),
      );
    });
  });
}
