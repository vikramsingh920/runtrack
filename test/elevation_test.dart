import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/analysis/elevation.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/tracking/run_tracker.dart';
import 'package:runtrack/tracking/track_point.dart';

/// A point every 5 m, with the height given for each distance.
RunPoints run(
  double meters,
  double Function(double at) height, {
  int Function(double at)? segment,
}) => [
  for (var at = 0.0; at <= meters; at += 5)
    CountedPoint(
      point: TrackPoint(
        latitude: 0,
        longitude: 0,
        time: DateTime.utc(2026),
        accuracy: 5,
        altitude: height(at),
      ),
      segment: segment?.call(at) ?? 0,
      elapsed: Duration(seconds: at ~/ 3),
      distanceMeters: at,
    ),
];

void main() {
  test('flat ground with noisy GPS stays near zero', () {
    for (var seed = 0; seed < 20; seed++) {
      final random = Random(seed);
      final result = Elevation.from(
        run(5000, (_) => 200 + random.nextDouble() * 10 - 5),
      )!;
      expect(result.climb, lessThan(11), reason: 'seed $seed');
    }
  });

  test('a hill gives about its real height', () {
    // Up 40 m over 1 km, then down again.
    final result = Elevation.from(
      run(2000, (at) => 200 + 40 * (at <= 1000 ? at : 2000 - at) / 1000),
    )!;
    expect(result.climb, closeTo(40, 5));
    final heights = result.stretches.single.map((a) => a.height);
    expect(heights.reduce(max), closeTo(39, 2));
    expect(heights.first, 0);
  });

  test('height changes across a pause are not counted', () {
    final result = Elevation.from(
      run(
        1000,
        (at) => at < 500 ? 100 : 180,
        segment: (at) => at < 500 ? 0 : 1,
      ),
    )!;
    expect(result.climb, 0);
    expect(result.stretches.length, 2);
  });

  test('missing heights are skipped', () {
    final result = Elevation.from(run(1000, (at) => at % 50 == 0 ? 0 : 150))!;
    expect(result.climb, 0);
    expect(result.stretches.single.every((a) => a.height == 0), isTrue);
  });

  test('short runs and runs without heights give nothing', () {
    expect(Elevation.from(run(495, (_) => 100)), isNull);
    expect(Elevation.from(run(2000, (_) => 0)), isNull);
    expect(Elevation.from(run(2000, (at) => at < 100 ? 100 : 0)), isNull);
    expect(Elevation.from(const []), isNull);
  });
}
