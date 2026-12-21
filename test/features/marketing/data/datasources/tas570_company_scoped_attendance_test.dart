// TAS-570: a branches-marketing (or marketing) account bound to a company may
// read its own company's attendance only (firestore.rules
// staffAttendanceTenantOk). A favorite branch is shared with other companies,
// so the branch query was denied as a whole («فشل في جلب بيانات الفروع»).
// With a company scope the screen queries the company's day on the existing
// (organizationId, companyId, timestamp) index and matches the favorites in
// the app. Accounts without a company scope keep the branch chunks.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:delegate_app/core/constants.dart';
import 'package:delegate_app/core/services/branches_session_cache.dart';
import 'package:delegate_app/features/marketing/data/datasources/branch_attendance_query.dart';
import 'package:delegate_app/features/marketing/data/datasources/marketing_remote_data_source.dart';
import 'package:delegate_app/features/marketing/domain/marketing_company_scope.dart';
import 'package:delegate_app/features/marketing/presentation/bloc/marketing_bloc.dart';
import 'package:delegate_app/features/profile/data/models/delegate_model.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

const org = 'seed-fake-tas570-org';
const coA = 'seed-fake-tas570-co-a';
const coB = 'seed-fake-tas570-co-b';
const favorite = 'Fake Branch Alpha';
const favoriteId = 'seed-fake-tas570-br-alpha';
const otherBranch = 'Fake Branch Gamma';

/// Mirrors firestore.rules staffAttendanceTenantOk for a company-bound
/// account: an attendance query without a `companyId` filter is denied as a
/// whole (PERMISSION_DENIED). fake_cloud_firestore does not check rules on
/// queries, so the denial is added here and the denied queries are counted.
class _CompanyRulesFirestore extends FakeFirebaseFirestore {
  int denied = 0;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) {
    final c = super.collection(collectionPath);
    return collectionPath == kAttendanceCollection
        ? _SpyCollection(c, this)
        : c;
  }
}

class _SpyQuery implements Query<Map<String, dynamic>> {
  _SpyQuery(this.inner, this.db, {this.hasCompany = false});
  final Query<Map<String, dynamic>> inner;
  final _CompanyRulesFirestore db;
  final bool hasCompany;

  _SpyQuery _wrap(Query<Map<String, dynamic>> q, {bool company = false}) =>
      _SpyQuery(q, db, hasCompany: hasCompany || company);

  @override
  Query<Map<String, dynamic>> where(
    Object field, {
    Object? isEqualTo,
    Object? isNotEqualTo,
    Object? isLessThan,
    Object? isLessThanOrEqualTo,
    Object? isGreaterThan,
    Object? isGreaterThanOrEqualTo,
    Object? arrayContains,
    Iterable<Object?>? arrayContainsAny,
    Iterable<Object?>? whereIn,
    Iterable<Object?>? whereNotIn,
    bool? isNull,
  }) => _wrap(
    inner.where(
      field,
      isEqualTo: isEqualTo,
      isNotEqualTo: isNotEqualTo,
      isLessThan: isLessThan,
      isLessThanOrEqualTo: isLessThanOrEqualTo,
      isGreaterThan: isGreaterThan,
      isGreaterThanOrEqualTo: isGreaterThanOrEqualTo,
      arrayContains: arrayContains,
      arrayContainsAny: arrayContainsAny,
      whereIn: whereIn,
      whereNotIn: whereNotIn,
      isNull: isNull,
    ),
    company: field == 'companyId' && isEqualTo != null,
  );

  @override
  Query<Map<String, dynamic>> orderBy(
    Object field, {
    bool descending = false,
  }) => _wrap(inner.orderBy(field, descending: descending));

  @override
  Query<Map<String, dynamic>> limit(int limit) => _wrap(inner.limit(limit));

