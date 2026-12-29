import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/history/run_store.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/tracking/run_tracker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

/// Runs against a real database, in a temporary folder.
void main() {
  sqfliteFfiInit();
  late Directory folder;
  late SqfliteRunStore store;
  final start = DateTime.utc(2026, 12, 28, 1, 30);
  const offset = Duration(hours: 5, minutes: 30);

  SqfliteRunStore open() => SqfliteRunStore(
    factory: databaseFactoryFfi,
    path: '${folder.path}/runs.db',
  );

  setUp(() {
    folder = Directory.systemTemp.createTempSync('runtrack_test');
    store = open();
  });

  tearDown(() async {
    await store.close();
    folder.deleteSync(recursive: true);
  });

  CountedPoint counted(double north, int seconds) => CountedPoint(
    point: pointAt(start.add(Duration(seconds: seconds)), north: north),
    segment: 0,
    elapsed: Duration(seconds: seconds),
    distanceMeters: north,
  );

  Future<void> save(
    int id,
    double meters, {
    bool finished = false,
    List<CountedPoint> points = const [],
  }) => store.save(
    id,
    newPoints: points,
    elapsed: Duration(seconds: meters ~/ 3),
    distanceMeters: meters,
    longestGap: const Duration(seconds: 4),
    finished: finished,
  );

  test('a finished run is still there after reopening', () async {
    final id = await store.create(start, offset);
    expect(await store.list(), isEmpty); // still recording
    await save(id, 30, points: [counted(0, 0), counted(30, 10)]);
    await save(id, 60, finished: true, points: [counted(60, 20)]);
    await store.close();
    store = open();

    final run = (await store.list()).single;
    expect(run.distanceMeters, 60);
    expect(run.elapsed, const Duration(seconds: 20));
    expect(run.longestGap, const Duration(seconds: 4));
    expect(run.status, SavedStatus.finished);
    expect(run.localStart, DateTime.utc(2026, 12, 28, 7));
    final points = await store.points(id);
    expect(points.map((p) => p.distanceMeters), [0, 30, 60]);
    expect(points.last.elapsed, const Duration(seconds: 20));
    expect(points.last.point.latitude, closeTo(60 * metre, 1e-9));
  });

  test('an interrupted run is recovered and an empty one removed', () async {
    final interrupted = await store.create(start, offset);
    await save(interrupted, 500, points: [counted(500, 100)]);
    final empty = await store.create(start, offset);
    await save(empty, 0, points: [counted(0, 0)]);
    await store.close();
    store = open();

    await store.recover();
    final run = (await store.list()).single;
    expect(run.id, interrupted);
    expect(run.status, SavedStatus.recovered);
    expect(await store.points(empty), isEmpty);
  });

  test('a version 1 database keeps its runs when upgraded', () async {
    final old = await databaseFactoryFfi.openDatabase(
      '${folder.path}/runs.db',
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, version) async {
          await db.execute(
            'CREATE TABLE runs (id INTEGER PRIMARY KEY AUTOINCREMENT, '
            'started_at INTEGER NOT NULL, utc_offset_minutes INTEGER NOT NULL, '
            'elapsed_ms INTEGER NOT NULL DEFAULT 0, '
            'distance_m REAL NOT NULL DEFAULT 0, '
            'longest_gap_ms INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL)',
          );
          await db.execute(
            'CREATE TABLE points (run_id INTEGER NOT NULL, '
            'segment INTEGER NOT NULL, latitude REAL NOT NULL, '
            'longitude REAL NOT NULL, time INTEGER NOT NULL, '
            'altitude REAL NOT NULL, accuracy REAL NOT NULL, '
            'elapsed_ms INTEGER NOT NULL, distance_m REAL NOT NULL)',
          );
          await db.execute('CREATE INDEX points_run ON points (run_id)');
        },
      ),
    );
    final id = await old.insert('runs', {
      'started_at': start.millisecondsSinceEpoch,
      'utc_offset_minutes': 330,
      'elapsed_ms': 20000,
      'distance_m': 60.0,
      'longest_gap_ms': 4000,
      'status': 'finished',
    });
    for (final seconds in [0, 20]) {
      await old.insert('points', {
        'run_id': id,
        'segment': 0,
        'latitude': 0.5,
        'longitude': 0.25,
        'time': start.millisecondsSinceEpoch + seconds * 1000,
        'altitude': 212.5,
        'accuracy': 5.0,
        'elapsed_ms': seconds * 1000,
        'distance_m': seconds * 3.0,
      });
    }
    final runsBefore = await old.query('runs');
    final pointsBefore = await old.query('points');
    await old.close();

    final run = (await store.list()).single;
    expect(run.distanceMeters, 60);
    expect(run.weightKg, isNull);
    expect((await store.points(id)).length, 2);
    await store.setSetting('weight_kg', '70');
    await store.setSetting('weight_kg', '72');
    expect(await store.setting('weight_kg'), '72');
    await store.close();

    final upgraded = await databaseFactoryFfi.openDatabase(
      '${folder.path}/runs.db',
    );
    expect(await upgraded.query('points'), pointsBefore);
    expect(await upgraded.query('runs'), [
      {...runsBefore.single, 'weight_kg': null},
    ]);
    await upgraded.close();
  });

  test('best times and distances are kept, and go with their run', () async {
    final id = await store.create(start, offset);
    await save(id, 1000, finished: true);
    await store.saveEfforts(id, {
      1000: const Duration(seconds: 300),
      3000: null,
    });
    await store.saveEfforts(99, {1000: const Duration(seconds: 1)}); // no run
    await store.saveDistance(2000, custom: true);
    await store.saveDistance(
      5000,
      custom: false,
      target: const Duration(minutes: 25),
    );
    await store.close();
    store = open();

    expect(await store.efforts(), [
      (runId: id, meters: 1000, time: const Duration(seconds: 300)),
      (runId: id, meters: 3000, time: null),
    ]);
    expect(await store.distances(), [
      (meters: 2000, custom: true, target: null),
      (meters: 5000, custom: false, target: const Duration(minutes: 25)),
    ]);
    await store.deleteDistance(3000);
    expect((await store.efforts()).map((e) => e.meters), [1000]);
    await store.delete(id);
    expect(await store.efforts(), isEmpty);
  });

  test('a version 2 database keeps everything when upgraded', () async {
    final id = await store.create(start, offset, weightKg: 70);
    await save(id, 60, finished: true, points: [counted(60, 20)]);
    await store.setSetting('weight_kg', '70');
    await store.close();
    // Put it back to how version 2 left it.
    final old = await databaseFactoryFfi.openDatabase('${folder.path}/runs.db');
    await old.execute('DROP TABLE best_efforts');
    await old.execute('DROP TABLE distances');
    await old.setVersion(2);
    final before = [
      for (final table in ['runs', 'points', 'settings'])
        await old.query(table),
    ];
    await old.close();

    store = open();
    expect(await store.efforts(), isEmpty);
    expect(await store.distances(), isEmpty);
    await store.close();
    final upgraded = await databaseFactoryFfi.openDatabase(
      '${folder.path}/runs.db',
    );
    expect([
      for (final table in ['runs', 'points', 'settings'])
        await upgraded.query(table),
    ], before);
    await upgraded.close();
  });

  test('a new install keeps the weight with a run', () async {
    final id = await store.create(start, offset, weightKg: 68.5);
    await save(id, 100, finished: true);
    expect((await store.list()).single.weightKg, 68.5);
    expect(await store.setting('weight_kg'), isNull);
  });

  test('delete removes the run and its points', () async {
    final first = await store.create(start, offset);
    await save(first, 100, finished: true, points: [counted(100, 30)]);
    final second = await store.create(
      start.add(const Duration(days: 1)),
      offset,
    );
    await save(second, 200, finished: true);
    expect((await store.list()).map((r) => r.id), [second, first]);

    await store.delete(first);
    expect((await store.list()).map((r) => r.id), [second]);
    expect(await store.points(first), isEmpty);
  });
}
