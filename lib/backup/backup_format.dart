import 'dart:convert';
import 'dart:io';

import '../history/run_store.dart';
import '../history/saved_run.dart';
import '../settings/app_settings.dart';
import '../tracking/run_tracker.dart';
import '../tracking/track_point.dart';

/// A backup is gzipped text: a heading line, a line for each run, and an end
/// line with the number of runs, so that a cut-off file is noticed.
const backupFormat = 1;

/// Why a file cannot be restored, in words for the runner.
class BackupProblem implements Exception {
  const BackupProblem(this.message);

  static const notBackup = BackupProblem('This is not a RunTrack backup.');
  static const damaged = BackupProblem(
    'This backup is damaged or incomplete, so nothing was restored.',
  );
  static const newer = BackupProblem(
    'This backup was made by a newer version of RunTrack. Update the app '
    'first.',
  );

  final String message;

  @override
  String toString() => message;
}

class BackupHeading {
  const BackupHeading({
    required this.created,
    required this.settings,
    required this.distances,
  });

  final DateTime created;
  final Map<String, String> settings;
  final List<StoredDistance> distances;
}

class BackupContents {
  const BackupContents(this.heading, this.starts);

  final BackupHeading heading;

  /// When each run started.
  final List<DateTime> starts;
}

/// Writes [runs] and the runner's choices to [file].
Future<void> writeBackup(
  File file,
  RunStore store,
  List<SavedRun> runs,
  DateTime now,
) => _lines(
  store,
  runs,
  now,
).transform(utf8.encoder).transform(gzip.encoder).pipe(file.openWrite());

Stream<String> _lines(
  RunStore store,
  List<SavedRun> runs,
  DateTime now,
) async* {
  final settings = <String, String>{};
  for (final key in AppSettings.backedUp) {
    final value = await store.setting(key);
    if (value != null && value.isNotEmpty) settings[key] = value;
  }
  yield _line({
    'app': 'RunTrack',
    'format': backupFormat,
    'created': now.millisecondsSinceEpoch,
    'settings': settings,
    'distances': [
      for (final d in await store.distances())
        {
          'meters': d.meters,
          'custom': d.custom,
          'target': d.target?.inMilliseconds,
        },
    ],
  });
  for (final run in runs) {
    yield _line(_encodeRun(run, await store.points(run.id)));
  }
  yield _line({'end': true, 'runs': runs.length});
}

String _line(Object value) => '${jsonEncode(value)}\n';

Map<String, Object?> _encodeRun(SavedRun run, RunPoints points) => {
  'started': run.startedAt.millisecondsSinceEpoch,
  'offset': run.utcOffset.inMinutes,
  'elapsed': run.elapsed.inMilliseconds,
  'distance': run.distanceMeters,
  'gap': run.longestGap.inMilliseconds,
  'status': run.status.name,
  'weight': run.weightKg,
  'points': [
    for (final p in points)
      [
        p.segment,
        p.point.latitude,
        p.point.longitude,
        p.point.time.millisecondsSinceEpoch,
        // Text cannot hold an infinite number. Zero means unknown.
        p.point.altitude.isFinite ? p.point.altitude : 0,
        p.point.accuracy.isFinite ? p.point.accuracy : 0,
        p.elapsed.inMilliseconds,
        p.distanceMeters,
      ],
  ],
};

/// Reads the whole file. Throws a [BackupProblem] if any of it is wrong.
Future<BackupContents> checkBackup(File file) async {
  BackupHeading? heading;
  final starts = <DateTime>[];
  await _read(
    file,
    (h) => heading = h,
  ).forEach((backed) => starts.add(backed.run.startedAt));
  return BackupContents(heading!, starts);
}

/// The runs in a backup, one at a time.
Stream<BackedUpRun> backupRuns(File file) => _read(file, (_) {});

Stream<BackedUpRun> _read(
  File file,
  void Function(BackupHeading) onHeading,
) async* {
  var started = false;
  var ended = false;
  var count = 0;
  var compressed = false;
  try {
    compressed = await _isGzip(file);
    final lines = file
        .openRead()
        .transform(gzip.decoder)
        .transform(utf8.decoder)
        .transform(const LineSplitter());
    await for (final line in lines) {
      if (ended) throw BackupProblem.damaged;
      final json = jsonDecode(line) as Map<String, Object?>;
      if (!started) {
        if (json['app'] != 'RunTrack') throw BackupProblem.notBackup;
        started = true;
        if ((json['format']! as int) > backupFormat) throw BackupProblem.newer;
        onHeading(_decodeHeading(json));
      } else if (json['end'] == true) {
        if (json['runs'] != count) throw BackupProblem.damaged;
        ended = true;
      } else {
        count++;
        yield _decodeRun(json);
      }
    }
  } on BackupProblem {
    rethrow;
  } on FileSystemException {
    rethrow;
  } catch (_) {
    // Bad compression, text or values. The kind of error does not matter.
    throw started || compressed
        ? BackupProblem.damaged
        : BackupProblem.notBackup;
  }
  // A compressed file that stops before the heading was cut off.
  if (!started && !compressed) throw BackupProblem.notBackup;
  if (!ended) throw BackupProblem.damaged;
}

Future<bool> _isGzip(File file) async {
  final start = await file.openRead(0, 2).expand((bytes) => bytes).toList();
  return start.length == 2 && start[0] == 0x1f && start[1] == 0x8b;
}

BackupHeading _decodeHeading(Map<String, Object?> json) => BackupHeading(
  created: _time(json['created']),
  settings: {
    for (final entry in (json['settings']! as Map<String, Object?>).entries)
      if (AppSettings.backedUp.contains(entry.key))
        entry.key: entry.value! as String,
  },
  distances: [
    for (final d in (json['distances']! as List).cast<Map<String, Object?>>())
      (
        meters: _number(d['meters'], 1, 1000000).toInt(),
        custom: d['custom']! as bool,
        target: d['target'] == null ? null : _duration(d['target']),
      ),
  ],
);

BackedUpRun _decodeRun(Map<String, Object?> json) {
  final status = SavedStatus.values.byName(json['status']! as String);
  if (status == SavedStatus.recording) throw BackupProblem.damaged;
  final weight = json['weight'];
  return (
    run: SavedRun(
      id: 0, // given a new one when it is added
      startedAt: _time(json['started']),
      utcOffset: Duration(
        minutes: _number(json['offset'], -24 * 60, 24 * 60).toInt(),
      ),
      elapsed: _duration(json['elapsed']),
      distanceMeters: _number(json['distance'], 0, 1e8),
      longestGap: _duration(json['gap']),
      status: status,
      weightKg: weight == null ? null : _number(weight, 1, 1000),
    ),
    points: [
      for (final p in (json['points']! as List).cast<List<Object?>>())
        CountedPoint(
          segment: _number(p[0], 0, 1e9).toInt(),
          point: TrackPoint(
            latitude: _number(p[1], -90, 90),
            longitude: _number(p[2], -180, 180),
            time: _time(p[3]),
            altitude: _number(p[4], -1e6, 1e6),
            accuracy: _number(p[5], 0, 1e6),
          ),
          elapsed: _duration(p[6]),
          distanceMeters: _number(p[7], 0, 1e8),
        ),
    ],
  );
}

double _number(Object? value, double min, double max) {
  final number = (value! as num).toDouble();
  if (!(number >= min && number <= max)) throw BackupProblem.damaged;
  return number;
}

DateTime _time(Object? value) =>
    DateTime.fromMillisecondsSinceEpoch(value! as int, isUtc: true);

Duration _duration(Object? value) => Duration(milliseconds: value! as int);
