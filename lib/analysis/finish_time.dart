import '../history/saved_run.dart';

/// No estimate before this (metres), as the first pace says too little.
const minFinishMeters = 500.0;

/// The pace of this last stretch (metres) is assumed to last.
const finishPaceMeters = 1000.0;

/// When the runner reaches a distance: estimated, or already [done].
typedef FinishTime = ({Duration time, bool done});

/// The time over the first [target] metres of a run still going on.
FinishTime? finishTime(RunPoints points, Duration elapsed, int target) {
  if (points.isEmpty) return null;
  final meters = points.last.distanceMeters;
  if (meters >= target - 1e-6) {
    return (time: _timeAt(points, target.toDouble()), done: true);
  }
  if (meters < minFinishMeters) return null;
  final from = meters > finishPaceMeters ? meters - finishPaceMeters : 0.0;
  final taken = points.last.elapsed - _timeAt(points, from);
  final left = taken * ((target - meters) / (meters - from));
  return (time: elapsed + left, done: false);
}

/// The running time when [meters] was first reached.
Duration _timeAt(RunPoints points, double meters) {
  var low = 0;
  var high = points.length - 1;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (points[middle].distanceMeters >= meters - 1e-6) {
      high = middle;
    } else {
      low = middle + 1;
    }
  }
  if (low == 0) return points.first.elapsed;
  final before = points[low - 1];
  final after = points[low];
  final step = after.distanceMeters - before.distanceMeters;
  final share = ((meters - before.distanceMeters) / step).clamp(0.0, 1.0);
  return before.elapsed + (after.elapsed - before.elapsed) * share;
}
