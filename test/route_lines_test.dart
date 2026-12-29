import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/map/route_lines.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';

CountedPoint counted(double north, int segment) => CountedPoint(
  point: pointAt(DateTime.utc(2026), north: north),
  segment: segment,
  elapsed: Duration.zero,
  distanceMeters: north,
);

void main() {
  test('one line for each segment', () {
    final lines = routeLines([
      counted(0, 0),
      counted(10, 0),
      counted(80, 1),
      counted(90, 1),
      counted(95, 1),
    ]);
    expect(lines.map((l) => l.length), [2, 3]);
    expect(lines.last.first.latitude, closeTo(80 * metre, 1e-9));
  });

  test('no points, no lines', () {
    expect(routeLines([]), isEmpty);
  });
}
