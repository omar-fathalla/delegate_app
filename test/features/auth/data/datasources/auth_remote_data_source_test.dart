import 'package:delegate_app/core/error/failures.dart';
import 'package:delegate_app/features/auth/data/datasources/auth_remote_data_source.dart';
import 'package:delegate_app/features/auth/data/datasources/delegate_login_api.dart';
import 'package:delegate_app/features/profile/domain/entities/delegate.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';

class _EmailPasswordAuth extends MockFirebaseAuth {
  _EmailPasswordAuth({required this.acceptedPassword});

  final String acceptedPassword;
  final List<String> emails = [];
  final List<String> passwords = [];

  @override
  Future<UserCredential> signInWithEmailAndPassword({
    required String email,
    required String password,
  }) {
    emails.add(email);
    passwords.add(password);
    if (password != acceptedPassword) {
      throw FirebaseAuthException(code: 'wrong-password');
    }
    return super.signInWithEmailAndPassword(email: email, password: password);
  }
}

class _NoAnonymousAuth extends MockFirebaseAuth {
  @override
  Future<UserCredential> signInAnonymously() {
    throw StateError('delegate login must not sign in anonymously');
  }
}

class _FakeStaffLookup implements StaffPhoneLookupApi {
  _FakeStaffLookup(this.profile, {this.error});

  final StaffPhoneProfile? profile;
  final StaffPhoneLookupException? error;

  @override
  Future<StaffPhoneProfile?> lookup(String phone) async {
    final failure = error;
    if (failure != null) throw failure;
    return profile;
  }
}

class _FakeDelegateLoginApi implements DelegateLoginApi {
  _FakeDelegateLoginApi(this.response, {this.error});

  final DelegateLoginResponse response;
  final DelegateLoginException? error;
  int calls = 0;
  String? phone;
  String? nationalId;
  String? deviceId;

  @override
  Future<DelegateLoginResponse> login({
    required String phone,
    required String nationalId,
    required String deviceId,
    String deviceModel = '',
    String legacyDeviceId = '',
  }) async {
    calls++;
    this.phone = phone;
    this.nationalId = nationalId;
    this.deviceId = deviceId;
    final failure = error;
    if (failure != null) throw failure;
    return response;
  }
}

