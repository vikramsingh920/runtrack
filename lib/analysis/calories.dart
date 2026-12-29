import 'splits.dart';

/// Kilocalories per kilogram per kilometre, by pace (seconds per km).
abstract final class CalorieRates {
  static const runningPace = 450.0; // 7:30
  static const walkingPace = 600.0; // 10:00
  static const running = 1.0;
  static const walking = 0.7;
}

double calorieRate(double secondsPerKm) {
  final slow =
      ((secondsPerKm - CalorieRates.runningPace) /
              (CalorieRates.walkingPace - CalorieRates.runningPace))
          .clamp(0.0, 1.0);
  return CalorieRates.running +
      (CalorieRates.walking - CalorieRates.running) * slow;
}

/// A rough estimate of the energy used. Null without a weight or distance.
int? caloriesFor(List<KmSplit> splits, double? weightKg) {
  if (weightKg == null || splits.isEmpty) return null;
  var total = 0.0;
  for (final split in splits) {
    total += weightKg * split.meters / 1000 * calorieRate(split.secondsPerKm);
  }
  return total.round();
}
