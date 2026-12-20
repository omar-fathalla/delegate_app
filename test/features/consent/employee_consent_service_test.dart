// TAS-850: consent state, cache per uid, offline retry and the tracking gate.
import 'dart:convert';

import 'package:delegate_app/features/consent/employee_consent_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _FakeRemote implements ConsentRemote {
  final Map<String, ConsentRecord> latestByUid = {};
  final List<Map<String, Object?>> added = [];
  bool failWrites = false;
  bool failReads = false;

  @override
  Future<void> add(Map<String, Object?> data) async {
    if (failWrites) throw Exception('offline');
    added.add(data);
  }

  @override
  Future<ConsentRecord?> latest(String uid) async {
    if (failReads) throw Exception('offline');
    return latestByUid[uid];
  }
}

const _accept = ConsentRecord(
  event: ConsentEvent.accept,
  version: kEmployeeConsentVersion,
  readPolicy: true,
  locationDuringWork: true,
  storageAbroad: true,
);

void main() {
  late _FakeRemote remote;
  late EmployeeConsentService svc;

  setUp(() {
    EmployeeConsentGate.debugAllowTracking = null;
    SharedPreferences.setMockInitialValues({});
    remote = _FakeRemote();
    svc = EmployeeConsentService(remote: remote);
  });

  tearDown(() => EmployeeConsentGate.debugAllowTracking = true);

  group('ConsentRecord', () {
    test('app needs boxes 1 and 3; GPS needs box 2 too', () {
      expect(_accept.allowsApp, isTrue);
      expect(_accept.allowsGps, isTrue);
      const noGps = ConsentRecord(
        event: ConsentEvent.accept,
        version: kEmployeeConsentVersion,
        readPolicy: true,
        locationDuringWork: false,
        storageAbroad: true,
      );
      expect(noGps.allowsApp, isTrue);
      expect(noGps.allowsGps, isFalse);
      const noAbroad = ConsentRecord(
        event: ConsentEvent.accept,
        version: kEmployeeConsentVersion,
        readPolicy: true,
        locationDuringWork: true,
        storageAbroad: false,
      );
      expect(noAbroad.allowsApp, isFalse);
      expect(noAbroad.allowsGps, isFalse);
    });

    test('an older version or a withdrawal allows nothing', () {
      const old = ConsentRecord(
        event: ConsentEvent.accept,
        version: '2020-01-v0',
        readPolicy: true,
        locationDuringWork: true,
        storageAbroad: true,
      );
      expect(old.allowsApp, isFalse);
      const withdrawn = ConsentRecord(
        event: ConsentEvent.withdraw,
        version: kEmployeeConsentVersion,
        readPolicy: true,
        locationDuringWork: true,
        storageAbroad: true,
      );
      expect(withdrawn.allowsGps, isFalse);
    });
  });

  test('no consent known: the gate denies tracking', () {
    EmployeeConsentService.instance.debugSet(null, null);
    expect(EmployeeConsentGate.allowsTracking(), isFalse);
  });

  test('load: the server record wins and is cached under the uid', () async {
    remote.latestByUid['uidA'] = _accept;
    await svc.load('uidA');
    expect(svc.allowsGps, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(EmployeeConsentService.cacheKey('uidA')), isNotNull);
    expect(prefs.getString(EmployeeConsentService.cacheKey('uidB')), isNull);
  });

  test('offline load uses the cached copy', () async {
    SharedPreferences.setMockInitialValues({
      EmployeeConsentService.cacheKey('uidA'): jsonEncode(_accept.toCache()),
    });
    remote.failReads = true;
    await svc.load('uidA');
    expect(svc.allowsApp, isTrue);
  });

  test(
    'another delegate on the same phone does not inherit the cache',
    () async {
      SharedPreferences.setMockInitialValues({
        EmployeeConsentService.cacheKey('uidA'): jsonEncode(_accept.toCache()),
      });
      await svc.load('uidB');
      expect(svc.allowsApp, isFalse);
    },
  );

  test('record sends uid, version, boxes, language and device', () async {
    await svc.save(
      _accept,
      uid: 'uidA',
      language: 'ar',
      deviceId: 'dev-1',
      delegateId: 'd1',
      companyId: 'co1',
    );
    expect(svc.allowsGps, isTrue);
    expect(remote.added.single, {
      'uid': 'uidA',
      'event': 'accept',
      'consentVersion': kEmployeeConsentVersion,
      'language': 'ar',
      'deviceId': 'dev-1',
      'box1': true,
      'box2': true,
      'box3': true,
      'delegateId': 'd1',
      'companyId': 'co1',
    });
  });

  test(
    'a write that fails offline is kept and sent on the next load',
    () async {
      remote.failWrites = true;
      await svc.save(_accept, uid: 'uidA', language: 'en', deviceId: 'x');
      expect(svc.allowsGps, isTrue, reason: 'the decision counts at once');
      expect(remote.added, isEmpty);

      remote.failWrites = false;
      final again = EmployeeConsentService(remote: remote);
      await again.load('uidA');
      expect(remote.added, hasLength(1));
      expect(again.allowsGps, isTrue);
    },
  );

  test('a withdrawal stops tracking at once, even offline', () async {
    await svc.save(_accept, uid: 'uidA', language: 'ar', deviceId: 'x');
    EmployeeConsentService.instance = svc;
    expect(EmployeeConsentGate.allowsTracking(), isTrue);
    remote.failWrites = true;
    await svc.save(
      const ConsentRecord(
        event: ConsentEvent.withdraw,
        version: kEmployeeConsentVersion,
        readPolicy: true,
        locationDuringWork: false,
        storageAbroad: false,
      ),
      uid: 'uidA',
      language: 'ar',
      deviceId: 'x',
    );
    expect(EmployeeConsentGate.allowsTracking(), isFalse);
    EmployeeConsentService.instance = EmployeeConsentService();
  });

  test('clear (logout) forgets the state and the cached copy', () async {
    await svc.save(_accept, uid: 'uidA', language: 'ar', deviceId: 'x');
    await svc.clear();
    expect(svc.allowsApp, isFalse);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString(EmployeeConsentService.cacheKey('uidA')), isNull);
  });

  test(
    'logout keeps an unsent offline withdrawal and sends it later',
    () async {
      remote.failWrites = true;
      await svc.save(
        const ConsentRecord(
          event: ConsentEvent.withdraw,
          version: kEmployeeConsentVersion,
          readPolicy: true,
          locationDuringWork: false,
          storageAbroad: false,
        ),
        uid: 'uidA',
        language: 'ar',
        deviceId: 'x',
      );
      await svc.clear();
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(EmployeeConsentService.cacheKey('uidA')), isNull);
      expect(
        prefs.getString(EmployeeConsentService.pendingKey('uidA')),
        isNotNull,
      );

      remote.failWrites = false;
      remote.latestByUid['uidA'] = _accept; // the server's older record
      await svc.load('uidA');
      expect(remote.added.single['event'], 'withdraw');
      expect(
        prefs.getString(EmployeeConsentService.pendingKey('uidA')),
        isNull,
      );
    },
  );
}
