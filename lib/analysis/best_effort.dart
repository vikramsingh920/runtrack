import '../history/saved_run.dart';

/// A stretch faster than this (milliseconds per metre, 2:00 /km) is a GPS
/// mistake or a vehicle.
const fastestBelievable = 120.0;

/// The shortest running time in which [points] cover [meters] anywhere in the
/// run, or null if they never do.
Duration? fastestStretch(RunPoints points, double meters) {
  if (points.isEmpty || meters <= 0) return null;
  const slack = 1e-6; // for rounding in the added-up distance
  double distance(int i) => points[i].distanceMeters;
  int time(int i) => points[i].elapsed.inMilliseconds;
  final total = distance(points.length - 1);

  /// The running time at [at], which lies between points [i] and [i] + 1.
  double between(int i, double at) {
    final step = distance(i + 1) - distance(i);
    final share = step > 0 ? ((at - distance(i)) / step).clamp(0.0, 1.0) : 1.0;
    return time(i) + (time(i + 1) - time(i)) * share;
  }

  double? best;
  void offer(double taken) {
    if (taken < meters * fastestBelievable) return;
    if (best == null || taken < best!) best = taken;
  }

  // The fastest stretch starts or ends exactly on a point, so try both.
  // Ending on point j: it starts at the last moment the runner was far enough
  // back, so that standing still before it is left out.
  var i = 0;
  for (var j = 0; j < points.length; j++) {
    final from = distance(j) - meters;
    if (from < -slack) continue;
    while (i + 1 < points.length && distance(i + 1) <= from + slack) {
      i++;
    }
    final started = distance(i) >= from - slack || i + 1 >= points.length
        ? time(i).toDouble()
        : between(i, from);
    offer(time(j) - started);
  }
  // Starting on point s: it ends the first time the distance is reached.
  var e = 0;
  for (var s = 0; s < points.length; s++) {
    final to = distance(s) + meters;
    if (to > total + slack) break;
    while (e + 1 < points.length && distance(e) < to - slack) {
      e++;
    }
    final ended = distance(e) <= to + slack || e == 0
        ? time(e).toDouble()
        : between(e - 1, to);
    offer(ended - time(s));
  }
  return best == null ? null : Duration(milliseconds: best!.round());
}
