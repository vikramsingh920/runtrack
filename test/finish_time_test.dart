import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/analysis/finish_time.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';

/// Points every 10 m, with the pace (seconds per km) given for each distance.
RunPoints run(double meters, double Function(double at) pace) {
  var time = 0.0;
  return [
    for (var at = 0.0; at <= meters; at += 10)
      CountedPoint(
        point: pointAt(DateTime.utc(2026), north: at),
        segment: 0,
        elapsed: Duration(
          milliseconds: ((time += at == 0 ? 0 : pace(at) / 100) * 1000).round(),
        ),
        distanceMeters: at,
      ),
  ];
}

void main() {
  test('a steady pace', () {
    final points = run(2000, (_) => 330);
    final result = finishTime(points, points.last.elapsed, 5000)!;
    expect(result.done, isFalse);
    expect(result.time.inSeconds, closeTo(1650, 1));
  });

  test('follows the last km, not the whole run', () {
    final points = run(3000, (at) => at <= 2000 ? 300 : 360);
    final result = finishTime(points, points.last.elapsed, 5000)!;
    expect(result.time.inSeconds, closeTo(600 + 360 * 3, 2));
  });

  test('standing still makes the finish later', () {
    final points = run(2000, (_) => 300);
    final waited = points.last.elapsed + const Duration(seconds: 20);
    expect(finishTime(points, waited, 5000)!.time.inSeconds, closeTo(1520, 1));
  });

  test('nothing before 500 m, then the real time once done', () {
    final early = run(490, (_) => 300);
    expect(finishTime(early, early.last.elapsed, 5000), isNull);
    expect(finishTime(const [], Duration.zero, 5000), isNull);

    final points = run(3000, (at) => at <= 1000 ? 300 : 400);
    final result = finishTime(points, points.last.elapsed, 1005)!;
    expect(result.done, isTrue);
    expect(result.time.inMilliseconds, closeTo(302000, 20));
  });
}
