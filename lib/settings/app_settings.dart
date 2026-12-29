import 'package:flutter/foundation.dart';

import '../history/run_store.dart';

/// The runner's choices, kept on the phone.
class AppSettings extends ChangeNotifier {
  AppSettings(this.store);

  static const minWeight = 30.0;
  static const maxWeight = 250.0;
  static const minGoal = 1;
  static const maxGoal = 2000;
  static const _weight = 'weight_kg';
  static const _goal = 'month_goal_km';
  static const _autoPause = 'auto_pause';
  static const _live = 'live_meters';

  /// The settings that go into a backup.
  static const backedUp = {_weight, _goal, _autoPause, _live};

  final RunStore store;

  /// Null until the runner sets it.
  double? get weightKg => _weightKg;
  double? _weightKg;

  /// Null without a goal.
  int? get monthGoalKm => _monthGoalKm;
  int? _monthGoalKm;

  /// Whether runs pause while the runner stands still.
  bool get autoPause => _autoPauseOn;
  bool _autoPauseOn = false;

  /// The distance to show a live finish time for, if any.
  int? get liveMeters => _liveMeters;
  int? _liveMeters;

  static bool validGoal(int km) => km >= minGoal && km <= maxGoal;

  static bool validWeight(double kg) => kg >= minWeight && kg <= maxWeight;

  Future<void> load() async {
    try {
      final stored = double.tryParse(await store.setting(_weight) ?? '');
      if (stored != null && validWeight(stored)) _weightKg = stored;
      final goal = int.tryParse(await store.setting(_goal) ?? '');
      _monthGoalKm = goal != null && validGoal(goal) ? goal : null;
      _autoPauseOn = await store.setting(_autoPause) == 'on';
      _liveMeters = int.tryParse(await store.setting(_live) ?? '');
      notifyListeners();
    } catch (error) {
      debugPrint('Could not read settings: $error');
    }
  }

  Future<void> setAutoPause(bool on) async {
    await store.setSetting(_autoPause, on ? 'on' : '');
    _autoPauseOn = on;
    notifyListeners();
  }

  Future<void> setLiveMeters(int? meters) async {
    await store.setSetting(_live, '${meters ?? ''}');
    _liveMeters = meters;
    notifyListeners();
  }

  /// Null removes the goal.
  Future<void> setMonthGoal(int? km) async {
    if (km != null && !validGoal(km)) throw ArgumentError.value(km, 'km');
    await store.setSetting(_goal, '${km ?? ''}');
    _monthGoalKm = km;
    notifyListeners();
  }

  Future<void> setWeight(double kg) async {
    if (!validWeight(kg)) throw ArgumentError.value(kg, 'kg');
    await store.setSetting(_weight, '$kg');
    _weightKg = kg;
    notifyListeners();
  }
}
