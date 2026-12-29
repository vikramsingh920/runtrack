import 'package:sqflite/sqflite.dart';

import '../tracking/run_tracker.dart';
import '../tracking/track_point.dart';
import 'saved_run.dart';

/// Where runs are kept. Widget tests use one that lives in memory.
abstract class RunStore {
  /// Starts a new run and returns its id.
  Future<int> create(
    DateTime startedAt,
    Duration utcOffset, {
    double? weightKg,
  });

  /// Adds new points and updates the run's totals in one step.
  Future<void> save(
    int id, {
    required RunPoints newPoints,
    required Duration elapsed,
    required double distanceMeters,
    required Duration longestGap,
    bool finished = false,
  });

  Future<void> delete(int id);

  /// Deals with runs that were interrupted. Call only when no run is active.
  Future<void> recover();

  /// Saved runs, newest first.
  Future<List<SavedRun>> list();

  Future<RunPoints> points(int id);

  Future<String?> setting(String key);

  Future<void> setSetting(String key, String value);

  Future<List<StoredEffort>> efforts();

  /// Records a run's best times. A null time means the run has none.
  Future<void> saveEfforts(int runId, Map<int, Duration?> times);

  Future<List<StoredDistance>> distances();

  Future<void> saveDistance(
    int meters, {
    required bool custom,
    Duration? target,
  });

  /// Also forgets the best times over that distance.
  Future<void> deleteDistance(int meters);

  /// Adds the runs that are not here yet, judged by when they started, and
  /// fills in settings and distances that are not set. Does all of it or, if
  /// anything fails, nothing. Returns how many runs were added.
  Future<int> restore(
    Stream<BackedUpRun> runs, {
    required Map<String, String> settings,
    required List<StoredDistance> distances,
  });
}

/// A run from a backup. Its id means nothing here.
typedef BackedUpRun = ({SavedRun run, RunPoints points});

typedef StoredEffort = ({int runId, int meters, Duration? time});
typedef StoredDistance = ({int meters, bool custom, Duration? target});

/// Stores runs in the database built into Android.
class SqfliteRunStore implements RunStore {
  SqfliteRunStore({this._factory, this.path});

  static const _settingsTable =
      'CREATE TABLE settings (key TEXT PRIMARY KEY, value TEXT NOT NULL)';

  static const _effortsTable =
      'CREATE TABLE best_efforts (run_id INTEGER NOT NULL, '
      'meters INTEGER NOT NULL, ms INTEGER, PRIMARY KEY (run_id, meters))';
  static const _distancesTable =
      'CREATE TABLE distances (meters INTEGER PRIMARY KEY, '
      'custom INTEGER NOT NULL, target_ms INTEGER)';

  final DatabaseFactory? _factory;
  final String? path;
  Future<Database>? _opening;

  Future<Database> get _database =>
      _opening ??= _open().catchError((Object error) {
        _opening = null; // try again next time
        throw error;
      });

