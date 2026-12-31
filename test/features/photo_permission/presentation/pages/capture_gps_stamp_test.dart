import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:bloc_test/bloc_test.dart';
import 'package:delegate_app/config/theme/app_theme.dart';
import 'package:delegate_app/core/services/trusted_time_anchor.dart';
import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/consent/employee_consent_service.dart';
import 'package:delegate_app/features/photo_permission/data/services/photo_location_service.dart';
import 'package:delegate_app/features/photo_permission/data/services/photo_stamp_map.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_geo.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/presentation/pages/delegate_camera_capture_screen.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:delegate_app/l10n/app_localizations.dart';
import 'package:delegate_app/l10n/app_localizations_delegates.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:mocktail/mocktail.dart';

/// TAS-1149: each photo is stamped and sent with its own position; an address
/// that arrives late is added with the same time and position, never
/// after the photos were sent. Fake data only.
class _MockPhotoBloc
    extends MockBloc<PhotoPermissionEvent, PhotoPermissionState>
    implements PhotoPermissionBloc {}

class _FakePhotoEvent extends Fake implements PhotoPermissionEvent {}

Delegate _user({
  UserRole role = UserRole.delegate,
  DelegatePosition position = DelegatePosition.promoter,
}) => Delegate(
  uid: 'seed-fake-u',
  firstName: 'مستخدم',
  middleName: '',
  lastName: 'تجريبي',
  fullName: 'مستخدم تجريبي',
  nationalityID: '',
  motherName: '',
  city: '',
  phoneNumber: '01000000000',
  gender: DelegateGender.male,
  position: position,
  birthDate: DateTime(1995),
  organizationUID: 'seed-fake-org',
  organizationName: 'منظمة تجريبية',
  // Empty: the header's company-code lookup skips Firestore in tests.
  companyUID: 'seed-fake-co',
  companyName: 'شركة تجريبية',
  status: DelegateStatus.active,
  delegatePublicId: '',
  allReceiptCodes: const [],
  createdAt: DateTime(2024),
  createdBy: 'seed',
  hasPendingUpdate: false,
  isDeductedFromCompany: false,
  isPrinted: false,
  isProfileComplete: true,
  numberOfDocuments: 0,
  paymentAmount: 0,
  version: 1,
  documents: const [],
  role: role,
);

PhotoPermission _perm(Map<String, String> branches, {String? department}) =>
    PhotoPermission(
      uid: 'seed-fake-pp',
      organizationUID: 'seed-fake-org',
      companyUID: 'seed-fake-co',
      companyName: 'شركة تجريبية',
      branchIds: branches.keys.toList(),
      branchNames: branches.values.toList(),
      startDate: DateTime(2026, 11, 1),
      endDate: DateTime(2026, 11, 30),
      status: 'approved',
      requestedBy: 'seed',
      createdAt: DateTime(2026, 11, 1),
      updatedAt: DateTime(2026, 11, 1),
      isSupervisorEnabled: false,
      department: department,
    );

Branch _b(String id, String name) => Branch(
  id: id,
  branchName: name,
  latitude: 0,
  longitude: 0,
  geofenceRadius: 300,
  organizationUID: 'seed-fake-org',
);

class _FakeLocation extends PhotoLocationReader {
  _FakeLocation(this.next);
  PhotoGeo? next;
  var reads = 0;
  final addressReady = Completer<String?>();

  @override
  Future<PhotoGeo?> read({bool force = false}) async {
    reads++;
    return next;
  }

  @override
  Future<String?> address(PhotoGeo geo) => addressReady.future;

  final mapReady = Completer<PhotoStampMap?>();

  final prepared = <(String, String)>[];
  PhotoStampMap? _map;

  @override
  Future<void> prepareMap(String organizationId, String branchId) async {
    prepared.add((organizationId, branchId));
    _map = await mapReady.future;
  }

  @override
  PhotoStampMap? map(PhotoGeo geo) => _map;
}

