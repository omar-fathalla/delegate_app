// TAS-878
import 'dart:async';
import 'dart:convert';
import 'package:delegate_app/features/photo_permission/data/models/photo_permission_model.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission_list.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/captured_photo.dart';
import 'package:delegate_app/features/photo_permission/data/models/captured_photo_model.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart'
    show kPhotoPutMaxDuration, kPhotoMetadataCap, kPhotoOnlineClaim, PhotoPermissionRemoteDataSource;
import 'package:delegate_app/core/messages/delegate_messages.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:get_it/get_it.dart';
import 'package:delegate_app/core/services/sync_manager.dart';
import 'dart:io';
import 'package:bloc_test/bloc_test.dart';
import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/request_photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/approve_photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/toggle_photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_photo_permissions.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_ongoing_photo_permissions.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/upload_captured_photo.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_captured_photos.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_delegate_captured_photos.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/get_company_captured_photos.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/delete_captured_photo.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/delete_photo_permission.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/update_photo_permission_branches.dart';
import 'package:delegate_app/features/photo_permission/domain/usecases/update_photo_permission_dates.dart';
import 'package:delegate_app/features/photo_permission/presentation/bloc/photo_permission_bloc.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_permission.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockRequestPhotoPermission extends Mock implements RequestPhotoPermission {}
class MockApprovePhotoPermission extends Mock implements ApprovePhotoPermission {}
class MockTogglePhotoPermission extends Mock implements TogglePhotoPermission {}
class MockGetPhotoPermissions extends Mock implements GetPhotoPermissions {}
class MockGetOngoingPhotoPermissions extends Mock implements GetOngoingPhotoPermissions {}
class MockUploadCapturedPhoto extends Mock implements UploadCapturedPhoto {}
class MockGetCapturedPhotos extends Mock implements GetCapturedPhotos {}
class MockGetDelegateCapturedPhotos extends Mock implements GetDelegateCapturedPhotos {}
class MockGetCompanyCapturedPhotos extends Mock implements GetCompanyCapturedPhotos {}
class MockDeleteCapturedPhoto extends Mock implements DeleteCapturedPhoto {}
class MockDeletePhotoPermission extends Mock implements DeletePhotoPermission {}
class MockUpdatePhotoPermissionBranches extends Mock implements UpdatePhotoPermissionBranches {}
class MockUpdatePhotoPermissionDates extends Mock implements UpdatePhotoPermissionDates {}

class FakeRequestPhotoPermissionParams extends Fake implements RequestPhotoPermissionParams {}
class FakeApprovePhotoPermissionParams extends Fake implements ApprovePhotoPermissionParams {}
class FakeTogglePhotoPermissionParams extends Fake implements TogglePhotoPermissionParams {}
class FakeGetPhotoPermissionsParams extends Fake implements GetPhotoPermissionsParams {}
class FakeGetOngoingPhotoPermissionsParams extends Fake implements GetOngoingPhotoPermissionsParams {}
class FakeUploadCapturedPhotoParams extends Fake implements UploadCapturedPhotoParams {}
class FakeGetCapturedPhotosParams extends Fake implements GetCapturedPhotosParams {}
class FakeGetDelegateCapturedPhotosParams extends Fake implements GetDelegateCapturedPhotosParams {}
class FakeGetCompanyCapturedPhotosParams extends Fake implements GetCompanyCapturedPhotosParams {}
class FakeDeleteCapturedPhotoParams extends Fake implements DeleteCapturedPhotoParams {}
class FakeDeletePhotoPermissionParams extends Fake implements DeletePhotoPermissionParams {}
class FakeUpdatePhotoPermissionBranchesParams extends Fake implements UpdatePhotoPermissionBranchesParams {}
class FakeUpdatePhotoPermissionDatesParams extends Fake implements UpdatePhotoPermissionDatesParams {}


