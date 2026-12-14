import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:flutter_test/flutter_test.dart';

/// TAS-646: one table of claimRow / releaseClaims cases, run on the
/// in-memory fake (`sync_manager_per_user_test.dart`) and on real SQLite
/// (`photo_offline_datasource_sqlite_test.dart`) with the same assertions,
/// so the fake cannot drift from the SQL.
///
/// [open] gets the rows' claim columns (`id`, `claimedUntilMs`,
/// `claimedBy`) and returns a queue holding them. [read] returns a row's
/// claim columns, or null when the row does not exist.
typedef ClaimRows = List<Map<String, Object?>>;

const int _now = 1000;

void runQueueClaimCases({
  required String label,
  required Future<PhotoOfflineDataSource> Function(ClaimRows rows) open,
  required Future<Map<String, Object?>?> Function(
    PhotoOfflineDataSource queue,
    int id,
  )
  read,
}) {
  Map<String, Object?> r(int id, int? until, String? by) => {
    'id': id,
    'claimedUntilMs': until,
    'claimedBy': by,
  };

  Future<void> expectClaim(
    Map<String, Object?> row,
    String by, {
    required bool won,
  }) async {
    final q = await open([row]);
    final id = row['id']! as int;
    final ok = await q.claimRow(id, 9000, by, nowMs: _now);
    expect(ok, won);
    final after = await read(q, id);
    if (won) {
      expect(after!['claimedUntilMs'], 9000);
      expect(after['claimedBy'], by);
    } else {
      expect(after!['claimedUntilMs'], row['claimedUntilMs']);
      expect(after['claimedBy'], row['claimedBy']);
    }
  }

  group('$label: claimRow (TAS-643 compare-and-set)', () {
    test('free row', () => expectClaim(r(1, null, null), 'fg', won: true));
    test('ended claim of the other side', () {
      return expectClaim(r(1, 500, 'bg'), 'fg', won: true);
    });
    test('claim ending exactly now counts as ended', () {
      return expectClaim(r(1, _now, 'bg'), 'fg', won: true);
    });
    test('own running claim is extended', () {
      return expectClaim(r(1, 5000, 'fg'), 'fg', won: true);
    });
    test('running claim of the other side: refused', () {
      return expectClaim(r(1, 5000, 'bg'), 'fg', won: false);
    });
    test('v5 running claim with no owner: refused', () {
      return expectClaim(r(1, 5000, null), 'fg', won: false);
    });
    test('owner set but no end time: free', () {
      return expectClaim(r(1, null, 'fg'), 'bg', won: true);
    });
    test('unknown id returns false', () async {
      final q = await open([r(1, null, null)]);
      expect(await q.claimRow(42, 9000, 'fg', nowMs: _now), isFalse);
      expect(await read(q, 42), isNull);
    });
  });

  group('$label: releaseClaims', () {
    ClaimRows rows() => [
      r(1, 5000, 'fg'),
      r(2, 5000, 'fg'),
      r(3, 5000, 'bg'),
      r(4, 5000, null), // v5 claim, owner unknown
    ];

    test('frees only its own rows', () async {
      final q = await open(rows());
      await q.releaseClaims('fg');
      expect(await read(q, 1), {'claimedUntilMs': null, 'claimedBy': null});
      expect(await read(q, 2), {'claimedUntilMs': null, 'claimedBy': null});
      expect(await read(q, 3), {'claimedUntilMs': 5000, 'claimedBy': 'bg'});
      expect(await read(q, 4), {'claimedUntilMs': 5000, 'claimedBy': null});
    });

    test('keeps the rows in except', () async {
      final q = await open(rows());
      await q.releaseClaims('fg', except: {2});
      expect(await read(q, 1), {'claimedUntilMs': null, 'claimedBy': null});
      expect(await read(q, 2), {'claimedUntilMs': 5000, 'claimedBy': 'fg'});
      expect(await read(q, 3), {'claimedUntilMs': 5000, 'claimedBy': 'bg'});
    });
  });
}
