import 'dart:async';
import 'package:delegate_app/features/photo_permission/domain/entities/photo_geo.dart';
import 'package:delegate_app/features/photo_permission/domain/photo_permission_failures.dart';
import 'package:delegate_app/features/photo_permission/domain/entities/captured_photo.dart';
import 'package:delegate_app/features/photo_permission/data/models/captured_photo_model.dart';
import 'package:delegate_app/features/photo_permission/data/datasources/photo_permission_remote_datasource.dart'
    show
        kPhotoPutMaxDuration,
        kPhotoMetadataCap,
        kPhotoOnlineClaim,
        PhotoPermissionRemoteDataSource;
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

class MockRequestPhotoPermission extends Mock
    implements RequestPhotoPermission {}

class MockApprovePhotoPermission extends Mock
    implements ApprovePhotoPermission {}

class MockTogglePhotoPermission extends Mock implements TogglePhotoPermission {}

class MockGetPhotoPermissions extends Mock implements GetPhotoPermissions {}

class MockGetOngoingPhotoPermissions extends Mock
    implements GetOngoingPhotoPermissions {}

class MockUploadCapturedPhoto extends Mock implements UploadCapturedPhoto {}

class MockGetCapturedPhotos extends Mock implements GetCapturedPhotos {}

class MockGetDelegateCapturedPhotos extends Mock
    implements GetDelegateCapturedPhotos {}

class MockGetCompanyCapturedPhotos extends Mock
    implements GetCompanyCapturedPhotos {}

class MockDeleteCapturedPhoto extends Mock implements DeleteCapturedPhoto {}

class MockDeletePhotoPermission extends Mock implements DeletePhotoPermission {}

class MockUpdatePhotoPermissionBranches extends Mock
    implements UpdatePhotoPermissionBranches {}

class MockUpdatePhotoPermissionDates extends Mock
    implements UpdatePhotoPermissionDates {}

class FakeRequestPhotoPermissionParams extends Fake
    implements RequestPhotoPermissionParams {}

class FakeApprovePhotoPermissionParams extends Fake
    implements ApprovePhotoPermissionParams {}

class FakeTogglePhotoPermissionParams extends Fake
    implements TogglePhotoPermissionParams {}

class FakeGetPhotoPermissionsParams extends Fake
    implements GetPhotoPermissionsParams {}

class FakeGetOngoingPhotoPermissionsParams extends Fake
    implements GetOngoingPhotoPermissionsParams {}

class FakeUploadCapturedPhotoParams extends Fake
    implements UploadCapturedPhotoParams {}

class FakeGetCapturedPhotosParams extends Fake
    implements GetCapturedPhotosParams {}

class FakeGetDelegateCapturedPhotosParams extends Fake
    implements GetDelegateCapturedPhotosParams {}

class FakeGetCompanyCapturedPhotosParams extends Fake
    implements GetCompanyCapturedPhotosParams {}

class FakeDeleteCapturedPhotoParams extends Fake
    implements DeleteCapturedPhotoParams {}

class FakeDeletePhotoPermissionParams extends Fake
    implements DeletePhotoPermissionParams {}

class FakeUpdatePhotoPermissionBranchesParams extends Fake
    implements UpdatePhotoPermissionBranchesParams {}

class FakeUpdatePhotoPermissionDatesParams extends Fake
    implements UpdatePhotoPermissionDatesParams {}