// TAS-878: an offline (local Firestore cache) answer must never wipe the
// permissions saved on the device. A server answer still replaces them.
PhotoPermissionBloc _bloc(
  MockGetPhotoPermissions getAll,
  MockGetOngoingPhotoPermissions getOngoing,
) => PhotoPermissionBloc(
  requestPhotoPermission: MockRequestPhotoPermission(),
  approvePhotoPermission: MockApprovePhotoPermission(),
  togglePhotoPermission: MockTogglePhotoPermission(),
  getPhotoPermissions: getAll,
  getOngoingPhotoPermissions: getOngoing,
  uploadCapturedPhoto: MockUploadCapturedPhoto(),
  getCapturedPhotos: MockGetCapturedPhotos(),
  getDelegateCapturedPhotos: MockGetDelegateCapturedPhotos(),
  getCompanyCapturedPhotos: MockGetCompanyCapturedPhotos(),
  deleteCapturedPhoto: MockDeleteCapturedPhoto(),
  deletePhotoPermission: MockDeletePhotoPermission(),
  updatePhotoPermissionBranches: MockUpdatePhotoPermissionBranches(),
  updatePhotoPermissionDates: MockUpdatePhotoPermissionDates(),
);

PhotoPermission _perm(
  String uid, {
  String status = 'approved',
  bool enabled = true,
  DateTime? start,
  DateTime? end,
}) {
  final now = DateTime.now();
  return PhotoPermission(
    uid: uid,
    organizationUID: 'seed-fake-tas878-org',
    companyUID: 'seed-fake-tas878-co',
    companyName: 'Fake Co',
    companyCode: 1,
    branchIds: const ['b1'],
    branchNames: const ['Branch 1'],
    startDate: start ?? now.subtract(const Duration(days: 1)),
    endDate: end ?? now.add(const Duration(days: 2)),
    status: status,
    requestedBy: 'sup1',
    isSupervisorEnabled: enabled,
    createdAt: now.subtract(const Duration(days: 1)),
    updatedAt: now.subtract(const Duration(days: 1)),
  );
}

String _json(List<PhotoPermission> list) => jsonEncode(
  list.map((p) => PhotoPermissionModel.fromEntity(p).toJson()).toList(),
);

List<String> _uids(PhotoPermissionState s) => switch (s) {
  OngoingPermissionsLoaded(:final permissions) =>
    permissions.map((p) => p.uid).toList(),
  PhotoPermissionsLoaded(:final permissions) =>
    permissions.map((p) => p.uid).toList(),
  _ => const ['<other state>'],
};

