// TAS-261: Android binds on ANDROID_ID (aid_...), the old Build.ID still
// matches an old binding until the server moves it.
import 'package:delegate_app/core/services/device_binding_service.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('androidIds', () {
    test('ANDROID_ID becomes the device id, Build.ID the legacy id', () {
      expect(
        DeviceBindingService.androidIds(
          androidId: 'abc123',
          buildId: 'TP1A.220624.014',
        ),
        {'deviceId': 'aid_abc123', 'legacyDeviceId': 'TP1A.220624.014'},
      );
    });
    test('no ANDROID_ID keeps Build.ID as the device id', () {
      expect(
        DeviceBindingService.androidIds(
          androidId: '',
          buildId: 'TP1A.220624.014',
        ),
        {'deviceId': 'TP1A.220624.014', 'legacyDeviceId': ''},
      );
    });
  });

  group('isSameDevice', () {
    test('new binding matches the new id', () {
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: 'aid_abc123',
          currentDeviceId: 'aid_abc123',
          legacyDeviceId: 'TP1A',
        ),
        isTrue,
      );
    });
    test('old Build.ID binding matches through the legacy id', () {
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: 'TP1A.220624.014',
          currentDeviceId: 'aid_abc123',
          legacyDeviceId: 'TP1A.220624.014',
        ),
        isTrue,
      );
    });
    test('another phone does not match', () {
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: 'aid_other',
          currentDeviceId: 'aid_abc123',
          legacyDeviceId: 'aid_other',
        ),
        isFalse,
      );
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: 'UP1A.231005.007',
          currentDeviceId: 'aid_abc123',
          legacyDeviceId: 'TP1A.220624.014',
        ),
        isFalse,
      );
    });
    test('an empty binding is not a match', () {
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: '',
          currentDeviceId: 'aid_abc123',
        ),
        isFalse,
      );
    });
  });

  // TAS-409: iOS keeps an ikc_ id in the Keychain so a reinstall keeps it.
  group('iosIds', () {
    const idfv = '6F1C2D3E-4A5B-4C6D-8E9F-0A1B2C3D4E5F';
    const ikc = 'ikc_$idfv';

    test('stored ikc_ id is used, the IDFV goes as legacy', () async {
      var writes = 0;
      final ids = await DeviceBindingService.iosIds(
        identifierForVendor: 'NEW-IDFV-AFTER-REINSTALL',
        readKeychain: () async => ikc,
        writeKeychain: (_) async => writes++,
      );
      expect(ids, {
        'deviceId': ikc,
        'legacyDeviceId': 'NEW-IDFV-AFTER-REINSTALL',
      });
      expect(writes, 0);
    });

    test(
      'no stored id: writes ikc_<IDFV> once and uses it after read-back',
      () async {
        String? store;
        final written = <String>[];
        final ids = await DeviceBindingService.iosIds(
          identifierForVendor: idfv,
          readKeychain: () async => store,
          writeKeychain: (v) async {
            written.add(v);
            store = v;
          },
        );
        expect(ids, {'deviceId': ikc, 'legacyDeviceId': idfv});
        expect(written, [ikc]);
      },
    );

    test('read error: IDFV only, nothing written', () async {
      var writes = 0;
      final ids = await DeviceBindingService.iosIds(
        identifierForVendor: idfv,
        readKeychain: () async => throw PlatformException(code: '-25308'),
        writeKeychain: (_) async => writes++,
      );
      expect(ids, {'deviceId': idfv, 'legacyDeviceId': ''});
      expect(writes, 0);
    });

    test('write error: IDFV only', () async {
      final ids = await DeviceBindingService.iosIds(
        identifierForVendor: idfv,
        readKeychain: () async => null,
        writeKeychain: (_) async => throw PlatformException(code: '-34018'),
      );
      expect(ids, {'deviceId': idfv, 'legacyDeviceId': ''});
    });

    test('read-back differs: IDFV only', () async {
      final ids = await DeviceBindingService.iosIds(
        identifierForVendor: idfv,
        readKeychain: () async => null,
        writeKeychain: (_) async {},
      );
      expect(ids, {'deviceId': idfv, 'legacyDeviceId': ''});
    });

    test('no IDFV: empty ids so the uuid_ fallback stays', () async {
      final ids = await DeviceBindingService.iosIds(
        identifierForVendor: '',
        readKeychain: () async => ikc,
        writeKeychain: (_) async {},
      );
      expect(ids, {'deviceId': '', 'legacyDeviceId': ''});
    });
  });

  group('isSameDevice on iOS', () {
    const idfv = '6F1C2D3E-4A5B-4C6D-8E9F-0A1B2C3D4E5F';
    const ikc = 'ikc_$idfv';

    test(
      'IDFV binding matches through the legacy IDFV until the server moves it',
      () {
        expect(
          DeviceBindingService.isSameDevice(
            boundDeviceId: idfv,
            currentDeviceId: ikc,
            legacyDeviceId: idfv,
          ),
          isTrue,
        );
      },
    );
    test('ikc_ binding matches the ikc_ id after a reinstall', () {
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: ikc,
          currentDeviceId: ikc,
          legacyDeviceId: 'NEW-IDFV',
        ),
        isTrue,
      );
    });
    test(
      'ikc_ binding matches the IDFV it was made from (Keychain error, old build)',
      () {
        expect(
          DeviceBindingService.isSameDevice(
            boundDeviceId: ikc,
            currentDeviceId: idfv,
          ),
          isTrue,
        );
      },
    );
    test(
      'IDFV binding matches an ikc_ id made from it on an earlier install',
      () {
        // Bound to A, Keychain still holds ikc_A, reinstall gave a new IDFV B.
        expect(
          DeviceBindingService.isSameDevice(
            boundDeviceId: idfv,
            currentDeviceId: ikc,
            legacyDeviceId: 'B0B0B0B0-1111-4222-8333-444455556666',
          ),
          isTrue,
        );
      },
    );
    test('only a plain IDFV binding matches that way', () {
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: 'aid_x',
          currentDeviceId: 'ikc_aid_x',
        ),
        isFalse,
      );
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: 'uuid_$idfv',
          currentDeviceId: 'ikc_uuid_$idfv',
        ),
        isFalse,
      );
    });
    test('an ikc_ binding is never matched through the legacy id', () {
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: ikc,
          currentDeviceId: 'ikc_other',
          legacyDeviceId: ikc,
        ),
        isFalse,
      );
      expect(
        DeviceBindingService.isSameDevice(
          boundDeviceId: ikc,
          currentDeviceId: 'OTHER-IDFV',
        ),
        isFalse,
      );
    });
  });
}