  Future<Database> _open() async {
    final factory = _factory ?? databaseFactory;
    final file = path ?? '${await factory.getDatabasesPath()}/runtrack.db';
    return factory.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: 3,
        // Only ever adds, so that saved runs are never rewritten.
        onUpgrade: (db, from, to) async {
          if (from < 2) {
            await db.execute('ALTER TABLE runs ADD COLUMN weight_kg REAL');
            await db.execute(_settingsTable);
          }
          if (from < 3) {
            await db.execute(_effortsTable);
            await db.execute(_distancesTable);
          }
        },
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE runs (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              started_at INTEGER NOT NULL,
              utc_offset_minutes INTEGER NOT NULL,
              elapsed_ms INTEGER NOT NULL DEFAULT 0,
              distance_m REAL NOT NULL DEFAULT 0,
              longest_gap_ms INTEGER NOT NULL DEFAULT 0,
              status TEXT NOT NULL,
              weight_kg REAL
            )''');
          await db.execute('''
            CREATE TABLE points (
              run_id INTEGER NOT NULL,
              segment INTEGER NOT NULL,
              latitude REAL NOT NULL,
              longitude REAL NOT NULL,
              time INTEGER NOT NULL,
              altitude REAL NOT NULL,
              accuracy REAL NOT NULL,
              elapsed_ms INTEGER NOT NULL,
              distance_m REAL NOT NULL
            )''');
          await db.execute('CREATE INDEX points_run ON points (run_id)');
          await db.execute(_settingsTable);
          await db.execute(_effortsTable);
          await db.execute(_distancesTable);
        },
      ),
    );
  }

  Future<void> close() async {
    final opening = _opening;
    _opening = null;
    if (opening != null) await (await opening).close();
  }

  @override
  Future<int> create(
    DateTime startedAt,
    Duration utcOffset, {
    double? weightKg,
  }) async {
    final db = await _database;
    return db.insert('runs', {
      'started_at': startedAt.millisecondsSinceEpoch,
      'utc_offset_minutes': utcOffset.inMinutes,
      'status': SavedStatus.recording.name,
      'weight_kg': weightKg,
    });
  }

  @override
  Future<void> save(
    int id, {
    required RunPoints newPoints,
    required Duration elapsed,
    required double distanceMeters,
    required Duration longestGap,
    bool finished = false,
  }) async {
    final db = await _database;
    await db.transaction((txn) async {
      final batch = txn.batch();
      _insertPoints(batch, id, newPoints);
      batch.update(
        'runs',
        {
          'elapsed_ms': elapsed.inMilliseconds,
          'distance_m': distanceMeters,
          'longest_gap_ms': longestGap.inMilliseconds,
          if (finished) 'status': SavedStatus.finished.name,
        },
        where: 'id = ?',
        whereArgs: [id],
      );
      await batch.commit(noResult: true);
    });
  }

  @override
  Future<void> delete(int id) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('points', where: 'run_id = ?', whereArgs: [id]);
      await txn.delete('best_efforts', where: 'run_id = ?', whereArgs: [id]);
      await txn.delete('runs', where: 'id = ?', whereArgs: [id]);
    });
  }

  @override
  Future<void> recover() async {
    final db = await _database;
    final recording = SavedStatus.recording.name;
    await db.transaction((txn) async {
      // Nothing worth keeping.
      await txn.delete(
        'points',
        where: 'run_id IN (SELECT id FROM runs WHERE status = ? AND distance_m <= 0)',
        whereArgs: [recording],
      );
      await txn.delete(
        'runs',
        where: 'status = ? AND distance_m <= 0',
        whereArgs: [recording],
      );
      await txn.update(
        'runs',
        {'status': SavedStatus.recovered.name},
        where: 'status = ?',
        whereArgs: [recording],
      );
    });
  }

  @override
  Future<List<SavedRun>> list() async {
    final db = await _database;
    final rows = await db.query(
      'runs',
      where: 'status != ?',
      whereArgs: [SavedStatus.recording.name],
      orderBy: 'started_at DESC, id DESC',
    );
    return [
      for (final row in rows)
        SavedRun(
          id: row['id']! as int,
          startedAt: DateTime.fromMillisecondsSinceEpoch(
            row['started_at']! as int,
            isUtc: true,
          ),
          utcOffset: Duration(minutes: row['utc_offset_minutes']! as int),
          elapsed: Duration(milliseconds: row['elapsed_ms']! as int),
          distanceMeters: (row['distance_m']! as num).toDouble(),
          longestGap: Duration(milliseconds: row['longest_gap_ms']! as int),
          status: SavedStatus.values.byName(row['status']! as String),
          weightKg: (row['weight_kg'] as num?)?.toDouble(),
        ),
    ];
  }

  @override
  Future<RunPoints> points(int id) async {
    final db = await _database;
    final rows = await db.query(
      'points',
      where: 'run_id = ?',
      whereArgs: [id],
      orderBy: 'rowid',
    );
    return [
      for (final row in rows)
        CountedPoint(
          point: TrackPoint(
            latitude: (row['latitude']! as num).toDouble(),
            longitude: (row['longitude']! as num).toDouble(),
            time: DateTime.fromMillisecondsSinceEpoch(
              row['time']! as int,
              isUtc: true,
            ),
            altitude: (row['altitude']! as num).toDouble(),
            accuracy: (row['accuracy']! as num).toDouble(),
          ),
          segment: row['segment']! as int,
          elapsed: Duration(milliseconds: row['elapsed_ms']! as int),
          distanceMeters: (row['distance_m']! as num).toDouble(),
        ),
    ];
  }

  @override
  Future<String?> setting(String key) async {
    final db = await _database;
    final rows = await db.query('settings', where: 'key = ?', whereArgs: [key]);
    return rows.isEmpty ? null : rows.first['value']! as String;
  }

  @override
  Future<void> setSetting(String key, String value) async {
    final db = await _database;
    await db.insert('settings', {
      'key': key,
      'value': value,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<List<StoredEffort>> efforts() async {
    final db = await _database;
    return [
      for (final row in await db.query('best_efforts'))
        (
          runId: row['run_id']! as int,
          meters: row['meters']! as int,
          time: _duration(row['ms']),
        ),
    ];
  }

  @override
  Future<void> saveEfforts(int runId, Map<int, Duration?> times) async {
    final db = await _database;
    await db.transaction((txn) async {
      // The run may have been deleted while it was being worked out.
      final run = await txn.query('runs', where: 'id = ?', whereArgs: [runId]);
      if (run.isEmpty) return;
      for (final entry in times.entries) {
        await txn.insert('best_efforts', {
          'run_id': runId,
          'meters': entry.key,
          'ms': entry.value?.inMilliseconds,
        }, conflictAlgorithm: ConflictAlgorithm.replace);
      }
    });
  }

  @override
  Future<List<StoredDistance>> distances() async {
    final db = await _database;
    return [
      for (final row in await db.query('distances'))
        (
          meters: row['meters']! as int,
          custom: row['custom'] == 1,
          target: _duration(row['target_ms']),
        ),
    ];
  }

  @override
  Future<void> saveDistance(
    int meters, {
    required bool custom,
    Duration? target,
  }) async {
    final db = await _database;
    await db.insert('distances', {
      'meters': meters,
      'custom': custom ? 1 : 0,
      'target_ms': target?.inMilliseconds,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }

  @override
  Future<void> deleteDistance(int meters) async {
    final db = await _database;
    await db.transaction((txn) async {
      await txn.delete('distances', where: 'meters = ?', whereArgs: [meters]);
      await txn.delete(
        'best_efforts',
        where: 'meters = ?',
        whereArgs: [meters],
      );
    });
  }

  static void _insertPoints(Batch batch, int runId, RunPoints points) {
    for (final counted in points) {
      batch.insert('points', {
        'run_id': runId,
        'segment': counted.segment,
        'latitude': counted.point.latitude,
        'longitude': counted.point.longitude,
        'time': counted.point.time.millisecondsSinceEpoch,
        'altitude': counted.point.altitude,
        'accuracy': counted.point.accuracy,
        'elapsed_ms': counted.elapsed.inMilliseconds,
        'distance_m': counted.distanceMeters,
      });
    }
  }

  @override
  Future<int> restore(
    Stream<BackedUpRun> runs, {
    required Map<String, String> settings,
    required List<StoredDistance> distances,
  }) async {
    final db = await _database;
    return db.transaction((txn) async {
      final here = {
        for (final row in await txn.query('runs', columns: ['started_at']))
          row['started_at']! as int,
      };
      var added = 0;
      await for (final (:run, :points) in runs) {
        final started = run.startedAt.millisecondsSinceEpoch;
        if (!here.add(started)) continue;
        final id = await txn.insert('runs', {
          'started_at': started,
          'utc_offset_minutes': run.utcOffset.inMinutes,
          'elapsed_ms': run.elapsed.inMilliseconds,
          'distance_m': run.distanceMeters,
          'longest_gap_ms': run.longestGap.inMilliseconds,
          'status': run.status.name,
          'weight_kg': run.weightKg,
        });
        final batch = txn.batch();
        _insertPoints(batch, id, points);
        await batch.commit(noResult: true);
        added++;
      }
      for (final MapEntry(:key, :value) in settings.entries) {
        // Empty means that it was removed.
        await txn.delete(
          'settings',
          where: "key = ? AND value = ''",
          whereArgs: [key],
        );
        await txn.insert('settings', {
          'key': key,
          'value': value,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
      }
      for (final distance in distances) {
        final target = distance.target?.inMilliseconds;
        await txn.insert('distances', {
          'meters': distance.meters,
          'custom': distance.custom ? 1 : 0,
          'target_ms': target,
        }, conflictAlgorithm: ConflictAlgorithm.ignore);
        await txn.update(
          'distances',
          {'target_ms': target},
          where: 'meters = ? AND target_ms IS NULL',
          whereArgs: [distance.meters],
        );
      }
      return added;
    });
  }

  static Duration? _duration(Object? ms) =>
      ms == null ? null : Duration(milliseconds: ms as int);
}