void main() {
  late MockGetPhotoPermissions getAll;
  late MockGetOngoingPhotoPermissions getOngoing;
  var n = 0;
  late String org; // unique per test: the bloc keeps a static memory cache

  setUpAll(() {
    registerFallbackValue(FakeGetPhotoPermissionsParams());
    registerFallbackValue(FakeGetOngoingPhotoPermissionsParams());
  });

  setUp(() {
    getAll = MockGetPhotoPermissions();
    getOngoing = MockGetOngoingPhotoPermissions();
    org = 'seed-fake-tas878-org-${n++}';
  });

  group('ongoing permissions (capture screen)', () {
    test('empty cache answer keeps the saved permission on screen and disk', () async {
      final saved = _perm('p1');
      SharedPreferences.setMockInitialValues({
        'ongoing_photo_permissions_cache_v1_$org': _json([saved]),
      });
      when(() => getOngoing(any())).thenAnswer(
        (_) async => Right(PhotoPermissionList(const [], isFromCache: true)),
      );
      final bloc = _bloc(getAll, getOngoing);
      final states = <PhotoPermissionState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(LoadOngoingPermissionsRequested(organizationUID: org));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      await bloc.close();

      // The bloc does not emit the same state twice: the saved permission
      // shows and nothing replaces it with an empty list.
      expect(states, isNotEmpty);
      for (final st in states) {
        expect(_uids(st), ['p1']);
      }
      final prefs = await SharedPreferences.getInstance();
      final disk = jsonDecode(
        prefs.getString('ongoing_photo_permissions_cache_v1_$org')!,
      ) as List;
      expect(disk, hasLength(1), reason: 'the saved copy is not wiped');
    });

    test('empty server answer still clears it', () async {
      SharedPreferences.setMockInitialValues({
        'ongoing_photo_permissions_cache_v1_$org': _json([_perm('p1')]),
      });
      when(() => getOngoing(any())).thenAnswer(
        (_) async => Right(PhotoPermissionList(const [], isFromCache: false)),
      );
      final bloc = _bloc(getAll, getOngoing);
      final states = <PhotoPermissionState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(LoadOngoingPermissionsRequested(organizationUID: org));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      await bloc.close();

      expect(states.map(_uids).last, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('ongoing_photo_permissions_cache_v1_$org'), '[]');
    });

    test('a saved permission that ended yesterday is not offered', () async {
      final now = DateTime.now();
      SharedPreferences.setMockInitialValues({
        'ongoing_photo_permissions_cache_v1_$org': _json([
          _perm('ok'),
          _perm(
            'ended',
            start: now.subtract(const Duration(days: 5)),
            end: now.subtract(const Duration(days: 1)),
          ),
        ]),
      });
      when(() => getOngoing(any())).thenAnswer(
        (_) async => Right(PhotoPermissionList(const [], isFromCache: true)),
      );
      final bloc = _bloc(getAll, getOngoing);
      final states = <PhotoPermissionState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(LoadOngoingPermissionsRequested(organizationUID: org));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      await bloc.close();

      for (final s in states) {
        expect(_uids(s), ['ok']);
      }
    });

    test('a permission the cache knows was closed does not come back', () async {
      SharedPreferences.setMockInitialValues({
        'ongoing_photo_permissions_cache_v1_$org': _json([_perm('p1')]),
      });
      when(() => getOngoing(any())).thenAnswer(
        (_) async => Right(
          PhotoPermissionList([_perm('p1', enabled: false)], isFromCache: true),
        ),
      );
      final bloc = _bloc(getAll, getOngoing);
      final states = <PhotoPermissionState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(LoadOngoingPermissionsRequested(organizationUID: org));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      await bloc.close();

      expect(states.map(_uids).last, isEmpty);
    });
  });

  group('permissions list (supervisor / marketing)', () {
    test('empty cache answer keeps the list and the marketing counters', () async {
      SharedPreferences.setMockInitialValues({
        'photo_permissions_cache_v1_${org}_all': _json([
          _perm('a'),
          _perm('b', status: 'pending'),
        ]),
        'photo_permissions_pending_count_$org': 1,
        'photo_permissions_active_count_$org': 1,
      });
      when(() => getAll(any())).thenAnswer(
        (_) async => Right(PhotoPermissionList(const [], isFromCache: true)),
      );
      final bloc = _bloc(getAll, getOngoing);
      final states = <PhotoPermissionState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(LoadPermissionsRequested(organizationUID: org, companyUID: ''));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      await bloc.close();

      expect(states.map(_uids).last, unorderedEquals(['a', 'b']));
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('photo_permissions_pending_count_$org'), 1);
      expect(prefs.getInt('photo_permissions_active_count_$org'), 1);
      expect(
        jsonDecode(prefs.getString('photo_permissions_cache_v1_${org}_all')!) as List,
        hasLength(2),
      );
    });

    test('empty server answer still clears the list and counters', () async {
      SharedPreferences.setMockInitialValues({
        'photo_permissions_cache_v1_${org}_all': _json([_perm('a')]),
        'photo_permissions_active_count_$org': 1,
      });
      when(() => getAll(any())).thenAnswer(
        (_) async => Right(PhotoPermissionList(const [], isFromCache: false)),
      );
      final bloc = _bloc(getAll, getOngoing);
      final states = <PhotoPermissionState>[];
      final sub = bloc.stream.listen(states.add);
      bloc.add(LoadPermissionsRequested(organizationUID: org, companyUID: ''));
      await Future<void>.delayed(const Duration(milliseconds: 50));
      await sub.cancel();
      await bloc.close();

      expect(states.map(_uids).last, isEmpty);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('photo_permissions_active_count_$org'), 0);
    });
  });
}
