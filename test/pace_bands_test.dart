import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/analysis/pace_bands.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';
import 'finish_time_test.dart' show run;

void main() {
  test('a steady run is one colour, even with noisy times', () {
    final random = Random(3);
    final stretches = paceStretches(
      run(5000, (_) => 330 + random.nextDouble() * 40 - 20),
    );
    expect(stretches.single.band, PaceBand.average);
    expect(stretches.single.points, hasLength(501));
  });

  test('fast and slow parts stand out and join up', () {
    final stretches = paceStretches(
      run(3000, (at) => at <= 1000 ? 300 : (at <= 2000 ? 450 : 360)),
    );
    expect(stretches.first.band, PaceBand.muchFaster);
    expect(stretches.map((s) => s.band), contains(PaceBand.muchSlower));
    for (var i = 1; i < stretches.length; i++) {
      expect(stretches[i].points.first, stretches[i - 1].points.last);
      expect(stretches[i].band, isNot(stretches[i - 1].band));
    }
  });

  test('nothing is drawn across a pause', () {
    final points = [
      for (final p in run(1000, (_) => 300))
        CountedPoint(
          point: p.point,
          segment: p.distanceMeters < 500 ? 0 : 1,
          elapsed: p.elapsed,
          distanceMeters: p.distanceMeters,
        ),
    ];
    final stretches = paceStretches(points);
    expect(stretches, hasLength(2));
    expect(stretches[0].points.last, isNot(stretches[1].points.first));
  });

  test('very short runs', () {
    expect(paceStretches(const []), isEmpty);
    expect(paceStretches(run(0, (_) => 300)), isEmpty);
    expect(paceStretches(run(10, (_) => 300)).single.points, hasLength(2));
    final still = CountedPoint(
      point: pointAt(DateTime.utc(2026)),
      segment: 0,
      elapsed: Duration.zero,
      distanceMeters: 0,
    );
    expect(paceStretches([still, still]), isEmpty);
  });

  test('a marathon stays quick to work out', () {
    final random = Random(4);
    final points = run(42200, (_) => 250 + random.nextDouble() * 200);
    final watch = Stopwatch()..start();
    paceStretches(points);
    expect(watch.elapsedMilliseconds, lessThan(500));
  });
}
