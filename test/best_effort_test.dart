import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/analysis/best_effort.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';

/// Points given as (metres, seconds of running time).
RunPoints run(List<(double, double)> at) => [
  for (final (meters, seconds) in at)
    CountedPoint(
      point: pointAt(DateTime.utc(2026), north: meters),
      segment: 0,
      elapsed: Duration(milliseconds: (seconds * 1000).round()),
      distanceMeters: meters,
    ),
];

int? best(RunPoints points, double meters) =>
    fastestStretch(points, meters)?.inSeconds;

void main() {
  test('at the start, middle and end of a run', () {
    expect(best(run([(0, 0), (1000, 300), (3000, 1100)]), 1000), 300);
    expect(
      best(run([(0, 0), (1000, 400), (2000, 650), (3000, 1100)]), 1000),
      250,
    );
    expect(best(run([(0, 0), (2000, 800), (3000, 1070)]), 1000), 270);
  });

  test('between points', () {
    // 500 m slow, 1000 m fast, 500 m slow, with points that do not line up.
    final points = run([(0, 0), (500, 200), (1500, 500), (2000, 700)]);
    expect(best(points, 800), 240);
    expect(best(points, 1200), 380);
  });

  test('exact distance, and slightly short', () {
    expect(best(run([(0, 0), (600, 180), (1000, 310)]), 1000), 310);
    expect(best(run([(0, 0), (999.9, 310)]), 1000), isNull);
    expect(best(const [], 1000), isNull);
  });

  test('standing still or pausing next to the stretch is left out', () {
    // Waited from 4 s to 60 s at the start and after finishing the km.
    final points = run([(0, 4), (0, 60), (1000, 360), (1000, 500)]);
    expect(best(points, 1000), 300);
    // A wait in the middle of the stretch counts.
    expect(best(run([(0, 0), (500, 150), (500, 250), (1000, 400)]), 1000), 400);
  });

  test('a stretch faster than 2:00 /km is ignored', () {
    final car = run([(0, 0), (1000, 100), (2000, 460)]);
    expect(best(car, 1000), greaterThanOrEqualTo(120));
    expect(best(run([(0, 0), (1000, 119)]), 1000), isNull);
    expect(best(run([(0, 0), (1000, 120)]), 1000), 120);
  });

  test('agrees with checking every metre, on random runs', () {
    for (var seed = 0; seed < 40; seed++) {
      final random = Random(seed);
      var meters = 0.0;
      var seconds = 0.0;
      final at = [(0.0, 0.0)];
      while (meters < 2000) {
        final still = random.nextInt(10) == 0;
        final step = still ? 0.0 : 1.0 + random.nextInt(40);
        meters += step;
        seconds += still
            ? random.nextInt(30)
            : step * (0.2 + random.nextDouble());
        at.add((meters, seconds));
      }
      final points = run(at);

      // Time at a distance: first arrival, or last departure.
      double time(double d, {required bool leaving}) {
        final i = leaving
            ? points.lastIndexWhere((p) => p.distanceMeters <= d)
            : points.indexWhere((p) => p.distanceMeters >= d);
        final a = leaving ? i : i - 1;
        if (points[i].distanceMeters == d) {
          return points[i].elapsed.inMilliseconds.toDouble();
        }
        final from = points[a], to = points[a + 1];
        final share =
            (d - from.distanceMeters) /
            (to.distanceMeters - from.distanceMeters);
        return from.elapsed.inMilliseconds +
            (to.elapsed - from.elapsed).inMilliseconds * share;
      }

      var slow = double.infinity;
      for (var start = 0; start + 1000 <= meters; start++) {
        final taken =
            time(start + 1000, leaving: false) -
            time(start.toDouble(), leaving: true);
        if (taken >= 120000) slow = min(slow, taken);
      }
      final found = fastestStretch(points, 1000)!.inMilliseconds;
      expect(found, closeTo(slow, 2), reason: 'seed $seed');
    }
  });
}
