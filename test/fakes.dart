import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/backup/backup_controller.dart';
import 'package:runtrack/backup/backup_files.dart';
import 'package:runtrack/best/best_times.dart';
import 'package:runtrack/history/run_history.dart';
import 'package:runtrack/history/run_store.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/main.dart';
import 'package:runtrack/settings/app_settings.dart';
import 'package:runtrack/share/sharer.dart';
import 'package:runtrack/tracking/location_source.dart';
import 'package:runtrack/tracking/run_service.dart';
import 'package:runtrack/tracking/track_point.dart';
import 'package:runtrack/tracking/tracking_services.dart';

/// Roughly one metre of latitude, in degrees.
const metre = 1 / 111194.93;

/// A point [north] and [east] metres from a spot on the equator.
TrackPoint pointAt(
  DateTime time, {
  double north = 0,
  double east = 0,
  double accuracy = 5,
  double? speed,
}) => TrackPoint(
  latitude: north * metre,
  longitude: east * metre,
  time: time,
  accuracy: accuracy,
  speed: speed,
);

class FakeClock {
  DateTime now = DateTime.utc(2026, 1, 1, 6);
  void advance(int seconds) => now = now.add(Duration(seconds: seconds));
}

class FakeLocationSource implements LocationSource {
  LocationStatus status = LocationStatus.ready;
  final controller = StreamController<TrackPoint>.broadcast();
  final opened = <LocationStatus>[];
  final asked = <bool>[];

  @override
  Future<LocationStatus> prepare({required bool askPermission}) async {
    asked.add(askPermission);
    return status;
  }

  @override
  Stream<TrackPoint> positions() => controller.stream;

  @override
  Future<void> openSettings(LocationStatus problem) async =>
      opened.add(problem);
}

class FakeRunService implements RunService {
  /// Every start, update and stop, in order.
  final calls = <String>[];
  final shown = <RunSnapshot>[];
  bool startWorks = true;
  bool notificationsAllowed = true;
  bool restricted = false;
  int backgroundRequests = 0;
  VoidCallback? onToggle;
  VoidCallback? onFailed;

  @override
  Future<bool> start(RunSnapshot run) async {
    calls.add('start');
    shown.add(run);
    return startWorks;
  }

  @override
  Future<void> update(RunSnapshot run) async {
    calls.add('update');
    shown.add(run);
  }

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<bool> requestNotifications() async => notificationsAllowed;

  @override
  Future<bool> batteryRestricted() async => restricted;

  @override
  Future<void> allowBackground() async => backgroundRequests++;

  @override
  void listen({VoidCallback? onToggle, VoidCallback? onFailed}) {
    this.onToggle = onToggle;
    this.onFailed = onFailed;
  }
}

/// Runs kept in memory.
class FakeRunStore implements RunStore {
  final runs = <int, SavedRun>{};
  final saved = <int, RunPoints>{};

  /// While true, every write fails, like a full phone.
  bool full = false;
  int saves = 0;
  int _nextId = 1;

  void _write() {
    if (full) throw Exception('no space left');
  }

  /// Puts a run in place as if it had been saved earlier.
  int add(
    DateTime startedAt, {
    double meters = 1000,
    Duration elapsed = const Duration(minutes: 6),
    SavedStatus status = SavedStatus.finished,
    Duration utcOffset = Duration.zero,
    double? weightKg,
  }) {
    final id = _nextId++;
    runs[id] = SavedRun(
      id: id,
      startedAt: startedAt,
      utcOffset: utcOffset,
      elapsed: elapsed,
      distanceMeters: meters,
      longestGap: const Duration(seconds: 2),
      status: status,
      weightKg: weightKg,
    );
    saved[id] = [];
    return id;
  }

  @override
  Future<int> create(
    DateTime startedAt,
    Duration utcOffset, {
    double? weightKg,
  }) async {
    _write();
    return add(
      startedAt,
      meters: 0,
      elapsed: Duration.zero,
      status: SavedStatus.recording,
      utcOffset: utcOffset,
      weightKg: weightKg,
    );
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
    _write();
    saves++;
    final run = runs[id]!;
    saved[id]!.addAll(newPoints);
    runs[id] = SavedRun(
      id: id,
      startedAt: run.startedAt,
      utcOffset: run.utcOffset,
      elapsed: elapsed,
      distanceMeters: distanceMeters,
      longestGap: longestGap,
      status: finished ? SavedStatus.finished : run.status,
      weightKg: run.weightKg,
    );
  }

  @override
  Future<void> delete(int id) async {
    _write();
    runs.remove(id);
    efforted.removeWhere((key, _) => key.$1 == id);
    saved.remove(id);
  }

  @override
  Future<void> recover() async {}

  @override
  Future<List<SavedRun>> list() async =>
      runs.values.where((r) => r.status != SavedStatus.recording).toList()
        ..sort((a, b) => b.startedAt.compareTo(a.startedAt));

