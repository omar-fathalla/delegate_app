import 'dart:async';

import 'package:dartz/dartz.dart';
import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:delegate_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:flutter_test/flutter_test.dart';

class MockAuthRemoteDataSource implements AuthRemoteDataSource {
  Future<List<DelegateModel>> Function(String)? getDelegatesByPhoneStub;
  String? lastPhoneNumber;
  int callCount = 0;

  List<DelegateModel> refreshResult = const [];
  bool refreshFromServer = true;
  Set<String>? refreshAllowedIds;

  @override
  Future<DelegateProfilesRead> refreshDelegateProfiles(
    String phoneNumber,
  ) async => DelegateProfilesRead(
    delegates: refreshResult,
    fromServer: refreshFromServer,
    allowedIds: refreshAllowedIds,
  );

  @override
  Future<List<DelegateModel>> getDelegatesByPhone(String phoneNumber) {
    callCount++;
    lastPhoneNumber = phoneNumber;
    if (getDelegatesByPhoneStub != null) {
      return getDelegatesByPhoneStub!(phoneNumber);
    }
    throw UnimplementedError();
  }

  Future<bool> Function(String, String)? verifyAdminPasswordStub;

  @override
  Future<bool> verifyAdminPassword(String email, String password) async {
    if (verifyAdminPasswordStub != null) {
      return verifyAdminPasswordStub!(email, password);
    }
    return false;
  }

  @override
  Future<bool> verifyPhonePassword(String phone, String password) async {
    return false;
  }

  @override
  Future<List<DelegateModel>> loginDelegate({
    required String phoneNumber,
    required String nationalId,
  }) async {
    throw UnimplementedError();
  }

  int signOutCount = 0;
  Object? signOutError;

  @override
  Future<void> signOut() async {
    signOutCount++;
    final error = signOutError;
    if (error != null) throw error;
  }
}

class MockAuthLocalDataSource implements AuthLocalDataSource {
  DelegateModel? cachedDelegate;
  List<DelegateModel> cachedAllDelegates = [];
  int cacheCallCount = 0;
  int cacheAllCallCount = 0;
  int clearCallCount = 0;

  @override
  Future<void> refreshCachedDelegateData(
    DelegateModel delegate, {
    bool samePersonOnly = true,
  }) async {}

  @override
  Future<void> cacheDelegateData(DelegateModel delegate) async {
    cacheCallCount++;
    cachedDelegate = delegate;
  }

  @override
  DelegateModel? getCachedDelegateData() {
    return cachedDelegate;
  }

  @override
  Future<void> clearCachedData() async {
    clearCallCount++;
    cachedDelegate = null;
    cachedAllDelegates = [];
  }

  @override
  Future<void> cacheAllDelegatesData(List<DelegateModel> delegates) async {
    cacheAllCallCount++;
    cachedAllDelegates = delegates;
  }

  @override
  List<DelegateModel> getCachedAllDelegatesData() {
    return cachedAllDelegates;
  }

  // TAS-946: not used by the repository.
  @override
  Future<void> refreshCachedAllDelegatesData(
    List<DelegateModel> delegates,
  ) async {}

  @override
  void forgetUnsavedAllDelegates() {}
}

