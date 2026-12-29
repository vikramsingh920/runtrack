import '../history/saved_run.dart';

/// A last part shorter than this (metres) is not listed.
const minPartMeters = 10.0;

/// One kilometre of a run, or the part kilometre at its end.
class KmSplit {
  const KmSplit({required this.meters, required this.time, required this.full});

  final double meters;

  /// Running time, without pauses.
  final Duration time;
  final bool full;

  double get secondsPerKm => time.inMilliseconds / meters;
}

/// Cuts a run into kilometres. [elapsed] is the run's whole running time.
List<KmSplit> splitsFor(RunPoints points, Duration elapsed) {
  if (points.isEmpty) return const [];
  final splits = <KmSplit>[];
  var start = 0.0; // running time where this km began, in milliseconds
  var next = 1000.0;
  for (var i = 1; i < points.length; i++) {
    final before = points[i - 1];
    final after = points[i];
    // A little slack for rounding in the added-up distance.
    while (after.distanceMeters >= next - 1e-6) {
      final step = after.distanceMeters - before.distanceMeters;
      final share = step > 0
          ? ((next - before.distanceMeters) / step).clamp(0.0, 1.0)
          : 1.0;
      final from = before.elapsed.inMilliseconds;
      final at = from + (after.elapsed.inMilliseconds - from) * share;
      splits.add(
        KmSplit(
          meters: 1000,
          time: Duration(milliseconds: (at - start).round()),
          full: true,
        ),
      );
      start = at;
      next += 1000;
    }
  }
  final left = points.last.distanceMeters - (next - 1000);
  if (left >= minPartMeters) {
    splits.add(
      KmSplit(
        meters: left,
        time: Duration(milliseconds: (elapsed.inMilliseconds - start).round()),
        full: false,
      ),
    );
  }
  return splits;
}

/// Where the fastest and slowest full kilometres are in [splits]. Null unless
/// there are two with different times, to the second.
({int fastest, int slowest})? extremes(List<KmSplit> splits) {
  int? fastest;
  int? slowest;
  int seconds(int i) => (splits[i].time.inMilliseconds / 1000).round();
  for (var i = 0; i < splits.length; i++) {
    if (!splits[i].full) continue;
    if (fastest == null || seconds(i) < seconds(fastest)) fastest = i;
    if (slowest == null || seconds(i) > seconds(slowest)) slowest = i;
  }
  if (fastest == null || seconds(fastest) == seconds(slowest!)) return null;
  return (fastest: fastest, slowest: slowest);
}
