import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/analysis/prediction.dart';
import 'package:runtrack/best/race_distance.dart';

final now = DateTime.utc(2026, 12, 28);

Effort effort(int meters, int seconds, {int daysAgo = 1}) => Effort(
  runId: daysAgo,
  meters: meters,
  time: Duration(seconds: seconds),
  startedAt: now.subtract(Duration(days: daysAgo)),
  localStart: now.subtract(Duration(days: daysAgo)),
);

void main() {
  test('a known value, and the fastest of the close efforts', () {
    final one = predict([effort(5000, 1500)], 10000, now)!;
    expect(one.time.inSeconds, 3127);
    expect(one.rough, isFalse);
    expect(one.older, isFalse);

    final two = predict([effort(5000, 1500), effort(10000, 3000)], 10000, now)!;
    expect(two.time.inSeconds, 3000);
    expect(two.from.meters, 10000);
  });

  test('only the last 90 days, unless there is nothing newer', () {
    final old = effort(5000, 1200, daysAgo: 120);
    expect(predict([old, effort(5000, 1500)], 5000, now)!.time.inSeconds, 1500);
    final only = predict([old], 5000, now)!;
    expect(only.older, isTrue);
    expect(only.time.inSeconds, 1200);
  });

  test('far from anything run, the longest effort is used and is rough', () {
    final result = predict(
      [effort(1000, 240), effort(10000, 3000)],
      42195,
      now,
    )!;
    expect(result.rough, isTrue);
    expect(result.from.meters, 10000);
  });

  test('nothing to go on', () {
    expect(predict(const [], 5000, now), isNull);
    expect(predict([effort(400, 90)], 5000, now), isNull);
  });

  test('distance names', () {
    expect(RaceDistance.standard.map(distanceName), [
      '1 km',
      '3 km',
      '5 km',
      '10 km',
      'Half marathon',
      'Marathon',
    ]);
    expect(distanceName(2000), '2 km');
    expect(distanceName(1610), '1.61 km');
    expect(distanceName(100000), '100 km');
  });
}