void main() {
  late AuthRepositoryImpl repository;
  late MockAuthRemoteDataSource mockRemoteDataSource;
  late MockAuthLocalDataSource mockLocalDataSource;

  setUp(() {
    mockRemoteDataSource = MockAuthRemoteDataSource();
    mockLocalDataSource = MockAuthLocalDataSource();
    repository = AuthRepositoryImpl(
      remoteDataSource: mockRemoteDataSource,
      localDataSource: mockLocalDataSource,
    );
  });

  const tPhoneNumber = '01000000000';
  final tDelegateModel = DelegateModel(
    uid: '1',
    firstName: 'أحمد',
    middleName: 'محمد',
    lastName: 'علي',
    fullName: 'أحمد محمد علي',
    nationalityID: '12345678901234',
    motherName: 'منى',
    city: 'القاهرة',
    phoneNumber: tPhoneNumber,
    gender: DelegateGender.male,
    position: DelegatePosition.promoter,
    birthDate: DateTime(1995, 1, 1),
    organizationUID: 'org1',
    organizationName: 'منظمة تسهيل',
    companyUID: 'comp1',
    companyName: 'شركة تسهيل',
    status: DelegateStatus.active,
    delegatePublicId: 'DEL-001',
    allReceiptCodes: const [],
    createdAt: DateTime(2024, 1, 1),
    createdBy: 'admin',
    hasPendingUpdate: false,
    isDeductedFromCompany: false,
    isPrinted: false,
    isProfileComplete: true,
    numberOfDocuments: 0,
    paymentAmount: 0,
    version: 1,
    documents: const [],
  );

  // TAS-272: a delegate refreshes its own chains (staff lookup returned none).
  group('refreshDelegateProfiles', () {
    test(
      'returns the delegate copies, without suspended / rejected ones',
      () async {
        final suspended = tDelegateModel.copyWith(
          uid: '2',
          organizationUID: 'org2',
          status: DelegateStatus.suspended,
        );
        final rejected = tDelegateModel.copyWith(
          uid: '3',
          organizationUID: 'org3',
          status: DelegateStatus.rejected,
        );
        final other = tDelegateModel.copyWith(
          uid: '4',
          organizationUID: 'org4',
        );
        mockRemoteDataSource.refreshResult = [
          tDelegateModel,
          suspended,
          rejected,
          other,
        ];
        final result = await repository.refreshDelegateProfiles(tPhoneNumber);
        result.fold(
          (l) => fail('Should be right'),
          (r) => expect(r.delegates.map((d) => d.uid), ['1', '4']),
        );
      },
    );

    // TAS-681: where the copies came from reaches the screen.
    test('passes on fromServer and the ids sign-in allowed', () async {
      mockRemoteDataSource
        ..refreshResult = [tDelegateModel]
        ..refreshFromServer = false
        ..refreshAllowedIds = {'1', '9'};
      final result = await repository.refreshDelegateProfiles(tPhoneNumber);
      result.fold((l) => fail('Should be right'), (r) {
        expect(r.fromServer, isFalse);
        expect(r.allowedIds, {'1', '9'});
      });
    });

    test('an empty refresh is a valid empty list (not a failure)', () async {
      mockRemoteDataSource.refreshResult = const [];
      final result = await repository.refreshDelegateProfiles(tPhoneNumber);
      expect(result.isRight(), isTrue);
    });
  });

  group('getDelegatesByPhone', () {
    test(
      'should return list of delegates when phone number is found',
      () async {
        // arrange
        mockRemoteDataSource.getDelegatesByPhoneStub = (_) async => [
          tDelegateModel,
        ];
        // act
        final result = await repository.getDelegatesByPhone(tPhoneNumber);
        // assert
        expect(mockRemoteDataSource.callCount, 1);
        expect(mockRemoteDataSource.lastPhoneNumber, tPhoneNumber);
        expect(result.isRight(), isTrue);
        result.fold(
          (l) => fail('Should be right'),
          (r) => expect(r, [tDelegateModel]),
        );
      },
    );

    test('should return AuthFailure when phone number is not found', () async {
      // arrange
      mockRemoteDataSource.getDelegatesByPhoneStub = (_) async => [];
      // act
      final result = await repository.getDelegatesByPhone(tPhoneNumber);
      // assert
      expect(mockRemoteDataSource.callCount, 1);
      expect(result, isA<Left<Failure, dynamic>>());
      final failure = (result as Left).value;
      expect(failure, isA<AuthFailure>());
    });

    test(
      'should return ServerFailure when data source throws ServerFailure',
      () async {
        // arrange
        const tFailure = ServerFailure('Server Error');
        mockRemoteDataSource.getDelegatesByPhoneStub = (_) => throw tFailure;
        // act
        final result = await repository.getDelegatesByPhone(tPhoneNumber);
        // assert
        expect(mockRemoteDataSource.callCount, 1);
        expect(result, equals(const Left(tFailure)));
      },
    );

    test(
      'unexpected exception: a short problem number, no raw text (TAS-449)',
      () async {
        // arrange
        mockRemoteDataSource.getDelegatesByPhoneStub = (_) =>
            throw Exception('Unexpected error');
        // act
        final result = await repository.getDelegatesByPhone(tPhoneNumber);
        // assert
        expect(result, isA<Left<Failure, dynamic>>());
        final failure = (result as Left).value;
        expect(failure, isA<AuthFailure>());
        expect((failure as AuthFailure).code, 'unexpected');
        expect(failure.message, matches(RegExp(r'^[A-Z2-9]{6}$')));
        expect(failure.message, isNot(contains('Unexpected error')));
      },
    );
  });

  group('cacheDelegate', () {
    test('should cache delegate data successfully', () async {
      final result = await repository.cacheDelegate(tDelegateModel);
      expect(result, equals(const Right(null)));
      expect(mockLocalDataSource.cacheCallCount, 1);
    });
  });

  group('getCachedDelegate', () {
    test('should return null when no cached data', () async {
      final result = await repository.getCachedDelegate();
      expect(result, equals(const Right(null)));
    });

    test('should return cached delegate when data exists', () async {
      mockLocalDataSource.cachedDelegate = tDelegateModel;
      final result = await repository.getCachedDelegate();
      result.fold(
        (failure) => fail('Should have returned Right'),
        (delegate) => expect(delegate, equals(tDelegateModel)),
      );
    });
  });

  group('clearCache', () {
    test('should clear cached data successfully', () async {
      final result = await repository.clearCache();
      expect(result, equals(const Right(null)));
      expect(mockLocalDataSource.clearCallCount, 1);
    });
  });

  group('logout', () {
    test(
      'signs out, clears push registration, and drops the cached delegate',
      () async {
        mockLocalDataSource.cachedDelegate = tDelegateModel;
        final clearedUsers = <String>[];
        final loggingOut = AuthRepositoryImpl(
          remoteDataSource: mockRemoteDataSource,
          localDataSource: mockLocalDataSource,
          clearPushRegistration: (userId) async {
            clearedUsers.add(userId);
          },
        );

        final result = await loggingOut.logout(userId: 'delegate-1');

        expect(result, const Right(null));
        expect(mockRemoteDataSource.signOutCount, 1);
        expect(clearedUsers, ['delegate-1']);
        expect(mockLocalDataSource.clearCallCount, 1);
        expect(mockLocalDataSource.cachedDelegate, isNull);
        expect(mockLocalDataSource.cachedAllDelegates, isEmpty);
      },
    );

    test('still clears local state when Firebase sign-out throws', () async {
      mockLocalDataSource.cachedDelegate = tDelegateModel;
      mockRemoteDataSource.signOutError = Exception('offline');
      var pushCalls = 0;
      final loggingOut = AuthRepositoryImpl(
        remoteDataSource: mockRemoteDataSource,
        localDataSource: mockLocalDataSource,
        clearPushRegistration: (_) async {
          pushCalls++;
          throw Exception('network');
        },
      );

      final result = await loggingOut.logout(userId: 'delegate-1');

      expect(result, const Right(null));
      expect(mockRemoteDataSource.signOutCount, 1);
      expect(pushCalls, 1);
      expect(mockLocalDataSource.clearCallCount, 1);
      expect(mockLocalDataSource.cachedDelegate, isNull);
    });

    test(
      'marks the cache reset first and runs it last (TAS-240, TAS-241)',
      () async {
        final order = <String>[];
        final loggingOut = AuthRepositoryImpl(
          remoteDataSource: mockRemoteDataSource,
          localDataSource: mockLocalDataSource,
          clearPushRegistration: (_) async => order.add('push'),
          markFirestoreCacheReset: () async => order.add(
            'mark:signOut=${mockRemoteDataSource.signOutCount}'
            ',clear=${mockLocalDataSource.clearCallCount}',
          ),
          runFirestoreCacheReset: () async => order.add(
            'run:signOut=${mockRemoteDataSource.signOutCount}'
            ',clear=${mockLocalDataSource.clearCallCount}',
          ),
        );

        await loggingOut.logout(userId: 'delegate-1');

        // Mark before the slow offline steps, so closing the app mid-logout
        // keeps it; run after sign-out, when the login screen is already up.
        expect(order, [
          'mark:signOut=0,clear=0',
          'push',
          'run:signOut=1,clear=1',
        ]);
      },
    );

    test(
      'marks the reset even when push cleanup never finishes (TAS-241)',
      () async {
        var marked = false;
        final loggingOut = AuthRepositoryImpl(
          remoteDataSource: mockRemoteDataSource,
          localDataSource: mockLocalDataSource,
          clearPushRegistration: (_) => Completer<void>().future,
          markFirestoreCacheReset: () async => marked = true,
        );

        unawaited(loggingOut.logout(userId: 'delegate-1'));
        await Future<void>.delayed(Duration.zero);

        expect(marked, isTrue);
      },
    );

    test(
      'a failing cache reset run does not fail the logout (TAS-240)',
      () async {
        final loggingOut = AuthRepositoryImpl(
          remoteDataSource: mockRemoteDataSource,
          localDataSource: mockLocalDataSource,
          runFirestoreCacheReset: () async => throw Exception('terminate'),
        );

        expect(
          await loggingOut.logout(userId: 'delegate-1'),
          const Right(null),
        );
      },
    );

    test('a failing reset mark does not fail the logout (TAS-76)', () async {
      final loggingOut = AuthRepositoryImpl(
        remoteDataSource: mockRemoteDataSource,
        localDataSource: mockLocalDataSource,
        markFirestoreCacheReset: () async => throw Exception('prefs'),
      );

      expect(await loggingOut.logout(userId: 'delegate-1'), const Right(null));
    });
  });
}