  @override
  Query<Map<String, dynamic>> startAfterDocument(
    DocumentSnapshot documentSnapshot,
  ) => _wrap(inner.startAfterDocument(documentSnapshot));

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    if (!hasCompany) {
      db.denied++;
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'permission-denied',
      );
    }
    return inner.get(options);
  }

  @override
  Stream<QuerySnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    if (!hasCompany) {
      db.denied++;
      return Stream.error(
        FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied'),
      );
    }
    return inner.snapshots(
      includeMetadataChanges: includeMetadataChanges,
      source: source,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('_SpyQuery: ${invocation.memberName}');
}

class _SpyCollection extends _SpyQuery
    implements CollectionReference<Map<String, dynamic>> {
  _SpyCollection(
    CollectionReference<Map<String, dynamic>> super.inner,
    super.db,
  );
  CollectionReference<Map<String, dynamic>> get coll =>
      inner as CollectionReference<Map<String, dynamic>>;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? path]) => coll.doc(path);

  @override
  String get id => coll.id;

  @override
  String get path => coll.path;
}

DelegateModel user(String role, {String companyUID = ''}) =>
    DelegateModel.fromJson({
      'uid': 'u-$role',
      'fullName': 'fake $role',
      'phoneNumber': '01500000999',
      'organizationUID': org,
      'companyUID': companyUID,
      'role': role,
    }, 'u-$role');

