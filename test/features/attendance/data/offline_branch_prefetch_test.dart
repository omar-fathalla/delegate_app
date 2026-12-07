import 'package:delegate_app/features/admin/domain/entities/branch.dart';
import 'package:delegate_app/features/attendance/data/chain_branches_loader.dart';
import 'package:delegate_app/features/attendance/data/datasources/offline_branch_cache.dart';
import 'package:delegate_app/features/attendance/data/offline_branch_prefetch.dart';
import 'package:delegate_app/core/attendance/attendance_branch_ref.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// TAS-589: the attendance screen saves a chain's branch coordinates for a
/// check-in without network in every mode (QR chains included), and a
/// failed read never wipes what was saved before.
Branch _b(String id, String name, double lat) => Branch(
  id: id,
  branchName: name,
  latitude: lat,
  longitude: 31.0,
  geofenceRadius: 100,
  organizationUID: 'org_qr',
);

AttendanceBranchRef _ref(String id, String name) => AttendanceBranchRef(
  branchId: id,
  branchOrganizationUID: 'org_qr',
  branchName: name,
);

void main() {
  late OfflineBranchCache cache;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    cache = OfflineBranchCache(await SharedPreferences.getInstance());
  });

  test('saves every branch the loader returns', () async {
    final saved = await cacheChainBranchesForOffline(
      'org_qr',
      load: (_) async => ChainBranches([
        _b('b1', 'Fake QR A', 30.0),
        _b('b2', 'Fake QR B', 30.1),
      ]),
      cache: cache,
    );
    expect(saved, 2);
    expect(cache.find(_ref('b1', 'Fake QR A'))?.latitude, 30.0);
    expect(cache.find(_ref('b2', 'Fake QR B'))?.latitude, 30.1);
  });

  test('a failed or empty read keeps what was saved', () async {
    await cache.saveAll('org_qr', [_b('b1', 'Fake QR A', 30.0)]);
    expect(
      await cacheChainBranchesForOffline(
        'org_qr',
        load: (_) async => const ChainBranches([], failed: true),
        cache: cache,
      ),
      0,
    );
    expect(
      await cacheChainBranchesForOffline(
        'org_qr',
        load: (_) async => const ChainBranches([]),
        cache: cache,
      ),
      0,
    );
    expect(
      await cacheChainBranchesForOffline(
        'org_qr',
        load: (_) async => throw StateError('offline'),
        cache: cache,
      ),
      0,
    );
    expect(cache.find(_ref('b1', 'Fake QR A'))?.latitude, 30.0);
  });

  test('no chain or no cache: nothing is read', () async {
    var reads = 0;
    Future<ChainBranches> load(String _) async {
      reads++;
      return ChainBranches([_b('b1', 'Fake QR A', 30.0)]);
    }

    expect(
      await cacheChainBranchesForOffline(' ', load: load, cache: cache),
      0,
    );
    expect(
      await cacheChainBranchesForOffline('org_qr', load: load, cache: null),
      0,
    );
    expect(reads, 0);
  });
}
