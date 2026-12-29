import 'package:flutter/foundation.dart';

import '../analysis/best_effort.dart';
import '../analysis/prediction.dart';
import '../format.dart';
import '../history/run_history.dart';
import 'race_distance.dart';

/// The best times in the saved runs. Each run is worked out once per distance
/// and the result is kept.
class BestTimes extends ChangeNotifier {
  BestTimes(this.history, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now {
    history.addListener(refresh);
    refresh();
  }

  final RunHistory history;
  final DateTime Function() _clock;

  List<RaceDistance> _distances = [
    for (final meters in RaceDistance.standard) RaceDistance(meters),
  ];

  /// Shortest first.
  List<RaceDistance> get distances => _distances;

  Map<int, List<Effort>> _efforts = const {};

  /// True while runs are being read.
  bool working = false;

  /// True if the best times could not be read.
  bool failed = false;

  bool _again = false;
  bool _disposed = false;
  Future<void>? _updating;

  /// Completes when everything asked for so far has been worked out.
  Future<void> get settled => _updating ?? Future.value();

  RaceDistance? distance(int meters) {
    for (final distance in _distances) {
      if (distance.meters == meters) return distance;
    }
    return null;
  }

  /// Fastest first. A tie, to the second, goes to the earlier run.
  List<Effort> efforts(int meters) => _efforts[meters] ?? const [];

  Effort? best(int meters) => efforts(meters).firstOrNull;

  Prediction? prediction(int meters) =>
      predict(_efforts.values.expand((e) => e), meters, _clock().toUtc());

  /// Works out whatever is missing.
  void refresh() {
    _again = true;
    _updating ??= _updateAll();
  }

  Future<void> _updateAll() async {
    // Lets the caller finish first, and keeps `_updating` set while working.
    await null;
    while (_again && !_disposed) {
      _again = false;
      try {
        await _update();
        failed = false;
      } catch (error) {
        debugPrint('Could not work out best times: $error');
        failed = true;
      }
    }
    working = false;
    _updating = null;
    _notify();
  }

  Future<void> _update() async {
    final store = history.store;
    final rows = {for (final row in await store.distances()) row.meters: row};
    final distances = [
      for (final meters in {
        ...RaceDistance.standard,
        ...rows.values.where((r) => r.custom).map((r) => r.meters),
      }.toList()..sort())
        RaceDistance(
          meters,
          custom: rows[meters]?.custom ?? false,
          target: rows[meters]?.target,
        ),
    ];

    final times = <(int, int), Duration?>{
      for (final row in await store.efforts())
        (row.runId, row.meters): row.time,
    };
    final runs = history.runs;
    for (final run in runs) {
      final missing = [
        for (final distance in distances)
          if (run.distanceMeters >= distance.meters - 1e-6 &&
              !times.containsKey((run.id, distance.meters)))
            distance.meters,
      ];
      if (missing.isEmpty) continue;
      if (!working) {
        working = true;
        _notify();
      }
      try {
        final points = await store.points(run.id);
        final found = {
          for (final meters in missing)
            meters: fastestStretch(points, meters.toDouble()),
        };
        await store.saveEfforts(run.id, found);
        for (final entry in found.entries) {
          times[(run.id, entry.key)] = entry.value;
        }
      } catch (error) {
        // The other runs still count.
        debugPrint('Could not work out run ${run.id}: $error');
      }
    }

    final efforts = <int, List<Effort>>{};
    for (final distance in distances) {
      efforts[distance.meters] = [
        for (final run in runs)
          if (times[(run.id, distance.meters)] case final time?)
            Effort(
              runId: run.id,
              meters: distance.meters,
              time: time,
              startedAt: run.startedAt,
              localStart: run.localStart,
            ),
      ]..sort(_fastestFirst);
    }
    _distances = distances;
    _efforts = efforts;
    _notify();
  }

  static int _fastestFirst(Effort a, Effort b) {
    var order = wholeSeconds(a.time).compareTo(wholeSeconds(b.time));
    if (order == 0) order = a.startedAt.compareTo(b.startedAt);
    return order != 0 ? order : a.runId.compareTo(b.runId);
  }

  /// False if it is already listed, or as good as.
  bool isNew(int meters) =>
      _distances.every((d) => (d.meters - meters).abs() >= 10);

  Future<void> addDistance(int meters) async {
    await history.store.saveDistance(meters, custom: true);
    refresh();
    await settled;
  }

  Future<void> removeDistance(int meters) async {
    await history.store.deleteDistance(meters);
    refresh();
    await settled;
  }

  /// Null removes the target.
  Future<void> setTarget(int meters, Duration? target) async {
    await history.store.saveDistance(
      meters,
      custom: distance(meters)?.custom ?? false,
      target: target,
    );
    refresh();
    await settled;
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    history.removeListener(refresh);
    super.dispose();
  }
}
