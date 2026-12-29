import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/best/best_times.dart';
import 'package:runtrack/history/run_history.dart';
import 'package:runtrack/history/run_store.dart';
import 'package:runtrack/tracking/run_tracker.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fakes.dart';

/// A year or more of running, on a real database.
void main() {
  test('best times for 200 runs of 10 km', () async {
    sqfliteFfiInit();
    final folder = Directory.systemTemp.createTempSync('runtrack_speed');
    final store = SqfliteRunStore(
      factory: databaseFactoryFfi,
      path: '${folder.path}/runs.db',
    );
    addTearDown(() async {
      await store.close();
      folder.deleteSync(recursive: true);
    });
    final start = DateTime.utc(2026, 1, 1, 6);
    final points = [
      for (var at = 0.0; at <= 10010; at += 5)
        CountedPoint(
          point: pointAt(start, north: at),
          segment: 0,
          elapsed: Duration(milliseconds: (at * 360).round()),
          distanceMeters: at,
        ),
    ];
    for (var i = 0; i < 200; i++) {
      final id = await store.create(
        start.add(Duration(days: i)),
        Duration.zero,
      );
      await store.save(
        id,
        newPoints: points,
        elapsed: points.last.elapsed,
        distanceMeters: points.last.distanceMeters,
        longestGap: Duration.zero,
        finished: true,
      );
    }

    final history = RunHistory(store);
    await history.load();
    var watch = Stopwatch()..start();
    final times = BestTimes(history);
    await times.settled;
    final first = watch.elapsedMilliseconds;
    expect(times.efforts(10000), hasLength(200));
    times.dispose();

    watch = Stopwatch()..start();
    final again = BestTimes(history);
    await again.settled;
    final later = watch.elapsedMilliseconds;
    again.dispose();
    // ignore: avoid_print
    print('first time $first ms, afterwards $later ms');
  }, timeout: const Timeout(Duration(minutes: 3)));
}
