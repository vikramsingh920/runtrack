import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/backup/backup_controller.dart';
import 'package:runtrack/backup/backup_format.dart';
import 'package:runtrack/history/run_history.dart';
import 'package:runtrack/history/run_store.dart';
import 'package:runtrack/settings/app_settings.dart';
import 'package:runtrack/tracking/run_tracker.dart';
import 'package:runtrack/tracking/track_point.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

/// One phone, with a real database.
class Phone {
  Phone(Directory folder, String name, this.clock)
    : store = SqfliteRunStore(
        factory: databaseFactoryFfi,
        path: '${folder.path}/$name.db',
      );

  final SqfliteRunStore store;
  final FakeClock clock;
  final files = FakeBackupFiles();
  late final history = RunHistory(store, clock: () => clock.now);
  late final settings = AppSettings(store);
  late final backup = BackupController(
    history,
    settings,
    files: files,
    clock: () => clock.now,
  );

  Future<void> open() async {
    await history.load();
    await settings.load();
    await backup.load();
  }

  Future<int> run(DateTime start, {int points = 3}) async {
    final id = await store.create(
      start,
      const Duration(hours: 5, minutes: 30),
      weightKg: 70,
    );
    await store.save(
      id,
      newPoints: [
        for (var i = 0; i < points; i++)
          CountedPoint(
            point: TrackPoint(
              latitude: 12.3456789 + i * 0.00005,
              longitude: -77.1234567,
              time: start.add(Duration(seconds: i * 2)),
              altitude: 900.5,
              accuracy: 4.5,
            ),
            segment: i ~/ 1000,
            elapsed: Duration(seconds: i * 2),
            distanceMeters: i * 5.5,
          ),
      ],
      elapsed: Duration(seconds: points * 2),
      distanceMeters: points * 5.5,
      longestGap: const Duration(seconds: 3),
      finished: true,
    );
    await history.reload();
    return id;
  }

  /// Everything saved, apart from ids.
  Future<Object> contents() async => [
    for (final run in await store.list())
      [
        run.startedAt,
        run.utcOffset,
        run.elapsed,
        run.distanceMeters,
        run.longestGap,
        run.status,
        run.weightKg,
        for (final p in await store.points(run.id))
          [
            p.segment,
            p.point.latitude,
            p.point.longitude,
            p.point.time,
            p.point.altitude,
            p.point.accuracy,
            p.elapsed,
            p.distanceMeters,
          ],
      ],
    await store.distances(),
    await store.setting('weight_kg'),
    await store.setting('month_goal_km'),
  ];
}

