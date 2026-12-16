import 'dart:io';

import 'package:delegate_app/features/photo_permission/data/datasources/photo_offline_datasource.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'photo_queue_claim_cases.dart';

/// TAS-646: the photo queue's SQL (claimRow, releaseClaims, the migration)
/// on a real SQLite (FFI, same isolate: no fakeAsync here). Fake data only.
const _table = PhotoOfflineDataSource.tableName;

/// The v1 table (77fa39ac) and the v3 table (a33c09e6), as shipped.
const _ddlV1 =
    '''
CREATE TABLE $_table (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  organizationUID TEXT NOT NULL,
  companyUID TEXT NOT NULL,
  permissionId TEXT NOT NULL,
  branchId TEXT NOT NULL,
  branchName TEXT NOT NULL,
  delegateUID TEXT NOT NULL,
  delegateName TEXT NOT NULL,
  imagePath TEXT NOT NULL,
  comment TEXT,
  latitude REAL,
  longitude REAL,
  timestamp INTEGER NOT NULL
)''';

const _ddlV3 =
    '''
CREATE TABLE $_table (
  id INTEGER PRIMARY KEY AUTOINCREMENT,
  organizationUID TEXT NOT NULL,
  companyUID TEXT NOT NULL,
  companyName TEXT,
  companyCode INTEGER,
  permissionId TEXT NOT NULL,
  branchId TEXT NOT NULL,
  branchName TEXT NOT NULL,
  delegateUID TEXT NOT NULL,
  delegateName TEXT NOT NULL,
  imagePath TEXT NOT NULL,
  comment TEXT,
  latitude REAL,
  longitude REAL,
  timestamp INTEGER NOT NULL,
  capturedAtMs INTEGER,
  watermarkFailed INTEGER NOT NULL DEFAULT 0,
  attempts INTEGER NOT NULL DEFAULT 0,
  lastError TEXT
)''';

Map<String, Object?> _row(int id) => {
  'id': id,
  'organizationUID': 'seed-fake-org',
  'companyUID': 'seed-fake-co',
  'permissionId': 'seed-fake-perm',
  'branchId': 'seed-fake-branch',
  'branchName': 'Fake Branch Alpha',
  'delegateUID': 'seed-fake-del',
  'delegateName': 'Fake Delegate',
  'imagePath': '/tmp/p$id.jpg',
  'timestamp': id,
};

/// Every column with its declared type, NOT NULL flag and default, so a
/// migration that adds a column with the wrong type or without
/// `NOT NULL DEFAULT 0` fails (`_onUpgrade` swallows SQL errors).
Future<Map<String, (Object?, Object?, Object?)>> _columns(Database db) async =>
    {
      for (final c in await db.rawQuery('PRAGMA table_info($_table)'))
        c['name']! as String: (c['type'], c['notnull'], c['dflt_value']),
    };

void main() {
  final factory = databaseFactoryFfiNoIsolate;
  Database? db;

  setUpAll(sqfliteFfiInit);
  tearDown(() async {
    await db?.close();
    db = null;
    PhotoOfflineDataSource.debugDatabase = null;
  });

  runQueueClaimCases(
    label: 'SQLite',
    open: (rows) async {
      db = await PhotoOfflineDataSource.openForTest(factory);
      for (final r in rows) {
        await db!.insert(_table, {..._row(r['id']! as int), ...r});
      }
      return PhotoOfflineDataSource();
    },
    read: (_, id) async {
      final found = await db!.query(
        _table,
        columns: ['claimedUntilMs', 'claimedBy'],
        where: 'id = ?',
        whereArgs: [id],
      );
      return found.isEmpty ? null : found.single;
    },
  );

  test('a fresh database has the current schema', () async {
    db = await PhotoOfflineDataSource.openForTest(factory);
    expect(await db!.getVersion(), PhotoOfflineDataSource.schemaVersion);
    expect((await _columns(db!)).keys, contains('timeTrusted'));
  });

  group('migration on a file', () {
    late Directory dir;
    late String path;

    setUp(() async {
      dir = await Directory.systemTemp.createTemp('tas646_');
      path = p.join(dir.path, 'photo_offline.db');
    });
    tearDown(() async {
      // Close the file before deleting it (this runs before the outer
      // tearDown).
      await db?.close();
      db = null;
      PhotoOfflineDataSource.debugDatabase = null;
      if (await dir.exists()) await dir.delete(recursive: true);
    });

    /// The columns of a brand new database (`_createDB`), by name: the
    /// upgrade appends columns, so the order does not have to match.
    Future<Map<String, (Object?, Object?, Object?)>> currentColumns() async {
      final ref = await PhotoOfflineDataSource.openForTest(
        factory,
        path: p.join(dir.path, 'ref.db'),
        asQueue: false,
      );
      final cols = await _columns(ref);
      await ref.close();
      return cols;
    }

    Future<void> seedOld(
      int version,
      String ddl,
      Map<String, Object?> row,
    ) async {
      final old = await factory.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: version,
          onCreate: (d, _) => d.execute(ddl),
        ),
      );
      await old.insert(_table, row);
      await old.close();
    }

    for (final (version, ddl) in [(1, _ddlV1), (3, _ddlV3)]) {
      test(
        'v$version → current keeps the rows and adds every column',
        () async {
          final want = await currentColumns();
          await seedOld(version, ddl, _row(7));
          db = await PhotoOfflineDataSource.openForTest(factory, path: path);
          expect(await db!.getVersion(), PhotoOfflineDataSource.schemaVersion);
          expect(await _columns(db!), want);
          final row = (await db!.query(_table)).single;
          expect(row['id'], 7);
          expect(row['delegateUID'], 'seed-fake-del');
          expect(row['photoId'], isNull);
          expect(row['claimedUntilMs'], isNull);
          expect(row['claimedBy'], isNull);
          expect(row['timeTrusted'], isNull);
          expect(row['attempts'], 0);
          expect(row['watermarkFailed'], 0);
          // The migrated row can be claimed like a new one.
          expect(
            await PhotoOfflineDataSource().claimRow(7, 9000, 'fg', nowMs: 1000),
            isTrue,
          );
        },
      );
    }

    test(
      'a half-applied upgrade (column already there) still finishes',
      () async {
        final want = await currentColumns();
        await seedOld(3, _ddlV3, _row(8));
        final half = await factory.openDatabase(path);
        await half.execute('ALTER TABLE $_table ADD COLUMN photoId TEXT');
        await half.close();
        db = await PhotoOfflineDataSource.openForTest(factory, path: path);
        expect(await _columns(db!), want);
        expect((await db!.query(_table)).single['id'], 8);
      },
    );
  });
}
