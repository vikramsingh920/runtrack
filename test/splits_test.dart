import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/analysis/splits.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';

/// Points given as (metres, seconds of running time).
RunPoints run(List<(double, int)> at) => [
  for (final (meters, seconds) in at)
    CountedPoint(
      point: pointAt(
        DateTime.utc(2026).add(Duration(seconds: seconds)),
        north: meters,
      ),
      segment: 0,
      elapsed: Duration(seconds: seconds),
      distanceMeters: meters,
    ),
];

List<int> seconds(List<KmSplit> splits) => [
  for (final s in splits) s.time.inSeconds,
];

void main() {
  test('exact kilometres', () {
    final splits = splitsFor(
      run([(0, 0), (1000, 360), (2000, 700)]),
      const Duration(seconds: 700),
    );
    expect(seconds(splits), [360, 340]);
    expect(splits.every((s) => s.full), isTrue);
    expect(extremes(splits), (fastest: 1, slowest: 0));
  });

  test('a kilometre ending between points, with a part kilometre', () {
    final splits = splitsFor(
      run([(0, 0), (900, 270), (1100, 350), (1400, 440)]),
      const Duration(seconds: 440),
    );
    expect(seconds(splits), [310, 130]);
    expect(splits.last.meters, closeTo(400, 1e-9));
    expect(splits.last.full, isFalse);
    expect(splits.last.secondsPerKm, closeTo(325, 0.01));
    expect(extremes(splits), isNull); // only one full kilometre
  });

  test('one long step over several kilometres', () {
    final splits = splitsFor(
      run([(0, 0), (500, 150), (2500, 750)]),
      const Duration(seconds: 750),
    );
    expect(seconds(splits), [300, 300, 150]);
    expect(extremes(splits), isNull); // equal times
  });

  test('a pause or gap adds no distance, and times still add up', () {
    // Paused at 600 m: running time does not move on until the resume.
    final splits = splitsFor(
      run([(0, 4), (600, 200), (600, 201), (1600, 540), (2005, 660)]),
      const Duration(seconds: 665),
    );
    expect(splits.length, 2); // the last 5 m is not listed
    final total = splits.fold(Duration.zero, (t, s) => t + s.time);
    expect(total.inSeconds, lessThanOrEqualTo(665));
    expect(splits.first.time.inMilliseconds, closeTo(336600, 100));
  });

  test('under a kilometre, and no points', () {
    final splits = splitsFor(
      run([(0, 0), (400, 150)]),
      const Duration(seconds: 160),
    );
    expect(seconds(splits), [160]);
    expect(splits.single.full, isFalse);
    expect(splitsFor(const [], Duration.zero), isEmpty);
  });
}
