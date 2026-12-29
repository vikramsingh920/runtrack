import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/analysis/calories.dart';
import 'package:runtrack/analysis/splits.dart';

KmSplit km(int seconds, {double meters = 1000}) => KmSplit(
  meters: meters,
  time: Duration(seconds: seconds),
  full: meters == 1000,
);

void main() {
  test('running, walking and in between', () {
    final five = List.filled(5, km(360));
    expect(caloriesFor(five, 70), 350);
    expect(caloriesFor([km(600)], 70), 49);
    expect(caloriesFor([km(900)], 70), 49);
    expect(calorieRate(450), 1.0);
    expect(calorieRate(525), closeTo(0.85, 1e-9));
    expect(caloriesFor([km(180, meters: 500)], 60), 30);
  });

  test('follows the weight, and needs one', () {
    expect(caloriesFor([km(360)], 80), 80);
    expect(caloriesFor([km(360)], null), isNull);
    expect(caloriesFor(const [], 70), isNull);
  });
}