void main() {
  sqfliteFfiInit();
  late Directory folder;
  late FakeClock clock;
  late Phone phone;
  late Phone other;
  final start = DateTime.utc(2026, 1, 1, 1, 30);

  setUp(() async {
    folder = Directory.systemTemp.createTempSync('runtrack_backup_test');
    clock = FakeClock();
    phone = Phone(folder, 'one', clock);
    other = Phone(folder, 'two', clock);
    await phone.open();
    await other.open();
  });

  tearDown(() async {
    await phone.store.close();
    await other.store.close();
    phone.files.remove();
    other.files.remove();
    folder.deleteSync(recursive: true);
  });

  /// A backup of two runs and some choices.
  Future<File> makeBackup() async {
    await phone.run(start);
    await phone.run(start.add(const Duration(days: 1)));
    await phone.settings.setWeight(70);
    await phone.settings.setMonthGoal(60);
    await phone.store.saveDistance(2000, custom: true);
    await phone.store.saveDistance(
      5000,
      custom: false,
      target: const Duration(minutes: 25),
    );
    expect(await phone.backup.backUp(), 2);
    return phone.files.kept!;
  }

  Future<RestoreOffer> offer(Phone to, File file) async {
    to.files.picked = file;
    return (await to.backup.openBackup())!;
  }

  /// The backup with its lines changed, compressed again.
  File changed(File file, List<String> Function(List<String>) change) {
    final lines = const LineSplitter().convert(
      utf8.decode(gzip.decode(file.readAsBytesSync())),
    );
    final text = change(lines).map((line) => '$line\n').join();
    return File('${folder.path}/changed.gz')
      ..writeAsBytesSync(gzip.encode(utf8.encode(text)));
  }

  test('a backup restores everything to an empty phone', () async {
    final file = await makeBackup();
    expect(phone.files.keptName, 'RunTrack-2026-01-01.gz');
    expect(phone.files.leftovers, isEmpty);

    final found = await offer(other, file);
    expect((found.total, found.missing), (2, 2));
    expect(await other.backup.restore(found), 2);
    expect(await other.contents(), await phone.contents());
    expect(other.history.runs.length, 2);
    expect(other.settings.weightKg, 70);
    expect(other.settings.monthGoalKm, 60);
    expect(other.backup.unsavedRuns, 0);
    expect(other.files.leftovers, isEmpty);
  });

  test('restore only adds what is missing, and keeps this phone', () async {
    final file = await makeBackup();
    await other.run(start, points: 9); // the same start time
    await other.run(start.add(const Duration(days: 5)));
    await other.settings.setWeight(80);
    await other.store.saveDistance(
      5000,
      custom: false,
      target: const Duration(minutes: 30),
    );

    final found = await offer(other, file);
    expect(found.missing, 1);
    expect(await other.backup.restore(found), 1);
    expect(other.history.runs.length, 3);
    final same = other.history.runs.last;
    expect((await other.store.points(same.id)).length, 9);
    expect(other.settings.weightKg, 80);
    expect(other.settings.monthGoalKm, 60);
    expect((await other.store.distances()).map((d) => (d.meters, d.target)), [
      (2000, null),
      (5000, const Duration(minutes: 30)),
    ]);

    // The same file again adds nothing.
    final again = await offer(other, file);
    expect(again.missing, 0);
    await other.backup.discard(again);
    expect(other.files.leftovers, isEmpty);
  });

  test('a deleted run comes back, and a removed goal is filled in', () async {
    final file = await makeBackup();
    final first = phone.history.runs.first;
    await phone.history.delete(first.id);
    await phone.settings.setMonthGoal(null);
    expect(await phone.backup.restore(await offer(phone, file)), 1);
    expect(phone.history.runs.length, 2);
    expect(phone.settings.monthGoalKm, 60);
  });

  test('a failure halfway changes nothing', () async {
    final file = await makeBackup();
    final found = await offer(other, file);
    // Cut the copy after it has been checked.
    final lines = const LineSplitter().convert(
      utf8.decode(gzip.decode(found.file.readAsBytesSync())),
    );
    found.file.writeAsBytesSync(
      gzip.encode(utf8.encode('${lines[0]}\n${lines[1]}\nrubbish\n')),
    );
    await expectLater(
      other.backup.restore(found),
      throwsA(same(BackupProblem.damaged)),
    );
    expect(await other.store.list(), isEmpty);
    expect(await other.store.distances(), isEmpty);
    expect(await other.store.setting('weight_kg'), isNull);
    expect(other.backup.busy, isFalse);
  });

  test('bad files are refused', () async {
    final file = await makeBackup();
    final bytes = file.readAsBytesSync();
    Future<void> refused(File bad, BackupProblem problem) async {
      other.files.picked = bad;
      await expectLater(other.backup.openBackup(), throwsA(same(problem)));
      expect(other.files.leftovers, isEmpty);
    }

    File raw(List<int> content) =>
        File('${folder.path}/bad.gz')..writeAsBytesSync(content);

    await refused(raw([]), BackupProblem.notBackup);
    await refused(raw(utf8.encode('a photo')), BackupProblem.notBackup);
    await refused(
      raw(gzip.encode(utf8.encode('{"other":1}\n'))),
      BackupProblem.notBackup,
    );
    await refused(raw(bytes.sublist(0, 12)), BackupProblem.damaged);
    await refused(
      raw(bytes.sublist(0, bytes.length ~/ 2)),
      BackupProblem.damaged,
    );
    // No end line, a run missing, and a value that cannot be.
    await refused(
      changed(file, (l) => l.sublist(0, l.length - 1)),
      BackupProblem.damaged,
    );
    await refused(
      changed(file, (l) => [l[0], l[1], l.last]),
      BackupProblem.damaged,
    );
    await refused(
      changed(
        file,
        (l) => [for (final line in l) line.replaceAll('12.34', '912.34')],
      ),
      BackupProblem.damaged,
    );
    await refused(
      changed(
        file,
        (l) => [l[0].replaceAll('"format":1', '"format":2'), ...l.skip(1)],
      ),
      BackupProblem.newer,
    );
    expect(await other.store.list(), isEmpty);
  });

  test('a backup that was not saved does not count', () async {
    await expectLater(phone.backup.backUp(), throwsA(isA<BackupProblem>()));
    await phone.run(start);
    phone.files.cancel = true;
    expect(await phone.backup.backUp(), isNull);
    phone.files
      ..cancel = false
      ..fail = true;
    await expectLater(
      phone.backup.backUp(),
      throwsA(isA<FileSystemException>()),
    );
    expect(phone.backup.lastBackup, isNull);
    expect(phone.backup.unsavedRuns, 1);
    expect(phone.files.leftovers, isEmpty);
    expect(phone.backup.busy, isFalse);
  });

  test('reminds after 14 days without a backup', () async {
    await phone.run(start);
    clock.now = start.add(const Duration(days: 13, hours: 23));
    expect(phone.backup.due, isFalse);
    clock.now = start.add(const Duration(days: 14));
    expect(phone.backup.due, isTrue);

    await phone.backup.later();
    expect(phone.backup.due, isFalse);
    clock.now = clock.now.add(const Duration(days: 3));
    expect(phone.backup.due, isTrue);

    await phone.backup.backUp();
    expect(phone.backup.due, isFalse);
    clock.now = clock.now.add(const Duration(days: 30));
    expect(phone.backup.due, isFalse); // nothing new
    await phone.run(clock.now);
    expect(phone.backup.due, isTrue);

    // Kept after a restart.
    final again = BackupController(
      phone.history,
      phone.settings,
      files: phone.files,
      clock: () => clock.now,
    );
    await again.load();
    expect(again.unsavedRuns, 1);
    expect(again.lastBackup, phone.backup.lastBackup);
  });

  test('200 runs of 10 km', () async {
    // 2000 points each.
    final id = await phone.run(start, points: 2000);
    final points = await phone.store.points(id);
    for (var i = 1; i < 200; i++) {
      final next = await phone.store.create(
        start.add(Duration(days: i)),
        Duration.zero,
      );
      await phone.store.save(
        next,
        newPoints: points,
        elapsed: const Duration(hours: 1),
        distanceMeters: 10000,
        longestGap: Duration.zero,
        finished: true,
      );
    }
    await phone.history.reload();
    var watch = Stopwatch()..start();
    expect(await phone.backup.backUp(), 200);
    final made = watch.elapsedMilliseconds;
    watch = Stopwatch()..start();
    final found = await offer(other, phone.files.kept!);
    expect(await other.backup.restore(found), 200);
    // ignore: avoid_print
    print(
      'backup $made ms, restore ${watch.elapsedMilliseconds} ms, '
      '${phone.files.kept!.lengthSync() ~/ 1024} KB',
    );
  }, timeout: const Timeout(Duration(minutes: 5)));
}