void main() {
  setUpAll(() => registerFallbackValue(_FakePhotoEvent()));

  const here = PhotoGeo(latitude: 30.1, longitude: 31.2, accuracy: 8);
  final takenAt = DateTime.utc(2026, 12, 10, 7, 30);
  late _MockPhotoBloc bloc;
  late List<({PhotoGeo? geo, PhotoStampPlace? place, DateTime at})> stamps;

  Completer<void>? hold;

  Future<void> open(WidgetTester t, _FakeLocation location) async {
    stamps = [];
    hold = null;
    bloc = _MockPhotoBloc();
    whenListen(
      bloc,
      const Stream<PhotoPermissionState>.empty(),
      initialState: OngoingPermissionsLoaded(
        permissions: [
          _perm({'b1': 'Fake Branch One'}),
        ],
      ),
    );
    t.view.physicalSize = const Size(1200, 2400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme(),
        locale: const Locale('en'),
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: appLocalizationsDelegates,
        home: BlocProvider<PhotoPermissionBloc>.value(
          value: bloc,
          child: DelegateCameraCaptureScreen(
            delegate: _user(),
            loadBranches: (_) async =>
                ChainBranches([_b('b1', 'Fake Branch One')]),
            photoClock: () => TrustedNow(at: takenAt, trusted: true),
            pickPhoto: () async => XFile('seed-fake-shot.jpg'),
            locationReader: location,
            stampPhoto:
                (
                  original, {
                  required branchName,
                  required capturedAt,
                  geo,
                  place,
                }) async {
                  stamps.add((geo: geo, place: place, at: capturedAt));
                  await hold?.future;
                  return File('seed-fake-shot_${stamps.length}.jpg');
                },
          ),
        ),
      ),
    );
    await t.pumpAndSettle();
  }

  Future<PhotoShot> send(WidgetTester t) async {
    await t.tap(find.byKey(const Key('photo_submit_button')));
    await t.pumpAndSettle();
    return verify(
      () => bloc.add(captureAny()),
    ).captured.whereType<UploadBatchPhotosRequested>().single.shots.single;
  }

  testWidgets('a late address re-stamps with the same time and position', (
    t,
  ) async {
    final location = _FakeLocation(here);
    await open(t, location);
    await t.tap(find.byKey(const Key('capture_first_photo')));
    await t.pumpAndSettle();
    expect(stamps.single.geo, here);
    expect(stamps.single.place?.address, isNull);

    location.addressReady.complete('Fake Street');
    await t.pumpAndSettle();
    expect(stamps, hasLength(2));
    expect(stamps.last.place?.address, 'Fake Street');
    expect(stamps.last.geo, here);
    expect(stamps.last.at, stamps.first.at);

    final shot = await send(t);
    expect(shot.geo, here);
    expect(shot.file.path, 'seed-fake-shot_2.jpg');
  });

  testWidgets('an address that arrives while a photo is being stamped is added '
      'after it', (t) async {
    final location = _FakeLocation(here);
    await open(t, location);
    final running = hold = Completer();
    await t.tap(find.byKey(const Key('capture_first_photo')));
    await t.pump();
    await t.pump();
    expect(stamps, hasLength(1));
    location.addressReady.complete('Fake Street');
    await t.pump();
    expect(stamps, hasLength(1), reason: 'one stamp at a time');
    hold = null;
    running.complete();
    await t.pumpAndSettle();
    expect(stamps, hasLength(2));
    expect(stamps.last.place?.address, 'Fake Street');
    expect((await send(t)).file.path, 'seed-fake-shot_2.jpg');
  });

  testWidgets('a map that arrives after the address is added to it', (t) async {
    final map = PhotoStampMap(
      bytes: Uint8List(0),
      latitude: 30.1,
      longitude: 31.2,
    );
    final location = _FakeLocation(here);
    location.addressReady.complete('Fake Street');
    await open(t, location);
    await t.tap(find.byKey(const Key('capture_first_photo')));
    await t.pumpAndSettle();
    expect(stamps.single.place?.address, 'Fake Street');
    expect(stamps.single.place?.map, isNull);

    expect(location.prepared.toSet(), {('seed-fake-org', 'b1')});
    location.mapReady.complete(map);
    await t.pumpAndSettle();
    expect(stamps, hasLength(2));
    expect(stamps.last.place?.address, 'Fake Street');
    expect(stamps.last.place?.map, same(map));
    expect(stamps.last.at, stamps.first.at);
    expect((await send(t)).file.path, 'seed-fake-shot_2.jpg');
  });

  testWidgets('a position worse than 100 m gets no address', (t) async {
    final location = _FakeLocation(
      const PhotoGeo(latitude: 30.1, longitude: 31.2, accuracy: 900),
    );
    location.addressReady.complete('Fake Street');
    await open(t, location);
    await t.tap(find.byKey(const Key('capture_first_photo')));
    await t.pumpAndSettle();
    expect(stamps.single.geo?.accuracy, 900);
    expect(stamps.single.place, isNull);
  });

  testWidgets('photos already being sent are not stamped again', (t) async {
    final location = _FakeLocation(here);
    await open(t, location);
    await t.tap(find.byKey(const Key('capture_first_photo')));
    await t.pumpAndSettle();
    await send(t);
    location.addressReady.complete('Fake Street');
    await t.pumpAndSettle();
    expect(stamps, hasLength(1));
  });

  testWidgets('no position: the photo is still taken and sent', (t) async {
    await open(t, _FakeLocation(null));
    expect(find.text('Location not available'), findsOneWidget);
    await t.tap(find.byKey(const Key('capture_first_photo')));
    await t.pumpAndSettle();
    expect(stamps.single.geo, isNull);
    expect((await send(t)).geo, isNull);
  });

  testWidgets('a delegate without location consent is never located', (
    t,
  ) async {
    final before = EmployeeConsentGate.debugAllowTracking;
    EmployeeConsentGate.debugAllowTracking = false;
    addTearDown(() => EmployeeConsentGate.debugAllowTracking = before);
    final location = _FakeLocation(here);
    await open(t, location);
    await t.tap(find.byKey(const Key('capture_first_photo')));
    await t.pumpAndSettle();
    expect(location.reads, 0);
    expect(stamps.single.geo, isNull);
  });
}
