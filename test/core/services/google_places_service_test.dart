// TAS-705: Places requests carry the Play App signing certificate, never the
// leaked old upload key, and a REQUEST_DENIED reply (HTTP 200) is reported
// instead of silently falling back to the local city list.
import 'dart:convert';
import 'dart:io';

import 'package:delegate_app/core/config/maps_keys.dart';
import 'package:delegate_app/core/services/google_places_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';

/// flutter_test makes every HttpClient answer 400; this one is real, but it
/// only talks to the loopback server below.
class _RealHttp extends HttpOverrides {}

void main() {
  late HttpServer server;
  late List<HttpRequest> requests;
  late Map<String, Object?> reply;
  late int httpStatus;
  late List<(String, String)> reports;
  late GooglePlacesService service;

  setUp(() async {
    GooglePlacesService.resetReported();
    requests = [];
    reports = [];
    httpStatus = 200;
    reply = {'status': 'REQUEST_DENIED', 'error_message': 'denied'};
    server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    server.listen((req) async {
      requests.add(req);
      req.response.statusCode = httpStatus;
      req.response.write(jsonEncode(reply));
      await req.response.close();
    });
    service = GooglePlacesService(
      client: HttpOverrides.runWithHttpOverrides(HttpClient.new, _RealHttp()),
      host: '127.0.0.1:${server.port}',
      secure: false,
      reporter: (endpoint, status) => reports.add((endpoint, status)),
    );
  });

  tearDown(() => server.close(force: true));

  test('the cert is the App signing SHA-1, not the old upload key', () {
    expect(GooglePlacesService.androidCert, MapsKeys.prodAppSigningCertSha1);
    expect(GooglePlacesService.androidCert, isNot(startsWith('425213bf')));
    expect(GooglePlacesService.androidCert, matches(RegExp(r'^[0-9a-f]{40}$')));
  });

  test(
    'every endpoint sends the package and App signing cert headers',
    () async {
      reply = {'status': 'ZERO_RESULTS', 'predictions': [], 'results': []};
      await service.searchPlaces('cairo');
      await service.getPlaceDetails('some-place-id');
      await service.reverseLookup(const LatLng(30, 31));

      expect(requests, hasLength(3));
      for (final r in requests) {
        expect(r.headers.value('X-Android-Package'), 'com.tashil.delegate');
        expect(
          r.headers.value('X-Android-Cert'),
          MapsKeys.prodAppSigningCertSha1,
        );
      }
      expect(reports, isEmpty, reason: 'ZERO_RESULTS is a normal reply');
    },
  );

  test(
    'REQUEST_DENIED with HTTP 200 is reported on all three endpoints',
    () async {
      final search = await service.searchPlaces('القاهرة');
      await service.getPlaceDetails('some-place-id');
      await service.reverseLookup(const LatLng(30.1, 31.2));

      expect(reports, [
        ('autocomplete', 'REQUEST_DENIED'),
        ('details', 'REQUEST_DENIED'),
        ('nearbysearch', 'REQUEST_DENIED'),
      ]);
      // Still falls back to the local list for the user.
      expect(search.map((c) => c.placeId), contains('city_cairo'));
    },
  );

  test('the report holds no query, key or coordinates', () async {
    await service.searchPlaces('secret street 42');
    await service.reverseLookup(const LatLng(30.123456, 31.654321));
    for (final (endpoint, status) in reports) {
      final text = '$endpoint $status';
      expect(text, isNot(contains('secret')));
      expect(text, isNot(contains('30.12')));
      expect(text, isNot(contains('AIza')));
    }
  });

  test('a non-200 reply is reported with its HTTP code', () async {
    httpStatus = 503;
    await service.searchPlaces('cairo');
    expect(reports, [('autocomplete', 'HTTP_503')]);
  });

  test('OK replies are not reported', () async {
    reply = {
      'status': 'OK',
      'predictions': [
        {
          'place_id': 'p1',
          'description': 'X',
          'structured_formatting': {'main_text': 'X'},
        },
      ],
    };
    final list = await service.searchPlaces('x');
    expect(list.single.placeId, 'p1');
    expect(reports, isEmpty);
  });

  test('a repeated failure is reported once per session', () async {
    await service.searchPlaces('a');
    await service.searchPlaces('ab');
    await service.searchPlaces('abc');
    expect(reports, [('autocomplete', 'REQUEST_DENIED')]);
  });
}
