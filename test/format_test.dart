import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/format.dart';

void main() {
  test('duration', () {
    expect(formatDuration(Duration.zero), '0:00');
    expect(formatDuration(const Duration(seconds: 725)), '12:05');
    expect(formatDuration(const Duration(seconds: 3723)), '1:02:03');
  });

  test('distance is never rounded up', () {
    expect(formatKm(0), '0.00');
    expect(formatKm(999.9), '0.99');
    expect(formatKm(5004), '5.00');
  });

  test('pace', () {
    expect(formatPace(null), '--:--');
    expect(formatPace(336.4), '5:36');
    expect(formatPace(4000), '--:--');
  });
}