void main() {
  late PhotoPermissionBloc bloc;
  late MockRequestPhotoPermission mockRequestPhotoPermission;
  late MockApprovePhotoPermission mockApprovePhotoPermission;
  late MockTogglePhotoPermission mockTogglePhotoPermission;
  late MockGetPhotoPermissions mockGetPhotoPermissions;
  late MockGetOngoingPhotoPermissions mockGetOngoingPhotoPermissions;
  late MockUploadCapturedPhoto mockUploadCapturedPhoto;
  late MockGetCapturedPhotos mockGetCapturedPhotos;
  late MockGetDelegateCapturedPhotos mockGetDelegateCapturedPhotos;
  late MockGetCompanyCapturedPhotos mockGetCompanyCapturedPhotos;
  late MockDeleteCapturedPhoto mockDeleteCapturedPhoto;
  late MockDeletePhotoPermission mockDeletePhotoPermission;
  late MockUpdatePhotoPermissionBranches mockUpdatePhotoPermissionBranches;
  late MockUpdatePhotoPermissionDates mockUpdatePhotoPermissionDates;

  setUpAll(() {
    registerFallbackValue(FakeRequestPhotoPermissionParams());
    registerFallbackValue(FakeApprovePhotoPermissionParams());
    registerFallbackValue(FakeTogglePhotoPermissionParams());
    registerFallbackValue(FakeGetPhotoPermissionsParams());
    registerFallbackValue(FakeGetOngoingPhotoPermissionsParams());
    registerFallbackValue(FakeUploadCapturedPhotoParams());
    registerFallbackValue(FakeGetCapturedPhotosParams());
    registerFallbackValue(FakeGetDelegateCapturedPhotosParams());
    registerFallbackValue(FakeGetCompanyCapturedPhotosParams());
    registerFallbackValue(FakeDeleteCapturedPhotoParams());
    registerFallbackValue(FakeDeletePhotoPermissionParams());
    registerFallbackValue(FakeUpdatePhotoPermissionBranchesParams());
    registerFallbackValue(FakeUpdatePhotoPermissionDatesParams());
  });

  setUp(() {
    mockRequestPhotoPermission = MockRequestPhotoPermission();
    mockApprovePhotoPermission = MockApprovePhotoPermission();
    mockTogglePhotoPermission = MockTogglePhotoPermission();
    mockGetPhotoPermissions = MockGetPhotoPermissions();
    mockGetOngoingPhotoPermissions = MockGetOngoingPhotoPermissions();
    mockUploadCapturedPhoto = MockUploadCapturedPhoto();
    mockGetCapturedPhotos = MockGetCapturedPhotos();
    mockGetDelegateCapturedPhotos = MockGetDelegateCapturedPhotos();
    mockGetCompanyCapturedPhotos = MockGetCompanyCapturedPhotos();
    mockDeleteCapturedPhoto = MockDeleteCapturedPhoto();
    mockDeletePhotoPermission = MockDeletePhotoPermission();
    mockUpdatePhotoPermissionBranches = MockUpdatePhotoPermissionBranches();
    mockUpdatePhotoPermissionDates = MockUpdatePhotoPermissionDates();

    bloc = PhotoPermissionBloc(
      requestPhotoPermission: mockRequestPhotoPermission,
      approvePhotoPermission: mockApprovePhotoPermission,
      togglePhotoPermission: mockTogglePhotoPermission,
      getPhotoPermissions: mockGetPhotoPermissions,
      getOngoingPhotoPermissions: mockGetOngoingPhotoPermissions,
      uploadCapturedPhoto: mockUploadCapturedPhoto,
      getCapturedPhotos: mockGetCapturedPhotos,
      getDelegateCapturedPhotos: mockGetDelegateCapturedPhotos,
      getCompanyCapturedPhotos: mockGetCompanyCapturedPhotos,
      deleteCapturedPhoto: mockDeleteCapturedPhoto,
      deletePhotoPermission: mockDeletePhotoPermission,
      updatePhotoPermissionBranches: mockUpdatePhotoPermissionBranches,
      updatePhotoPermissionDates: mockUpdatePhotoPermissionDates,
    );
  });

  final tPermission = PhotoPermission(
    uid: 'perm123',
    organizationUID: 'org123',
    companyUID: 'comp123',
    companyName: 'Test Company',
    companyCode: 99,
    branchIds: const ['b1', 'b2'],
    branchNames: const ['Branch 1', 'Branch 2'],
    startDate: DateTime(2026, 1, 1),
    endDate: DateTime(2026, 12, 31),
    status: 'pending',
    requestedBy: 'user1',
    isSupervisorEnabled: true,
    createdAt: DateTime(2026, 1, 1),
    updatedAt: DateTime(2026, 1, 1),
  );

  test('initial state should be PhotoPermissionInitial', () {
    expect(bloc.state, equals(PhotoPermissionInitial()));
  });

  group('RequestPermissionRequested', () {
    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'should emit [PhotoPermissionRequestInProgress, PermissionActionSuccess] when requesting permission succeeds',
      build: () {
        when(
          () => mockRequestPhotoPermission(any()),
        ).thenAnswer((_) async => Right(tPermission));
        return bloc;
      },
      act: (bloc) => bloc.add(
        RequestPermissionRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          companyName: 'Test Company',
          companyCode: 99,
          branchIds: const ['b1', 'b2'],
          branchNames: const ['Branch 1', 'Branch 2'],
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          requestedBy: 'user1',
        ),
      ),
      expect: () => [
        PhotoPermissionRequestInProgress(),
        // TAS-856: no text from the bloc (no «marketing» line); the
        // screens show their own translated photoReqSent.
        PermissionActionSuccess(
          permission: tPermission,
          result: PhotoPermissionActionResult.requested,
        ),
      ],
    );

    // TAS-856: an existing permission reaches the screens as a flag, not
    // as Arabic text.
    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'an existing permission emits PhotoPermissionError with alreadyExists',
      build: () {
        when(
          () => mockRequestPhotoPermission(any()),
        ).thenAnswer((_) async => const Left(PhotoPermissionExistsFailure()));
        return bloc;
      },
      act: (bloc) => bloc.add(
        RequestPermissionRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          companyName: 'Test Company',
          companyCode: 99,
          branchIds: const ['b1'],
          branchNames: const ['Branch 1'],
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          requestedBy: 'user1',
        ),
      ),
      expect: () => [
        PhotoPermissionRequestInProgress(),
        const PhotoPermissionError(
          message: kPhotoPermissionExistsCode,
          alreadyExists: true,
        ),
      ],
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      // TAS-978: a refused request is an action failure (a snackbar over
      // the list), not a PhotoPermissionError (the full error view).
      'should emit [PhotoPermissionRequestInProgress, PhotoPermissionActionFailure] when requesting permission fails',
      build: () {
        when(
          () => mockRequestPhotoPermission(any()),
        ).thenAnswer((_) async => const Left(ServerFailure('Server Error')));
        return bloc;
      },
      act: (bloc) => bloc.add(
        RequestPermissionRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          companyName: 'Test Company',
          companyCode: 99,
          branchIds: const ['b1', 'b2'],
          branchNames: const ['Branch 1', 'Branch 2'],
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          requestedBy: 'user1',
        ),
      ),
      expect: () => [
        PhotoPermissionRequestInProgress(),
        const PhotoPermissionActionFailure(
          message: 'Server Error',
          action: PhotoPermissionActionResult.requested,
        ),
      ],
    );

    // TAS-978: offline, the failure carries the reason so the screens show
    // the network line in the app language; the Arabic text is kept.
    for (final reason in ServerUnreachableReason.values) {
      blocTest<PhotoPermissionBloc, PhotoPermissionState>(
        'a request that did not reach the server (${reason.name}) is an '
        'action failure with the reason',
        build: () {
          when(() => mockRequestPhotoPermission(any())).thenAnswer(
            (_) async => Left(ServerUnreachableFailure('نص', reason: reason)),
          );
          return bloc;
        },
        act: (bloc) => bloc.add(
          RequestPermissionRequested(
            organizationUID: 'org123',
            companyUID: 'comp123',
            companyName: 'Test Company',
            branchIds: const ['b1'],
            branchNames: const ['Branch 1'],
            startDate: DateTime(2026, 1, 1),
            endDate: DateTime(2026, 12, 31),
            requestedBy: 'user1',
          ),
        ),
        expect: () => [
          PhotoPermissionRequestInProgress(),
          PhotoPermissionActionFailure(
            message: 'نص',
            action: PhotoPermissionActionResult.requested,
            unreachable: reason,
          ),
        ],
      );
    }

    // TAS-978: two failures in a row with the same text both reach the
    // listener (the in-progress state sits between them).
    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'two offline failures in a row emit the failure twice',
      build: () {
        when(() => mockRequestPhotoPermission(any())).thenAnswer(
          (_) async => const Left(
            ServerUnreachableFailure(
              'نص',
              reason: ServerUnreachableReason.network,
            ),
          ),
        );
        return bloc;
      },
      act: (bloc) async {
        final event = RequestPermissionRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          companyName: 'Test Company',
          branchIds: const ['b1'],
          branchNames: const ['Branch 1'],
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          requestedBy: 'user1',
        );
        bloc.add(event);
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(event);
      },
      wait: const Duration(milliseconds: 60),
      expect: () => [
        PhotoPermissionRequestInProgress(),
        isA<PhotoPermissionActionFailure>(),
        PhotoPermissionRequestInProgress(),
        isA<PhotoPermissionActionFailure>(),
      ],
    );

    // TAS-905: two taps before the first request answers send one request.
    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'a second tap while a request is running is dropped (droppable)',
      build: () {
        final gate = Completer<void>();
        Future<void>.delayed(const Duration(milliseconds: 50), gate.complete);
        when(() => mockRequestPhotoPermission(any())).thenAnswer((_) async {
          await gate.future;
          return Right(tPermission);
        });
        return bloc;
      },
      act: (bloc) {
        final event = RequestPermissionRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          companyName: 'Test Company',
          branchIds: const ['b1'],
          branchNames: const ['Branch 1'],
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          requestedBy: 'user1',
        );
        bloc
          ..add(event)
          ..add(event);
      },
      wait: const Duration(milliseconds: 120),
      verify: (_) {
        verify(() => mockRequestPhotoPermission(any())).called(1);
      },
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'deleting a photo permission succeeds: only the action success (TAS-1065)',
      build: () {
        when(
          () => mockDeletePhotoPermission(any()),
        ).thenAnswer((_) async => const Right(null));
        return bloc;
      },
      act: (bloc) => bloc.add(
        const DeletePhotoPermissionRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          permissionId: 'perm123',
        ),
      ),
      // TAS-1065: no PhotoPermissionLoading: the list stays on screen.
      expect: () => [
        const PhotoPermissionActionSuccess(
          result: PhotoPermissionActionResult.permissionDeleted,
        ),
      ],
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'deleting a photo permission fails: only an action failure that names it (TAS-1065)',
      build: () {
        when(() => mockDeletePhotoPermission(any())).thenAnswer(
          (_) async => const Left(ServerFailure('Failed to delete')),
        );
        return bloc;
      },
      act: (bloc) => bloc.add(
        const DeletePhotoPermissionRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          permissionId: 'perm123',
        ),
      ),
      expect: () => [
        const PhotoPermissionActionFailure(
          message: 'Failed to delete',
          action: PhotoPermissionActionResult.permissionDeleted,
        ),
      ],
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'should emit [PhotoPermissionLoading, PhotoPermissionActionSuccess] when updating permission dates succeeds',
      build: () {
        when(
          () => mockUpdatePhotoPermissionDates(any()),
        ).thenAnswer((_) async => const Right(null));
        return bloc;
      },
      act: (bloc) => bloc.add(
        UpdatePhotoPermissionDatesRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          permissionId: 'perm123',
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 2, 1),
        ),
      ),
      expect: () => [
        PhotoPermissionLoading(),
        const PhotoPermissionActionSuccess(
          result: PhotoPermissionActionResult.datesUpdated,
        ),
      ],
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'should emit [PhotoPermissionLoading, PhotoPermissionActionFailure] when updating permission dates fails',
      build: () {
        when(() => mockUpdatePhotoPermissionDates(any())).thenAnswer(
          (_) async => const Left(ServerFailure('Failed to update dates')),
        );
        return bloc;
      },
      act: (bloc) => bloc.add(
        UpdatePhotoPermissionDatesRequested(
          organizationUID: 'org123',
          companyUID: 'comp123',
          permissionId: 'perm123',
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 2, 1),
        ),
      ),
      expect: () => [
        PhotoPermissionLoading(),
        const PhotoPermissionActionFailure(message: 'Failed to update dates'),
      ],
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'should emit [PhotoPermissionLoading, CapturedPhotosLoaded] when LoadCompanyCapturedPhotosRequested succeeds with branchName and limit',
      build: () {
        when(
          () => mockGetCompanyCapturedPhotos(any()),
        ).thenAnswer((_) async => const Right([]));
        return bloc;
      },
      act: (bloc) => bloc.add(
        const LoadCompanyCapturedPhotosRequested(
          companyUID: 'comp123',
          branchName: 'Gardenia',
          limit: 20,
        ),
      ),
      expect: () => [
        PhotoPermissionLoading(),
        const CapturedPhotosLoaded(photos: []),
      ],
      verify: (_) {
        verify(
          () => mockGetCompanyCapturedPhotos(
            const GetCompanyCapturedPhotosParams(
              companyUID: 'comp123',
              branchName: 'Gardenia',
              limit: 20,
            ),
          ),
        ).called(1);
      },
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'should deduplicate permissions with identical companyUID and uid on LoadPermissionsRequested',
      setUp: () {
        SharedPreferences.setMockInitialValues({});
      },
      build: () {
        when(
          () => mockGetPhotoPermissions(any()),
        ).thenAnswer((_) async => Right([tPermission, tPermission]));
        return bloc;
      },
      act: (bloc) => bloc.add(
        const LoadPermissionsRequested(
          organizationUID: 'org_dedup',
          companyUID: 'comp123',
        ),
      ),
      expect: () => [
        PhotoPermissionLoading(),
        PhotoPermissionsLoaded(permissions: [tPermission]),
      ],
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'should emit cached permissions immediately without PhotoPermissionLoading on subsequent LoadPermissionsRequested (Stale-While-Revalidate)',
      setUp: () {
        SharedPreferences.setMockInitialValues({});
      },
      build: () {
        final updatedPermission = PhotoPermission(
          uid: 'perm123',
          organizationUID: 'org_swr',
          companyUID: 'comp123',
          companyName: 'Updated Company',
          companyCode: 99,
          branchIds: const ['b1', 'b2'],
          branchNames: const ['Branch 1', 'Branch 2'],
          startDate: DateTime(2026, 1, 1),
          endDate: DateTime(2026, 12, 31),
          status: 'approved',
          requestedBy: 'user1',
          isSupervisorEnabled: true,
          createdAt: DateTime(2026, 1, 1),
          updatedAt: DateTime(2026, 1, 2),
        );
        var callCount = 0;
        when(() => mockGetPhotoPermissions(any())).thenAnswer((_) async {
          callCount++;
          return Right(callCount == 1 ? [tPermission] : [updatedPermission]);
        });
        return bloc;
      },
      act: (bloc) async {
        bloc.add(
          const LoadPermissionsRequested(
            organizationUID: 'org_swr',
            companyUID: 'comp123',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(
          const LoadPermissionsRequested(
            organizationUID: 'org_swr',
            companyUID: 'comp123',
          ),
        );
      },
      expect: () => [
        PhotoPermissionLoading(),
        PhotoPermissionsLoaded(permissions: [tPermission]),
        PhotoPermissionsLoaded(
          permissions: [
            PhotoPermission(
              uid: 'perm123',
              organizationUID: 'org_swr',
              companyUID: 'comp123',
              companyName: 'Updated Company',
              companyCode: 99,
              branchIds: const ['b1', 'b2'],
              branchNames: const ['Branch 1', 'Branch 2'],
              startDate: DateTime(2026, 1, 1),
              endDate: DateTime(2026, 12, 31),
              status: 'approved',
              requestedBy: 'user1',
              isSupervisorEnabled: true,
              createdAt: DateTime(2026, 1, 1),
              updatedAt: DateTime(2026, 1, 2),
            ),
          ],
        ),
      ],
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'should optimistically update cached permission dates on UpdatePhotoPermissionDatesRequested so subsequent LoadPermissionsRequested emits updated dates immediately',
      setUp: () {
        SharedPreferences.setMockInitialValues({});
      },
      build: () {
        var callCount = 0;
        when(() => mockGetPhotoPermissions(any())).thenAnswer((_) async {
          callCount++;
          if (callCount == 1) {
            return Right([tPermission]);
          }
          // Simulate slow network on second load so 0ms cache emit is distinct
          await Future<void>.delayed(const Duration(milliseconds: 30));
          return Right([
            PhotoPermission(
              uid: tPermission.uid,
              organizationUID: tPermission.organizationUID,
              companyUID: tPermission.companyUID,
              companyName: tPermission.companyName,
              companyCode: tPermission.companyCode,
              branchIds: tPermission.branchIds,
              branchNames: tPermission.branchNames,
              startDate: DateTime(2026, 3, 1),
              endDate: DateTime(2026, 4, 1),
              status: tPermission.status,
              requestedBy: tPermission.requestedBy,
              isSupervisorEnabled: tPermission.isSupervisorEnabled,
              createdAt: tPermission.createdAt,
              updatedAt: tPermission.updatedAt,
            ),
          ]);
        });
        when(
          () => mockUpdatePhotoPermissionDates(any()),
        ).thenAnswer((_) async => const Right(null));
        return bloc;
      },
      act: (bloc) async {
        bloc.add(
          const LoadPermissionsRequested(
            organizationUID: 'org_dates_cache',
            companyUID: 'comp123',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(
          UpdatePhotoPermissionDatesRequested(
            organizationUID: 'org123',
            companyUID: 'comp123',
            permissionId: 'perm123',
            startDate: DateTime(2026, 3, 1),
            endDate: DateTime(2026, 4, 1),
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(
          const LoadPermissionsRequested(
            organizationUID: 'org_dates_cache',
            companyUID: 'comp123',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 50));
      },
      verify: (bloc) {
        final state = bloc.state;
        expect(state, isA<PhotoPermissionsLoaded>());
        final loaded = state as PhotoPermissionsLoaded;
        expect(loaded.permissions.first.startDate, DateTime(2026, 3, 1));
        expect(loaded.permissions.first.endDate, DateTime(2026, 4, 1));
      },
    );

    blocTest<PhotoPermissionBloc, PhotoPermissionState>(
      'should optimistically update cached permission branches on UpdatePhotoPermissionBranchesRequested',
      setUp: () {
        SharedPreferences.setMockInitialValues({});
      },
      build: () {
        when(
          () => mockGetPhotoPermissions(any()),
        ).thenAnswer((_) async => Right([tPermission]));
        when(
          () => mockUpdatePhotoPermissionBranches(any()),
        ).thenAnswer((_) async => const Right(null));
        return bloc;
      },
      act: (bloc) async {
        bloc.add(
          const LoadPermissionsRequested(
            organizationUID: 'org_branches_cache',
            companyUID: 'comp123',
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
        bloc.add(
          const UpdatePhotoPermissionBranchesRequested(
            organizationUID: 'org123',
            companyUID: 'comp123',
            permissionId: 'perm123',
            branchIds: ['b1', 'b2', 'b3'],
            branchNames: ['Branch 1', 'Branch 2', 'Branch 3'],
          ),
        );
        await Future<void>.delayed(const Duration(milliseconds: 20));
      },
      expect: () => [
        PhotoPermissionLoading(),
        PhotoPermissionsLoaded(permissions: [tPermission]),
        PhotoPermissionLoading(),
        const PhotoPermissionActionSuccess(
          result: PhotoPermissionActionResult.branchesUpdated,
        ),
      ],
    );
  });

  // TAS-467 (5.4): a photo that could neither be uploaded nor saved on the
  // phone is reported, not swallowed, and handed back to the camera.
  group('batch upload, partial failure (TAS-467)', () {
    setUp(() {
      if (GetIt.I.isRegistered<PhotoOfflineDataSource>()) {
        GetIt.I.unregister<PhotoOfflineDataSource>();
      }
      GetIt.I.registerSingleton<PhotoOfflineDataSource>(
        _FailingOfflineSource(),
      );
    });
    tearDown(() => GetIt.I.unregister<PhotoOfflineDataSource>());

    UploadBatchPhotosRequested batch(List<File> files) =>
        UploadBatchPhotosRequested(
          organizationUID: 'org',
          companyUID: 'co',
          companyName: 'Co',
          permissionId: 'p',
          branchId: 'b',
          branchName: 'B',
          delegateUID: 'd',
          delegateName: 'D',
          shots: [
            for (final f in files)
              PhotoShot(
                file: f,
                capturedAt: DateTime.utc(2026, 11, 29),
                timeTrusted: true,
              ),
          ],
          comment: '',
        );

    test('one uploaded, one failed -> success with the failed file', () async {
      final ok = File('ok.jpg');
      final bad = File('bad.jpg');
      when(() => mockUploadCapturedPhoto(any())).thenAnswer((inv) async {
        final params =
            inv.positionalArguments.first as UploadCapturedPhotoParams;
        if (params.imageFile.path == bad.path) throw Exception('upload down');
        return Right(_FakePhoto());
      });
      final done = bloc.stream.firstWhere((s) => s is PhotoBatchUploadSuccess);
      bloc.add(batch([ok, bad]));
      final s = await done as PhotoBatchUploadSuccess;
      expect(s.uploadedCount, 1);
      expect(s.failedFiles.map((f) => f.path), ['bad.jpg']);
      expect(s.problemCode, isNotNull);
    });

    test('all failed -> error with the delegate message', () async {
      when(() => mockUploadCapturedPhoto(any())).thenThrow(Exception('down'));
      final done = bloc.stream.firstWhere((s) => s is PhotoPermissionError);
      bloc.add(batch([File('a.jpg')]));
      final s = await done as PhotoPermissionError;
      expect(s.problem?.problem, DelegateMessage.photoUploadFailed);
      // TAS-467 review: the problem number reaches the delegate.
      expect(s.problem?.args['code'], isNotNull);
      expect(s.problem?.args['code'], isNot('-'));
    });
  });

  // TAS-537: each photo carries the moment it was taken and whether its
  // stamp failed, on the direct upload and in the offline queue.
  group('batch upload keeps capture time and watermark flag (TAS-537)', () {
    late _RecordingOfflineSource queue;
    final t1 = DateTime.utc(2026, 11, 29, 21, 50);
    final t2 = DateTime.utc(2026, 11, 29, 21, 55);

    setUp(() {
      queue = _RecordingOfflineSource();
      if (GetIt.I.isRegistered<PhotoOfflineDataSource>()) {
        GetIt.I.unregister<PhotoOfflineDataSource>();
      }
      GetIt.I.registerSingleton<PhotoOfflineDataSource>(queue);
    });
    tearDown(() => GetIt.I.unregister<PhotoOfflineDataSource>());

    UploadBatchPhotosRequested batch() => UploadBatchPhotosRequested(
      organizationUID: 'org',
      companyUID: 'co',
      permissionId: 'p',
      branchId: 'b',
      branchName: 'B',
      delegateUID: 'd',
      delegateName: 'D',
      shots: [
        // TAS-556: one trusted capture time and one not.
        PhotoShot(
          file: File('a.jpg'),
          capturedAt: t1,
          timeTrusted: true,
          // TAS-1149: one photo with a position and one without.
          geo: const PhotoGeo(
            latitude: 30.1,
            longitude: 31.2,
            altitude: 20,
            accuracy: 8,
            isMocked: true,
          ),
        ),
        PhotoShot(
          file: File('b.jpg'),
          capturedAt: t2,
          timeTrusted: false,
          watermarkFailed: true,
        ),
      ],
      comment: '',
    );

    test('online: each upload gets its own capture time and flag', () async {
      final sent = <UploadCapturedPhotoParams>[];
      when(() => mockUploadCapturedPhoto(any())).thenAnswer((inv) async {
        sent.add(inv.positionalArguments.first as UploadCapturedPhotoParams);
        return Right(_FakePhoto());
      });
      final done = bloc.stream.firstWhere((s) => s is PhotoBatchUploadSuccess);
      bloc.add(batch());
      await done;
      expect(sent.map((p) => p.capturedAt), [t1, t2]);
      expect(sent.map((p) => p.watermarkFailed), [false, true]);
      expect(sent.map((p) => p.timeTrusted), [true, false], reason: 'TAS-556');
      // TAS-1149: each upload and each queue row has its own position.
      expect(sent.map((p) => (p.latitude, p.longitude)), [
        (30.1, 31.2),
        (0, 0),
      ]);
      expect(sent.map((p) => p.altitude), [20, null]);
      expect(sent.map((p) => p.locationAccuracy), [8, null]);
      expect(sent.map((p) => p.locationMocked), [true, false]);
      expect(queue.rows, isEmpty);
    });

    test(
      'offline: each queued row keeps capturedAtMs and watermarkFailed',
      () async {
        when(
          () => mockUploadCapturedPhoto(any()),
        ).thenThrow(const SocketException('offline'));
        final done = bloc.stream.firstWhere(
          (s) => s is PhotoBatchUploadSuccess,
        );
        bloc.add(batch());
        final s = await done as PhotoBatchUploadSuccess;
        expect(s.isOffline, isTrue);
        expect(queue.rows.map((r) => r['capturedAtMs']), [
          t1.millisecondsSinceEpoch,
          t2.millisecondsSinceEpoch,
        ]);
        expect(queue.rows.map((r) => r['watermarkFailed']), [0, 1]);
        // TAS-1149
        expect(queue.rows.map((r) => r['latitude']), [30.1, null]);
        expect(queue.rows.map((r) => r['longitude']), [31.2, null]);
        expect(queue.rows.map((r) => r['altitude']), [20, null]);
        expect(queue.rows.map((r) => r['locationAccuracy']), [8, null]);
        expect(queue.rows.map((r) => r['locationMocked']), [1, 0]);
        expect(queue.rows.map((r) => r['timeTrusted']), [
          1,
          0,
        ], reason: 'TAS-556');
        expect(
          queue.rows.every((r) => r['timestamp'] is int),
          isTrue,
          reason: 'queue time is still kept for ordering',
        );
      },
    );

    // TAS-554: the online try and the queue use the same fixed id per photo.
    test(
      'online Left: the queued row keeps the id the upload was sent with',
      () async {
        var made = 0;
        final idBloc = PhotoPermissionBloc(
          requestPhotoPermission: mockRequestPhotoPermission,
          approvePhotoPermission: mockApprovePhotoPermission,
          togglePhotoPermission: mockTogglePhotoPermission,
          getPhotoPermissions: mockGetPhotoPermissions,
          getOngoingPhotoPermissions: mockGetOngoingPhotoPermissions,
          uploadCapturedPhoto: mockUploadCapturedPhoto,
          getCapturedPhotos: mockGetCapturedPhotos,
          getDelegateCapturedPhotos: mockGetDelegateCapturedPhotos,
          getCompanyCapturedPhotos: mockGetCompanyCapturedPhotos,
          deleteCapturedPhoto: mockDeleteCapturedPhoto,
          deletePhotoPermission: mockDeletePhotoPermission,
          updatePhotoPermissionBranches: mockUpdatePhotoPermissionBranches,
          updatePhotoPermissionDates: mockUpdatePhotoPermissionDates,
          newPhotoId: () => 'uuid-${++made}',
        );
        addTearDown(idBloc.close);
        final sent = <UploadCapturedPhotoParams>[];
        when(() => mockUploadCapturedPhoto(any())).thenAnswer((inv) async {
          sent.add(inv.positionalArguments.first as UploadCapturedPhotoParams);
          return const Left(ServerFailure('permission-denied'));
        });
        final done = idBloc.stream.firstWhere(
          (s) => s is PhotoBatchUploadSuccess,
        );
        idBloc.add(batch());
        await done;
        expect(sent.map((p) => p.photoId), [
          'uuid-1',
          'uuid-2',
        ], reason: 'one id per photo');
        expect(queue.rows.map((r) => r['photoId']), [
          'uuid-1',
          'uuid-2',
        ], reason: 'the queue retries with the same id, no second file or doc');
      },
    );

    // TAS-629: the row is in the queue before the online try, and the try
    // never blocks the screen for ever.
    PhotoPermissionBloc timedBloc(Duration timeout) => PhotoPermissionBloc(
      requestPhotoPermission: mockRequestPhotoPermission,
      approvePhotoPermission: mockApprovePhotoPermission,
      togglePhotoPermission: mockTogglePhotoPermission,
      getPhotoPermissions: mockGetPhotoPermissions,
      getOngoingPhotoPermissions: mockGetOngoingPhotoPermissions,
      uploadCapturedPhoto: mockUploadCapturedPhoto,
      getCapturedPhotos: mockGetCapturedPhotos,
      getDelegateCapturedPhotos: mockGetDelegateCapturedPhotos,
      getCompanyCapturedPhotos: mockGetCompanyCapturedPhotos,
      deleteCapturedPhoto: mockDeleteCapturedPhoto,
      deletePhotoPermission: mockDeletePhotoPermission,
      updatePhotoPermissionBranches: mockUpdatePhotoPermissionBranches,
      updatePhotoPermissionDates: mockUpdatePhotoPermissionDates,
      onlineTryTimeout: timeout,
    );

    test(
      'TAS-629: the row is queued (and claimed) before the online try; success removes it',
      () async {
        final queuedAtCall = <String?>[];
        when(() => mockUploadCapturedPhoto(any())).thenAnswer((inv) async {
          final p = inv.positionalArguments.first as UploadCapturedPhotoParams;
          queuedAtCall.add(
            queue.rows.where((r) => r['photoId'] == p.photoId).isEmpty
                ? null
                : p.photoId,
          );
          expect(queue.rows.last['claimedUntilMs'], isA<int>());
          expect(
            queue.rows.last['claimedBy'],
            'fg',
            reason: 'TAS-643: held by the open app',
          );
          return Right(_FakePhoto());
        });
        final done = bloc.stream.firstWhere(
          (s) => s is PhotoBatchUploadSuccess,
        );
        bloc.add(batch());
        final s = await done as PhotoBatchUploadSuccess;
        expect(
          queuedAtCall.every((id) => id != null),
          isTrue,
          reason: 'saved before the try',
        );
        expect(s.isOffline, isFalse);
        expect(queue.rows, isEmpty, reason: 'each success removed its own row');
      },
    );

    test(
      'TAS-629: an online try that never returns ends after the timeout, photo stays queued',
      () async {
        final b = timedBloc(const Duration(milliseconds: 50));
        addTearDown(b.close);
        when(
          () => mockUploadCapturedPhoto(any()),
        ).thenAnswer((_) => Completer<Either<Failure, CapturedPhoto>>().future);
        final done = b.stream.firstWhere((s) => s is PhotoBatchUploadSuccess);
        b.add(batch());
        final s =
            await done.timeout(const Duration(seconds: 5))
                as PhotoBatchUploadSuccess;
        expect(
          s.isOffline,
          isTrue,
          reason: 'the screen says saved, will upload later',
        );
        expect(queue.rows, hasLength(2));
      },
    );

    test(
      'TAS-629: reports show a written photo once even if its row is still queued',
      () async {
        CapturedPhotoModel photo(String uid, String path) => CapturedPhotoModel(
          uid: uid,
          permissionId: 'p',
          organizationUID: 'org',
          companyUID: 'co',
          branchId: 'b',
          branchName: 'B',
          delegateUID: 'd',
          delegateName: 'D',
          photoUrl: path,
          comment: '',
          latitude: 0,
          longitude: 0,
          capturedAt: t1,
        );
        queue.rows.addAll([
          {
            'id': 7,
            'delegateUID': 'd',
            'permissionId': 'p',
            'organizationUID': 'org',
            'companyUID': 'co',
            'branchId': 'b',
            'branchName': 'B',
            'delegateName': 'D',
            'imagePath': '/q/written.jpg',
            'timestamp': 1,
            'photoId': 'uuid-written',
          },
          {
            'id': 8,
            'delegateUID': 'd',
            'permissionId': 'p',
            'organizationUID': 'org',
            'companyUID': 'co',
            'branchId': 'b',
            'branchName': 'B',
            'delegateName': 'D',
            'imagePath': '/q/waiting.jpg',
            'timestamp': 2,
            'photoId': 'uuid-waiting',
          },
        ]);
        when(() => mockGetDelegateCapturedPhotos(any())).thenAnswer(
          (_) async => Right([photo('uuid-written', 'organizations/o/x.jpg')]),
        );
        final done = bloc.stream.firstWhere((s) => s is CapturedPhotosLoaded);
        bloc.add(const LoadDelegateCapturedPhotosRequested(delegateUID: 'd'));
        final s = await done as CapturedPhotosLoaded;
        expect(
          s.photos.map((p) => p.uid),
          unorderedEquals(['uuid-written', 'pending_8']),
        );
      },
    );

    test(
      'TAS-641: after one timeout, the rest of the batch goes straight to the queue',
      () async {
        final b = timedBloc(const Duration(milliseconds: 50));
        addTearDown(b.close);
        var tries = 0;
        when(() => mockUploadCapturedPhoto(any())).thenAnswer((_) {
          tries++;
          return Completer<Either<Failure, CapturedPhoto>>().future;
        });
        final done = b.stream.firstWhere((s) => s is PhotoBatchUploadSuccess);
        b.add(batch());
        final s =
            await done.timeout(const Duration(seconds: 5))
                as PhotoBatchUploadSuccess;
        expect(
          tries,
          1,
          reason: 'the second photo did not start another upload',
        );
        expect(s.isOffline, isTrue);
        expect(queue.rows, hasLength(2));
        expect(queue.rows.first['claimedUntilMs'], isA<int>());
        expect(
          queue.rows.last['claimedUntilMs'],
          isA<int>(),
          reason: 'TAS-641 review: claimed too, the background stays off it',
        );
      },
    );

    test('TAS-641: the claim outlives the longest put', () {
      expect(
        kPhotoOnlineClaim > kPhotoPutMaxDuration + kPhotoMetadataCap,
        isTrue,
      );
    });

    // TAS-645: the sync after a batch is requested, so it is not lost when
    // a sync is already running.
    test('TAS-645: the batch asks for a sync (not a direct run)', () async {
      final sync = _CountingSync(queue);
      if (GetIt.I.isRegistered<SyncManager>())
        GetIt.I.unregister<SyncManager>();
      GetIt.I.registerSingleton<SyncManager>(sync);
      addTearDown(() => GetIt.I.unregister<SyncManager>());
      when(
        () => mockUploadCapturedPhoto(any()),
      ).thenThrow(const SocketException('offline'));
      final done = bloc.stream.firstWhere((s) => s is PhotoBatchUploadSuccess);
      bloc.add(batch());
      await done;
      expect(sync.requests, 1);
      expect(sync.directRuns, 0);
    });

    test(
      'TAS-629: a try that succeeds after the timeout removes its row',
      () async {
        final b = timedBloc(const Duration(milliseconds: 50));
        addTearDown(b.close);
        final late = Completer<Either<Failure, CapturedPhoto>>();
        when(
          () => mockUploadCapturedPhoto(any()),
        ).thenAnswer((_) => late.future);
        final done = b.stream.firstWhere((s) => s is PhotoBatchUploadSuccess);
        b.add(batch());
        await done.timeout(const Duration(seconds: 5));
        expect(queue.rows, hasLength(2));
        late.complete(Right(_FakePhoto()));
        await Future<void>.delayed(const Duration(milliseconds: 20));
        // TAS-641: only the first photo tried online (the second went straight
        // to the queue); the late success removes the first row only.
        expect(queue.rows, hasLength(1));
      },
    );
  });
}

class _RecordingOfflineSource implements PhotoOfflineDataSource {
  final rows = <Map<String, dynamic>>[];

  @override
  Future<String> saveImageToPersistentDirectory(File imageFile) async =>
      imageFile.path;

  var _nextId = 0;

  @override
  Future<int> savePendingPhoto(Map<String, dynamic> photoData) async {
    final id = ++_nextId;
    rows.add({...photoData, 'id': id});
    return id;
  }

  @override
  Future<void> deletePendingPhoto(int id) async =>
      rows.removeWhere((r) => r['id'] == id);

  @override
  Future<List<Map<String, dynamic>>> getPendingPhotos() async => rows;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FailingOfflineSource implements PhotoOfflineDataSource {
  @override
  Future<String> saveImageToPersistentDirectory(File imageFile) async =>
      throw const FileSystemException('disk full');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePhoto extends Fake implements CapturedPhoto {}

/// TAS-645: records how the bloc asks for a sync.
class _CountingSync extends SyncManager {
  _CountingSync(PhotoOfflineDataSource queue)
    : super(
        offlineDataSource: queue,
        remoteDataSource: _NoRemote(),
        isBackground: true,
        selfIds: () => <String>{},
      );

  int requests = 0;
  int directRuns = 0;

  @override
  Future<void> requestSync() async => requests++;

  @override
  Future<void> syncPendingPhotos({DateTime? deadline}) async => directRuns++;

  @override
  Future<void> refreshPendingCount() async {}
}

class _NoRemote extends Fake implements PhotoPermissionRemoteDataSource {}
