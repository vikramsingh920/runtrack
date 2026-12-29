import 'dart:math' as math;

/// The time one run took over one distance.
class Effort {
  const Effort({
    required this.runId,
    required this.meters,
    required this.time,
    required this.startedAt,
    required this.localStart,
  });

  final int runId;
  final int meters;
  final Duration time;

  /// In UTC.
  final DateTime startedAt;

  /// Date and time on the runner's clock when the run started.
  final DateTime localStart;
}

abstract final class PredictionLimits {
  /// How much slower the pace gets as the distance grows (Riegel).
  static const fatigue = 1.06;

  /// Older efforts are used only if there are no newer ones.
  static const recent = Duration(days: 90);

  /// Shorter efforts (metres) say too little about longer distances.
  static const minMeters = 1000;

  /// An effort is close enough from 1/[reach] to [reach] times the distance.
  static const reach = 4;
}

class Prediction {
  const Prediction({
    required this.time,
    required this.from,
    required this.rough,
    required this.older,
  });

  final Duration time;

  /// The effort it is worked out from.
  final Effort from;

  /// Nothing close to this distance has been run.
  final bool rough;

  /// Only efforts older than [PredictionLimits.recent] were available.
  final bool older;
}

/// Riegel's formula.
Duration riegel(Duration time, num from, num to) => Duration(
  milliseconds:
      (time.inMilliseconds * math.pow(to / from, PredictionLimits.fatigue))
          .round(),
);

/// The likely time over [meters], or null without anything to go on.
Prediction? predict(Iterable<Effort> efforts, int meters, DateTime now) {
  final usable = efforts.where((e) => e.meters >= PredictionLimits.minMeters);
  final since = now.subtract(PredictionLimits.recent);
  var pool = usable.where((e) => !e.startedAt.isBefore(since)).toList();
  final older = pool.isEmpty;
  if (older) pool = usable.toList();
  if (pool.isEmpty) return null;

  var near = pool
      .where(
        (e) =>
            e.meters * PredictionLimits.reach >= meters &&
            e.meters <= meters * PredictionLimits.reach,
      )
      .toList();
  final rough = near.isEmpty;
  if (rough) {
    final longest = pool.map((e) => e.meters).reduce(math.max);
    near = pool.where((e) => e.meters == longest).toList();
  }

  Duration estimate(Effort e) => riegel(e.time, e.meters, meters);
  final from = near.reduce((a, b) => estimate(b) < estimate(a) ? b : a);
  return Prediction(
    time: estimate(from),
    from: from,
    rough: rough,
    older: older,
  );
}