void main() {
  late FakeFirebaseFirestore db;
  final today = DateTime.now();
  final at = DateTime(today.year, today.month, today.day, 9);

  Future<void> log(
    String id, {
    required String company,
    String? branchName = favorite,
    String? branchId,
    DateTime? when,
  }) => db.collection(kAttendanceCollection).doc(id).set({
    'organizationId': org,
    'companyId': company,
    'branchName': ?branchName,
    'branchId': ?branchId,
    'type': 'check_in',
    'delegateId': 'del-$id',
    'delegateName': 'مندوب $id',
    'phoneNumber': '01500000000',
    'timestamp': Timestamp.fromDate(when ?? at),
  });

  MarketingRemoteDataSourceImpl ds(String? scope) =>
      MarketingRemoteDataSourceImpl(firestore: db, companyScope: () => scope);

  Set<String> ids(Map<String, List<Map<String, dynamic>>> res) => {
    for (final r in res[favorite] ?? const <Map<String, dynamic>>[])
      r['delegateId'] as String,
  };

  Future<void> seed() async {
    await db.doc('branches/$favoriteId').set({'branchName': favorite});
    await db.doc('branches/seed-fake-tas570-br-gamma').set({
      'branchName': otherBranch,
    });
    // Same favorite branch, both companies.
    await log('a1', company: coA);
    await log('b1', company: coB);
    // Company A, matched by branchId only (no name on the log).
    await log('a2', company: coA, branchName: null, branchId: favoriteId);
    // Company A, name spelled with other case/spaces: not one of the
    // `branchName whereIn` spellings, found only through the company query.
    await log('a3', company: coA, branchName: '  fake   branch ALPHA ');
    // Company A, a branch that is not a favorite.
    await log('a4', company: coA, branchName: otherBranch);
    // Company A, yesterday.
    await log('a5', company: coA, when: at.subtract(const Duration(days: 1)));
  }

  setUp(() async {
    BranchesSessionCache.debugSessionKey = () => 'tas570';
    db = FakeFirebaseFirestore();
    await seed();
  });

  tearDown(() => BranchesSessionCache.debugSessionKey = null);

  group('getTodayAttendanceForBranches', () {
    test(
      'company scope: own company only, favorites matched in the app',
      () async {
        final res = await ds(coA).getTodayAttendanceForBranches(
          branchNames: const [favorite],
          organizationId: org,
          date: today,
        );
        expect(
          ids(res),
          {'del-a1', 'del-a2', 'del-a3'},
          reason:
              'b1 is another company; a4 is not a favorite; a5 is yesterday',
        );
        expect(res.keys, [favorite]);
      },
    );

    test(
      'no company scope: the branch chunks of the whole chain as before',
      () async {
        final res = await ds(null).getTodayAttendanceForBranches(
          branchNames: const [favorite],
          organizationId: org,
          date: today,
        );
        // a3 is not one of the spellings and has no branchId: the chain query
        // never found it, and still does not.
        expect(ids(res), {'del-a1', 'del-b1', 'del-a2'});
      },
    );

    test('a past day is read on the company path too', () async {
      final res = await ds(coA).getTodayAttendanceForBranches(
        branchNames: const [favorite],
        organizationId: org,
        date: at.subtract(const Duration(days: 1)),
      );
      expect(ids(res), {'del-a5'});
    });

    test('pages past the page size without losing logs', () async {
      for (var i = 0; i < kCompanyAttendancePageSize + 3; i++) {
        await db.collection(kAttendanceCollection).doc('bulk-$i').set({
          'organizationId': org,
          'companyId': coA,
          'branchName': otherBranch,
          'type': 'check_in',
          'delegateId': 'bulk-$i',
          'delegateName': 'x',
          'phoneNumber': '01500000000',
          'timestamp': Timestamp.fromDate(at.add(Duration(seconds: i + 1))),
        });
      }
      // The favorite's log is the newest one, on the second page.
      await log('late', company: coA, when: at.add(const Duration(hours: 5)));
      final res = await ds(coA).getTodayAttendanceForBranches(
        branchNames: const [favorite],
        organizationId: org,
        date: today,
      );
      expect(ids(res), contains('del-late'));
    });

    test(
      'super admin / support / chain admin with a companyUID keep the chain',
      () async {
        for (final role in [
          'super_admin',
          'technical_support',
          'organization_admin',
        ]) {
          final scope = marketingCompanyScope(user(role, companyUID: coA));
          expect(scope, isNull, reason: role);
          final res = await ds(scope).getTodayAttendanceForBranches(
            branchNames: const [favorite],
            organizationId: org,
            date: today,
          );
          expect(ids(res), contains('del-b1'), reason: role);
        }
        expect(
          marketingCompanyScope(user('branches_marketing', companyUID: coA)),
          coA,
        );
        expect(marketingCompanyScope(user('marketing', companyUID: coA)), coA);
      },
    );
  });

  group(
    'check_out on the company path (rules deny a query without companyId)',
    () {
      late _CompanyRulesFirestore rulesDb;
      final outAt = at.add(const Duration(hours: 8));

      setUp(() async {
        rulesDb = _CompanyRulesFirestore();
        db = rulesDb;
        await seed();
      });

      Future<void> checkOut(
        String id, {
        required String checkInId,
        String? branchName,
        String? branchId,
        bool related = true,
        DateTime? when,
      }) => db.collection(kAttendanceCollection).doc(id).set({
        'organizationId': org,
        'companyId': coA,
        'branchName': ?branchName,
        'branchId': ?branchId,
        'type': 'check_out',
        'delegateId': 'del-$checkInId',
        'userId': 'del-$checkInId',
        if (related) 'relatedCheckInId': checkInId,
        'timestamp': Timestamp.fromDate(when ?? outAt),
      });

      Future<Map<String, Timestamp?>> outTimes() async {
        final res = await ds(coA).getTodayAttendanceForBranches(
          branchNames: const [favorite],
          organizationId: org,
          date: today,
        );
        return {
          for (final r in res[favorite]!)
            r['delegateId'] as String: r['checkOutTime'] as Timestamp?,
        };
      }

      test('check_out by branch id is linked', () async {
        await checkOut('o2', checkInId: 'a2', branchId: favoriteId);
        final out = await outTimes();
        expect(out['del-a2'], Timestamp.fromDate(outAt));
        expect(rulesDb.denied, 0);
      });

      test('check_out by branch name (other spelling) is linked', () async {
        await checkOut('o3', checkInId: 'a3', branchName: 'FAKE branch alpha');
        final out = await outTimes();
        expect(out['del-a3'], Timestamp.fromDate(outAt));
        expect(rulesDb.denied, 0);
      });

      test('check_out with no branch is linked from the company day', () async {
        await checkOut('o1', checkInId: 'a1');
        final out = await outTimes();
        expect(
          out['del-a1'],
          Timestamp.fromDate(outAt),
          reason: 'the old fallback query is denied, so this was lost',
        );
        expect(out['del-a2'], isNull, reason: 'still on shift');
        expect(
          rulesDb.denied,
          0,
          reason: 'no check_out query without companyId is sent',
        );
      });

      test(
        'relatedCheckInId wins over the branch written on the check_out',
        () async {
          await checkOut('o4', checkInId: 'a1', branchName: otherBranch);
          final out = await outTimes();
          expect(out['del-a1'], Timestamp.fromDate(outAt));
        },
      );

      test(
        'no relatedCheckInId: a check_out at another known branch is not linked',
        () async {
          await checkOut(
            'o5',
            checkInId: 'a1',
            branchName: otherBranch,
            related: false,
          );
          final out = await outTimes();
          expect(
            out['del-a1'],
            isNull,
            reason: 'that check_out belongs to Gamma',
          );
        },
      );

      test(
        'no relatedCheckInId, no branch: linked only after the check-in',
        () async {
          await checkOut(
            'o6',
            checkInId: 'a1',
            related: false,
            when: at.subtract(const Duration(hours: 1)),
          );
          expect(
            (await outTimes())['del-a1'],
            isNull,
            reason: 'before the check-in',
          );
          await checkOut('o7', checkInId: 'a1', related: false);
          expect((await outTimes())['del-a1'], Timestamp.fromDate(outAt));
          expect(rulesDb.denied, 0);
        },
      );

      test('the company listener sends no query without companyId', () async {
        final sub = ds(coA)
            .watchTodayAttendanceChanges(
              branchNames: const [favorite],
              organizationId: org,
              date: today,
            )
            .listen((_) {});
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(rulesDb.denied, 0);
        await sub.cancel();
      });

      test('a check_out for another check-in is not linked', () async {
        await db.collection(kAttendanceCollection).doc('o9').set({
          'organizationId': org,
          'companyId': coA,
          'type': 'check_out',
          'delegateId': 'del-a1',
          'relatedCheckInId': 'some-older-check-in',
          'timestamp': Timestamp.fromDate(outAt),
        });
        final out = await outTimes();
        expect(out['del-a1'], isNull);
        expect(rulesDb.denied, 0);
      });
    },
  );

  group('watchTodayAttendanceChanges with a company scope', () {
    test(
      'reloads only for a change in a favorite branch of the company',
      () async {
        var count = 0;
        final sub = ds(coA)
            .watchTodayAttendanceChanges(
              branchNames: const [favorite],
              organizationId: org,
              date: today,
            )
            .listen((_) => count++);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(
          count,
          0,
          reason: 'the first snapshot is what the screen loaded',
        );

        await log('n1', company: coA, branchName: otherBranch);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(count, 0, reason: 'a check-in in a non-favorite branch');

        await log('n2', company: coB);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(count, 0, reason: 'another company');

        await log('n3', company: coA, branchName: null, branchId: favoriteId);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(count, 1);
        await sub.cancel();
      },
    );
  });

  test('the in-app match normalizes names and drops other branches', () {
    final plan = BranchAttendancePlan.build(
      const [favorite],
      const [(id: favoriteId, name: favorite)],
    );
    expect(plan.favoriteFor({'branchName': 'fake branch alpha'}), favorite);
    expect(plan.favoriteFor({'branchName': otherBranch}), isNull);
  });

  test('cache key carries the company scope', () {
    String key(String? scope) => MarketingBloc.attendanceCacheKey(
      organizationId: org,
      companyScope: scope,
      branch: favorite,
      dateSuffix: '2026_12_10',
    );
    expect(key(coA), isNot(key(null)));
    expect(key(coA), isNot(key(coB)));
    expect(key(' $coA '), key(coA));
  });
}