  final settings = <String, String>{};

  @override
  Future<String?> setting(String key) async => settings[key];

  @override
  Future<void> setSetting(String key, String value) async {
    _write();
    settings[key] = value;
  }

  /// Best times by run and distance, and the chosen distances.
  final efforted = <(int, int), Duration?>{};
  final chosen = <int, StoredDistance>{};

  /// Runs whose points were read, to check nothing is worked out twice.
  final pointsRead = <int>[];
  final unreadable = <int>{};

  @override
  Future<List<StoredEffort>> efforts() async => [
    for (final e in efforted.entries)
      (runId: e.key.$1, meters: e.key.$2, time: e.value),
  ];

  @override
  Future<void> saveEfforts(int runId, Map<int, Duration?> times) async {
    _write();
    if (!runs.containsKey(runId)) return;
    for (final e in times.entries) {
      efforted[(runId, e.key)] = e.value;
    }
  }

  @override
  Future<List<StoredDistance>> distances() async => [...chosen.values];

  @override
  Future<void> saveDistance(
    int meters, {
    required bool custom,
    Duration? target,
  }) async {
    _write();
    chosen[meters] = (meters: meters, custom: custom, target: target);
  }

  @override
  Future<void> deleteDistance(int meters) async {
    _write();
    chosen.remove(meters);
    efforted.removeWhere((key, _) => key.$2 == meters);
  }

  @override
  Future<int> restore(
    Stream<BackedUpRun> runs, {
    required Map<String, String> settings,
    required List<StoredDistance> distances,
  }) async {
    final all = await runs.toList();
    _write();
    var added = 0;
    for (final (:run, :points) in all) {
      if (this.runs.values.any((r) => r.startedAt == run.startedAt)) continue;
      final id = add(
        run.startedAt,
        meters: run.distanceMeters,
        elapsed: run.elapsed,
        status: run.status,
        utcOffset: run.utcOffset,
        weightKg: run.weightKg,
      );
      saved[id] = points;
      added++;
    }
    settings.forEach(
      (key, value) => this.settings.putIfAbsent(key, () => value),
    );
    for (final d in distances) {
      chosen.putIfAbsent(d.meters, () => d);
    }
    return added;
  }

  bool pointsFail = false;

  @override
  Future<RunPoints> points(int id) async {
    pointsRead.add(id);
    if (pointsFail || unreadable.contains(id)) throw Exception('unreadable');
    return saved[id] ?? [];
  }
}

/// Saves to and opens from a folder on the laptop.
class FakeBackupFiles implements BackupFiles {
  late final root = Directory.systemTemp.createTempSync('runtrack_backup');

  /// What the runner picked to restore, and what has been saved.
  File? picked;
  File? kept;
  String? keptName;
  bool cancel = false;
  bool fail = false;

  void remove() => root.deleteSync(recursive: true);

  @override
  Future<Directory> folder() async =>
      Directory('${root.path}/temp')..createSync();

  /// Temporary files that were left behind.
  List<FileSystemEntity> get leftovers {
    final temp = Directory('${root.path}/temp');
    return temp.existsSync() ? temp.listSync() : [];
  }

  @override
  Future<bool> save(File file, String name) async {
    if (cancel) return false;
    if (fail) throw const FileSystemException('no space left');
    keptName = name;
    kept = file.copySync('${root.path}/$name');
    return true;
  }

  @override
  Future<File?> open() async {
    if (cancel) return null;
    return picked!.copySync('${(await folder()).path}/restore.gz');
  }
}

class FakeSharer implements Sharer {
  final shared = <Uint8List>[];

  @override
  Future<void> share(Uint8List png) async => shared.add(png);
}

/// The whole app with fake GPS, clock and tracking service.
class FakeApp {
  final store = FakeRunStore();
  late final history = RunHistory(store, clock: () => clock.now);
  late final settings = AppSettings(store);
  final files = FakeBackupFiles();
  final sharer = FakeSharer();
  late final backup = BackupController(
    history,
    settings,
    files: files,
    clock: () => clock.now,
  );
  late final bestTimes = BestTimes(history, clock: () => clock.now);

  final source = FakeLocationSource();
  final clock = FakeClock();
  final service = FakeRunService();

  Future<void> pump(
    WidgetTester tester, {
    Widget app = const RunTrackApp(),
  }) async {
    await history.load();
    await settings.load();
    await backup.load();
    await tester.pumpWidget(
      TrackingServices(
        history: history,
        settings: settings,
        bestTimes: bestTimes,
        backup: backup,
        sharer: sharer,
        mapTiles: (_) => const SizedBox.expand(),
        source: source,
        clock: () => clock.now,
        service: service,
        child: app,
      ),
    );
  }
}