void main() {
  late AuthRemoteDataSourceImpl dataSource;
  late FakeFirebaseFirestore fakeFirestore;
  late MockFirebaseAuth mockFirebaseAuth;

  setUp(() {
    fakeFirestore = FakeFirebaseFirestore();
    mockFirebaseAuth = MockFirebaseAuth();
    dataSource = AuthRemoteDataSourceImpl(
      firestore: fakeFirestore,
      firebaseAuth: mockFirebaseAuth,
    );
  });

  group('getDelegatesByPhone', () {
    test('ignores delegates collectionGroup documents', () async {
      await fakeFirestore
          .collection('organizations')
          .doc('org1')
          .collection('companies')
          .doc('comp1')
          .collection('delegates')
          .doc('d1')
          .set({
            'firstName': 'أحمد',
            'middleName': 'محمد',
            'lastName': 'علي',
            'fullName': 'أحمد محمد علي',
            'nationalityID': '12345678901234',
            'motherName': 'منى',
            'city': 'القاهرة',
            'phoneNumber': '01000000000',
            'gender': 'male',
            'position': 'promoter',
            'birthDate': '1995-01-01',
            'organizationUID': 'org1',
            'organizationName': 'منظمة تسهيل',
            'companyUID': 'comp1',
            'companyName': 'شركة تسهيل',
            'status': 'active',
            'delegatePublicId': 'DEL-001',
            'createdBy': 'admin',
          });

      final result = await dataSource.getDelegatesByPhone('01000000000');

      expect(result, isEmpty);
    });

    test('uses staffPhoneLookup and does not need a users document', () async {
      final source = AuthRemoteDataSourceImpl(
        firestore: fakeFirestore,
        firebaseAuth: mockFirebaseAuth,
        staffPhoneLookupApi: _FakeStaffLookup(
          const StaffPhoneProfile(
            uid: 'auth-uid',
            email: 'omar@example.com',
            role: 'super_admin',
            displayName: 'Omar Fathalla',
            phoneNumber: '01508899965',
            organizationUID: 'org-1',
            companyUID: 'comp-1',
          ),
        ),
      );

      final result = await source.getDelegatesByPhone('01508899965');

      expect(result, hasLength(1));
      expect(result.first.uid, 'auth-uid');
      expect(result.first.role, UserRole.superAdmin);
      expect(result.first.email, 'omar@example.com');
      expect(result.first.nationalityID, '__firebase_auth__:omar@example.com');
    });

    test(
      'TAS-314: email-only lookup gives a placeholder with no uid',
      () async {
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: mockFirebaseAuth,
          staffPhoneLookupApi: _FakeStaffLookup(
            const StaffPhoneProfile(email: 'omar@example.com'),
          ),
        );

        final result = await source.getDelegatesByPhone('01508899965');

        expect(result, hasLength(1));
        expect(result.first.uid, isEmpty);
        expect(result.first.organizationUID, isEmpty);
        expect(
          result.first.nationalityID,
          '__firebase_auth__:omar@example.com',
        );
        expect(
          const StaffPhoneProfile(email: 'omar@example.com').isComplete,
          isFalse,
        );
      },
    );

    // TAS-655: a failed lookup never falls back to the users query (the
    // rules deny it; it showed «ضعف الاتصال» for every failure).
    for (final c in [
      (
        'no_network',
        'no_network',
        'مفيش نت. شغّل البيانات أو الواي فاي وجرّب تاني.',
      ),
      ('slow_network', 'slow_network', 'النت بطيء. استنى ثواني وجرّب تاني.'),
      ('retry', 'unavailable', 'فيه مشكلة عندنا. جرّب تاني.'),
      ('unavailable', 'unavailable', 'فيه مشكلة عندنا. جرّب تاني.'),
      // TAS-1035: App Check rejected the lookup.
      ('app_check', 'app_check', appCheckRejectedMessage),
    ]) {
      test(
        'TAS-655: lookup ${c.$1} shows its message, no users fallback',
        () async {
          // A users doc the old fallback would have found.
          await fakeFirestore.collection('users').doc('staff-1').set({
            'role': 'hr',
            'email': 'hr@example.com',
            'phoneNumber': '01000000000',
          });
          final source = AuthRemoteDataSourceImpl(
            firestore: fakeFirestore,
            firebaseAuth: mockFirebaseAuth,
            staffPhoneLookupApi: _FakeStaffLookup(
              null,
              error: StaffPhoneLookupException(c.$1),
            ),
          );

          await expectLater(
            source.getDelegatesByPhone('01000000000'),
            throwsA(
              isA<AuthFailure>()
                  .having((f) => f.code, 'code', c.$2)
                  .having((f) => f.message, 'message', c.$3),
            ),
          );
        },
      );
    }

    test(
      'does not fall back to users when the callable says not found',
      () async {
        await fakeFirestore.collection('users').doc('staff-1').set({
          'role': 'hr',
          'email': 'hr@example.com',
          'phoneNumber': '01000000000',
        });
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: mockFirebaseAuth,
          staffPhoneLookupApi: _FakeStaffLookup(null),
        );

        final result = await source.getDelegatesByPhone('01000000000');

        expect(result, isEmpty);
      },
    );

    test(
      'TAS-507: a "try again" answer from the callable is shown, no users fallback',
      () async {
        await fakeFirestore.collection('users').doc('staff-1').set({
          'role': 'hr',
          'email': 'hr@example.com',
          'phoneNumber': '01000000000',
        });
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: mockFirebaseAuth,
          staffPhoneLookupApi: _FakeStaffLookup(
            null,
            error: const StaffPhoneLookupException('retry'),
          ),
        );

        await expectLater(
          source.getDelegatesByPhone('01000000000'),
          throwsA(
            isA<AuthFailure>()
                .having((f) => f.code, 'code', 'unavailable')
                .having(
                  (f) => f.message,
                  'message',
                  'فيه مشكلة عندنا. جرّب تاني.',
                ),
          ),
        );
        await expectLater(
          source.verifyPhonePassword('01000000000', 'secret'),
          throwsA(
            isA<AuthFailure>().having((f) => f.code, 'code', 'unavailable'),
          ),
        );
        expect(
          await source
              .lookupStaffEmail('01000000000')
              .catchError((_) => 'threw'),
          'threw',
        );
      },
    );

    test('TAS-566: a rate limit is not "no staff account"', () async {
      final source = AuthRemoteDataSourceImpl(
        firestore: fakeFirestore,
        firebaseAuth: mockFirebaseAuth,
        staffPhoneLookupApi: _FakeStaffLookup(
          null,
          error: const StaffPhoneLookupException('rate_limited'),
        ),
      );

      await expectLater(
        source.getDelegatesByPhone('01000000000'),
        throwsA(
          isA<DelegateRateLimitFailure>().having(
            (f) => f.code,
            'code',
            'rate_limited',
          ),
        ),
      );
      await expectLater(
        source.verifyPhonePassword('01000000000', 'secret'),
        throwsA(
          isA<AuthFailure>().having((f) => f.code, 'code', 'rate_limited'),
        ),
      );
      // «نسيت كلمة السر» catches it and goes on without a prefill.
      expect(
        await source.lookupStaffEmail('01000000000').catchError((_) => 'threw'),
        'threw',
      );
    });

    test(
      'TAS-566: an invalid phone from the callable is not "no staff account"',
      () async {
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: mockFirebaseAuth,
          staffPhoneLookupApi: _FakeStaffLookup(
            null,
            error: const StaffPhoneLookupException('invalid_phone'),
          ),
        );

        await expectLater(
          source.getDelegatesByPhone('0100'),
          throwsA(
            isA<AuthFailure>().having((f) => f.code, 'code', 'invalid_phone'),
          ),
        );
      },
    );

    test('should return empty list when phone number is not found', () async {
      final result = await dataSource.getDelegatesByPhone('09999999999');

      expect(result, isEmpty);
    });

    test(
      'should normalize phone number with +20 prefix against users',
      () async {
        await fakeFirestore.collection('users').doc('staff-sara').set({
          'phoneNumber': '01234567890',
          'role': 'company-admin',
          'email': 'sara@example.com',
          'displayName': 'سارة',
        });

        final result = await dataSource.getDelegatesByPhone('+201234567890');

        expect(result, isNotEmpty);
        expect(result.first.firstName, 'سارة');
        expect(result.first.email, 'sara@example.com');
      },
    );

    test(
      'should find admin in users collection without anonymous sign-in',
      () async {
        await fakeFirestore
            .collection('organizations')
            .doc('org1')
            .collection('companies')
            .doc('comp1')
            .collection('delegates')
            .doc('same-phone')
            .set({
              'firstName': 'مندوب',
              'phoneNumber': '01500000000',
              'nationalityID': '11111111111111',
              'status': 'active',
            });
        await fakeFirestore.collection('users').doc('admin1').set({
          'phoneNumber': '01500000000',
          'role': 'company-admin',
          'email': 'admin@example.com',
          'displayName': 'مدير',
          'organizationUID': 'org1',
          'organizationName': 'منظمة تسهيل',
          'companyUID': 'comp1',
          'companyName': 'شركة تسهيل',
        });
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: _NoAnonymousAuth(),
        );

        final result = await source.getDelegatesByPhone('01500000000');

        expect(result, isNotEmpty);
        expect(result.first.position, DelegatePosition.supervisor);
        expect(result.first.email, 'admin@example.com');
        expect(
          result.first.nationalityID,
          '__firebase_auth__:admin@example.com',
        );
      },
    );

    test('loads a super-admin user from the real document', () async {
      await fakeFirestore.collection('users').doc('auth-uid').set({
        'phoneNumber': '01500000001',
        'role': 'super-admin',
        'email': 'super@example.com',
        'displayName': 'Omar Fathalla',
        'organizationUID': 'org-real',
        'organizationName': 'Org',
      });

      final result = await dataSource.getDelegatesByPhone('01500000001');

      expect(result, hasLength(1));
      expect(result.single.uid, 'auth-uid');
      expect(result.single.role, UserRole.superAdmin);
      expect(result.single.email, 'super@example.com');
      expect(result.single.organizationUID, 'org-real');
      expect(
        result.single.nationalityID,
        '__firebase_auth__:super@example.com',
      );
    });

    test('still reads a legacy super_admin role string', () async {
      await fakeFirestore.collection('users').doc('legacy').set({
        'phoneNumber': '01500000002',
        'role': 'super_admin',
        'email': 'legacy@example.com',
        'displayName': 'Legacy',
      });

      final result = await dataSource.getDelegatesByPhone('01500000002');

      expect(result.single.role, UserRole.superAdmin);
    });

    test(
      'does not invent a staff account when the phone has no document',
      () async {
        final result = await dataSource.getDelegatesByPhone('01500000099');
        expect(result, isEmpty);
      },
    );
  });

  group('staff password login', () {
    test('signs in with the email looked up from the phone', () async {
      await fakeFirestore.collection('users').doc('auth-uid').set({
        'phoneNumber': '01500000001',
        'role': 'super-admin',
        'email': 'super@example.com',
        'password': 'stored-in-firestore',
      });
      final auth = _EmailPasswordAuth(acceptedPassword: 'auth-secret');
      final source = AuthRemoteDataSourceImpl(
        firestore: fakeFirestore,
        firebaseAuth: auth,
      );

      final signedIn = await source.verifyPhonePassword(
        '01500000001',
        'auth-secret',
      );

      expect(signedIn, isTrue);
      expect(auth.emails, ['super@example.com']);
      expect(auth.passwords, ['auth-secret']);
      expect(auth.currentUser, isNotNull);
      expect(auth.currentUser!.isAnonymous, isFalse);
    });

    test(
      'a wrong password fails even when Firestore stores that password',
      () async {
        await fakeFirestore.collection('users').doc('auth-uid').set({
          'phoneNumber': '01500000001',
          'role': 'super-admin',
          'email': 'super@example.com',
          'password': 'stored-in-firestore',
        });
        final auth = _EmailPasswordAuth(acceptedPassword: 'auth-secret');
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: auth,
        );

        final stored = await source.verifyPhonePassword(
          '01500000001',
          'stored-in-firestore',
        );
        final wrong = await source.verifyAdminPassword(
          'super@example.com',
          'wrong-password',
        );

        expect(stored, isFalse);
        expect(wrong, isFalse);
        expect(auth.currentUser, isNull);
        expect(auth.emails, ['super@example.com', 'super@example.com']);
      },
    );

    test('does not sign in when the user document has no email', () async {
      await fakeFirestore.collection('users').doc('auth-uid').set({
        'phoneNumber': '01500000001',
        'role': 'super-admin',
        'displayName': 'Omar Fathalla',
      });
      final auth = _EmailPasswordAuth(acceptedPassword: 'auth-secret');
      final source = AuthRemoteDataSourceImpl(
        firestore: fakeFirestore,
        firebaseAuth: auth,
      );

      final signedIn = await source.verifyPhonePassword(
        '01500000001',
        'auth-secret',
      );

      expect(signedIn, isFalse);
      expect(auth.emails, isEmpty);
    });
  });

  group('loginDelegate', () {
    test(
      'signs in with the custom token and returns only authorized profiles',
      () async {
        final auth = _NoAnonymousAuth();
        final api = _FakeDelegateLoginApi(
          const DelegateLoginResponse(
            token: 'custom-token',
            delegateIds: ['d1'],
          ),
        );
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: auth,
          delegateLoginApi: api,
          currentDeviceDetails: () async => {
            'deviceId': 'install-device-1',
            'deviceModel': 'Test Phone',
          },
        );
        await fakeFirestore
            .collection('organizations')
            .doc('org1')
            .collection('companies')
            .doc('comp1')
            .collection('delegates')
            .doc('d1')
            .set({
              'firstName': 'أحمد',
              'phoneNumber': '01000000000',
              'nationalityID': '12345678901234',
              'status': 'active',
            });
        await fakeFirestore
            .collection('organizations')
            .doc('org1')
            .collection('companies')
            .doc('comp1')
            .collection('delegates')
            .doc('other')
            .set({
              'firstName': 'غير مصرح',
              'phoneNumber': '01000000000',
              'nationalityID': '99999999999999',
              'status': 'active',
            });

        final result = await source.loginDelegate(
          phoneNumber: '+201000000000',
          nationalId: '12345678901234',
        );

        expect(api.calls, 1);
        expect(api.nationalId, '12345678901234');
        expect(api.deviceId, 'install-device-1');
        expect(result, hasLength(1));
        expect(result.single.uid, 'd1');
        expect(result.single.firstName, 'أحمد');
        expect(auth.currentUser, isNotNull);
        expect(auth.currentUser!.isAnonymous, isFalse);
      },
    );

    test(
      'does not sign in anonymously when the national ID is rejected',
      () async {
        final auth = _NoAnonymousAuth();
        final api = _FakeDelegateLoginApi(
          const DelegateLoginResponse(token: 'unused', delegateIds: []),
          error: const DelegateLoginException('bad_credentials'),
        );
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: auth,
          delegateLoginApi: api,
          currentDeviceDetails: () async => {'deviceId': 'install-device-1'},
        );

        expect(
          () => source.loginDelegate(
            phoneNumber: '01000000000',
            nationalId: '00000000000000',
          ),
          throwsA(isA<DelegateCredentialsFailure>()),
        );
        expect(auth.currentUser, isNull);
      },
    );

    // TAS-682: bad_credentials + details.field says which field is wrong;
    // no field (or an unknown one) keeps the generic invalid_credentials.
    for (final entry in const {
      'phone': 'delegate_wrong_phone',
      'national_id': 'delegate_wrong_national_id',
      'other': 'invalid_credentials',
      null: 'invalid_credentials',
    }.entries) {
      test('bad_credentials with field ${entry.key}', () async {
        final auth = _NoAnonymousAuth();
        final api = _FakeDelegateLoginApi(
          const DelegateLoginResponse(token: 'unused', delegateIds: []),
          error: DelegateLoginException(
            'bad_credentials',
            null,
            entry.key == null ? const {} : {'field': entry.key},
          ),
        );
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: auth,
          delegateLoginApi: api,
          currentDeviceDetails: () async => {'deviceId': 'install-device-1'},
        );

        expect(
          () => source.loginDelegate(
            phoneNumber: '01000000000',
            nationalId: '12345678901234',
          ),
          throwsA(
            isA<DelegateCredentialsFailure>().having(
              (failure) => failure.code,
              'code',
              entry.value,
            ),
          ),
        );
        expect(auth.currentUser, isNull);
      });
    }

    // TAS-1035: an App Check refusal is not wrong data: its own code, never
    // DelegateCredentialsFailure.
    test('app_check is its own failure, not bad credentials', () async {
      final auth = _NoAnonymousAuth();
      final api = _FakeDelegateLoginApi(
        const DelegateLoginResponse(token: 'unused', delegateIds: []),
        error: const DelegateLoginException('app_check'),
      );
      final source = AuthRemoteDataSourceImpl(
        firestore: fakeFirestore,
        firebaseAuth: auth,
        delegateLoginApi: api,
        currentDeviceDetails: () async => {'deviceId': 'install-device-1'},
      );

      await expectLater(
        source.loginDelegate(
          phoneNumber: '01000000000',
          nationalId: '12345678901234',
        ),
        throwsA(
          allOf(
            isNot(isA<DelegateCredentialsFailure>()),
            isA<AuthFailure>()
                .having((f) => f.code, 'code', 'app_check')
                .having((f) => f.message, 'message', appCheckRejectedMessage),
          ),
        ),
      );
      expect(auth.currentUser, isNull);
    });

    // TAS-450: details.inactiveReason picks the delegate's message; an old
    // server with no reason keeps account_inactive.
    for (final entry in const {
      'subscription_expired': 'subscription_expired',
      'admin_suspend': 'account_suspended',
      'billing_cycle_reset': 'billing_cycle_reset',
      'rejected': 'account_rejected',
      'pending_review': 'account_pending',
      'other': 'account_inactive',
      null: 'account_inactive',
    }.entries) {
      test('account_inactive with inactiveReason ${entry.key}', () async {
        final auth = _NoAnonymousAuth();
        final api = _FakeDelegateLoginApi(
          const DelegateLoginResponse(token: 'unused', delegateIds: []),
          error: DelegateLoginException(
            'account_inactive',
            null,
            entry.key == null ? const {} : {'inactiveReason': entry.key},
          ),
        );
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: auth,
          delegateLoginApi: api,
          currentDeviceDetails: () async => {'deviceId': 'install-device-1'},
        );

        expect(
          () => source.loginDelegate(
            phoneNumber: '01000000000',
            nationalId: '12345678901234',
          ),
          throwsA(
            isA<DelegateAccountInactiveFailure>().having(
              (failure) => failure.code,
              'code',
              entry.value,
            ),
          ),
        );
        expect(auth.currentUser, isNull);
      });
    }

    test(
      'TAS-457: device_mismatch keeps the supervisor and the request time',
      () async {
        final auth = _NoAnonymousAuth();
        final api = _FakeDelegateLoginApi(
          const DelegateLoginResponse(token: 'unused', delegateIds: []),
          error: const DelegateLoginException('device_mismatch', null, {
            'supervisorName': ' Sup ',
            'supervisorPhone': '01088880000',
            'requestCreatedAtMs': 1700000000000,
          }),
        );
        final source = AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: auth,
          delegateLoginApi: api,
          currentDeviceDetails: () async => {'deviceId': 'other-phone'},
        );

        expect(
          () => source.loginDelegate(
            phoneNumber: '01000000000',
            nationalId: '12345678901234',
          ),
          throwsA(
            isA<DeviceMismatchFailure>()
                .having((f) => f.code, 'code', 'device_mismatch')
                .having((f) => f.supervisorName, 'name', 'Sup')
                .having((f) => f.supervisorPhone, 'phone', '01088880000')
                .having((f) => f.requestCreatedAtMs, 'at', 1700000000000),
          ),
        );
      },
    );

    test('does not sign in when the server rejects the device', () async {
      final auth = _NoAnonymousAuth();
      final api = _FakeDelegateLoginApi(
        const DelegateLoginResponse(token: 'unused', delegateIds: []),
        error: const DelegateLoginException('device_mismatch'),
      );
      final source = AuthRemoteDataSourceImpl(
        firestore: fakeFirestore,
        firebaseAuth: auth,
        delegateLoginApi: api,
        currentDeviceDetails: () async => {'deviceId': 'other-phone'},
      );

      expect(
        () => source.loginDelegate(
          phoneNumber: '01000000000',
          nationalId: '12345678901234',
        ),
        throwsA(
          isA<AuthFailure>().having(
            (failure) => failure.code,
            'code',
            'device_mismatch',
          ),
        ),
      );
      expect(auth.currentUser, isNull);
    });
  });
  // TAS-681: the refresh says where its copies came from and which ids the
  // last sign-in allowed, so the screen merges instead of overwriting.
  group('refreshDelegateProfiles (TAS-681)', () {
    Future<void> seed(String org, String id) => fakeFirestore
        .collection('organizations')
        .doc(org)
        .collection('companies')
        .doc('comp1')
        .collection('delegates')
        .doc(id)
        .set({
          'firstName': 'مندوب',
          'phoneNumber': '01000000000',
          'status': 'active',
        });

    AuthRemoteDataSourceImpl signedInAs(Map<String, dynamic> claims) =>
        AuthRemoteDataSourceImpl(
          firestore: fakeFirestore,
          firebaseAuth: MockFirebaseAuth(
            signedIn: true,
            mockUser: MockUser(uid: 'd1', customClaim: claims),
          ),
        );

    test('a server answer, allowed ids from the delegateIds claim', () async {
      await seed('org1', 'd1');
      await seed('org2', 'd2');
      final read = await signedInAs({
        'role': 'delegate',
        'delegateId': 'd1',
        'delegateIds': ['d1', 'd2'],
      }).refreshDelegateProfiles('01000000000');
      expect(read.delegates.map((d) => d.uid).toSet(), {'d1', 'd2'});
      expect(read.fromServer, isTrue);
      expect(read.allowedIds, {'d1', 'd2'});
    });

    test(
      'claim list dropped for size (TAS-674): ids from delegate_memberships',
      () async {
        await seed('org1', 'd1');
        await fakeFirestore.collection('delegate_memberships').doc('d1').set({
          'delegateIds': ['d1', 'd2', 'd3'],
        });
        final read = await signedInAs({
          'role': 'delegate',
          'delegateId': 'd1',
        }).refreshDelegateProfiles('01000000000');
        expect(read.allowedIds, {'d1', 'd2', 'd3'});
      },
    );

    test(
      'no list anywhere: only the primary id is allowed, nothing invented',
      () async {
        await seed('org1', 'd1');
        final read = await signedInAs({
          'role': 'delegate',
          'delegateId': 'd1',
        }).refreshDelegateProfiles('01000000000');
        expect(read.allowedIds, {'d1'});
      },
    );

    test('TAS-1193: a chain that did not approve them yet is not theirs, '
        'unless it is the only one', () async {
      final source = signedInAs({'role': 'delegate', 'delegateId': 'd1'});
      await seed('org2', 'd1');
      await fakeFirestore
          .doc('organizations/org2/companies/comp1/delegates/d1')
          .update({
            'status': 'pending',
            'statusReason': 'create',
            'organizationName': 'waiting',
          });
      Future<List<String>> chains() async => [
        for (final d in (await source.refreshDelegateProfiles(
          '01000000000',
        )).delegates)
          d.organizationUID,
      ];
      expect(await chains(), ['org2']);
      await seed('org1', 'd1');
      expect(await chains(), ['org1']);
    });

    test('nothing read: no allow list asked for', () async {
      final read = await signedInAs({
        'role': 'delegate',
        'delegateId': 'd1',
      }).refreshDelegateProfiles('01000000000');
      expect(read.delegates, isEmpty);
      expect(read.allowedIds, isNull);
    });
  });

  // TAS-998: an account with no name must not become «Admin» when it is a
  // marketing role; its screens show the role name instead.
  group('staff name fallback (TAS-998)', () {
    Future<Delegate> fromCallable(
      String role, {
      String displayName = '',
    }) async {
      final source = AuthRemoteDataSourceImpl(
        firestore: fakeFirestore,
        firebaseAuth: mockFirebaseAuth,
        staffPhoneLookupApi: _FakeStaffLookup(
          StaffPhoneProfile(
            uid: 'uid-$role',
            email: 'staff@example.com',
            role: role,
            displayName: displayName,
          ),
        ),
      );
      return (await source.getDelegatesByPhone('01500000010')).single;
    }

    Future<Delegate> fromUsersDoc(Map<String, dynamic> data) async {
      await fakeFirestore.collection('users').doc('staff-doc').set({
        'phoneNumber': '01500000011',
        'email': 'staff@example.com',
        ...data,
      });
      return (await dataSource.getDelegatesByPhone('01500000011')).single;
    }

    for (final c in [
      ('marketing', UserRole.marketing),
      ('marketing_promotion', UserRole.marketingPromotion),
      ('marketing-promotion', UserRole.marketingPromotion),
      ('branches_marketing_manager', UserRole.branchesMarketingManager),
      ('branches_marketing', UserRole.branchesMarketingManager),
    ]) {
      test('empty name for ${c.$1} stays empty (callable)', () async {
        final staff = await fromCallable(c.$1);
        expect(staff.role, c.$2);
        expect(staff.firstName, isEmpty);
        expect(staff.fullName, isEmpty);
      });
    }

    test('empty name for a marketing users doc stays empty', () async {
      final staff = await fromUsersDoc({
        'role': 'marketing',
        'displayName': '',
        'fullName': ' ',
        'firstName': '',
        'lastName': '',
      });
      expect(staff.role, UserRole.marketing);
      expect(staff.fullName, isEmpty);
      expect(staff.firstName, isEmpty);
    });

    for (final role in ['admin', 'company_admin', 'super_admin', 'hr']) {
      test('empty name for $role is still Admin', () async {
        final staff = await fromCallable(role);
        expect(staff.fullName, 'Admin');
        expect(staff.firstName, 'Admin');
      });
    }

    test(
      'firstName + lastName are joined when display names are empty',
      () async {
        final staff = await fromUsersDoc({
          'role': 'marketing',
          'firstName': ' Sara ',
          'lastName': 'Ali',
        });
        expect(staff.fullName, 'Sara Ali');
        expect(staff.firstName, 'Sara Ali');
      },
    );

    test('displayName wins over firstName + lastName', () async {
      final staff = await fromUsersDoc({
        'role': 'admin',
        'displayName': 'Mona',
        'firstName': 'Sara',
        'lastName': 'Ali',
      });
      expect(staff.fullName, 'Mona');
    });

    test('the callable displayName is kept for a marketing account', () async {
      final staff = await fromCallable('marketing', displayName: 'Mona Adel');
      expect(staff.fullName, 'Mona Adel');
    });

    test('the email-only placeholder (role admin) still works', () async {
      final source = AuthRemoteDataSourceImpl(
        firestore: fakeFirestore,
        firebaseAuth: mockFirebaseAuth,
        staffPhoneLookupApi: _FakeStaffLookup(
          const StaffPhoneProfile(email: 'staff@example.com'),
        ),
      );
      final staff = (await source.getDelegatesByPhone('01500000012')).single;
      expect(staff.uid, isEmpty);
      expect(staff.role, UserRole.admin);
      expect(staff.fullName, 'Admin');
      expect(staff.nationalityID, '__firebase_auth__:staff@example.com');
    });
  });
}
