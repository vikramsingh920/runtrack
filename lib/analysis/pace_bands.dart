import '../history/saved_run.dart';
import '../tracking/track_point.dart';

/// How a stretch compares with the run's own average, slowest first.
enum PaceBand { muchSlower, slower, average, faster, muchFaster }

abstract final class PaceBandLimits {
  /// Pace is averaged over this distance (metres), to hide GPS noise.
  static const smoothing = 100.0;

  /// How far from the average a pace must be to count as faster or slower,
  /// and as much faster or slower.
  static const little = 0.05;
  static const much = 0.15;
}

/// Part of a route run in one band.
typedef PaceStretch = ({PaceBand band, List<TrackPoint> points});

/// Cuts a route into stretches of similar pace. Neighbours share a point, and
/// nothing is drawn across a pause or GPS jump.
List<PaceStretch> paceStretches(RunPoints points) {
  final segments = <RunPoints>[];
  for (final point in points) {
    if (segments.isEmpty || segments.last.last.segment != point.segment) {
      segments.add([]);
    }
    segments.last.add(point);
  }

  var meters = 0.0;
  var milliseconds = 0;
  for (final s in segments) {
    meters += s.last.distanceMeters - s.first.distanceMeters;
    milliseconds += (s.last.elapsed - s.first.elapsed).inMilliseconds;
  }
  if (meters <= 0 || milliseconds <= 0) return const [];
  final average = milliseconds / meters;

  final stretches = <PaceStretch>[];
  for (final s in segments) {
    const half = PaceBandLimits.smoothing / 2;
    var first = 0;
    var last = 0;
    PaceBand? current;
    for (var i = 1; i < s.length; i++) {
      final middle = (s[i - 1].distanceMeters + s[i].distanceMeters) / 2;
      while (first < i - 1 && s[first + 1].distanceMeters <= middle - half) {
        first++;
      }
      if (last < i) last = i;
      while (last < s.length - 1 && s[last].distanceMeters < middle + half) {
        last++;
      }
      final far = s[last].distanceMeters - s[first].distanceMeters;
      final time = (s[last].elapsed - s[first].elapsed).inMilliseconds;
      final band = far <= 0 ? PaceBand.average : _band(time / far / average);
      if (band != current) {
        current = band;
        stretches.add((band: band, points: [s[i - 1].point]));
      }
      stretches.last.points.add(s[i].point);
    }
  }
  return stretches;
}

/// [ratio] is the pace divided by the average, so below 1 is faster.
PaceBand _band(double ratio) => switch (ratio - 1) {
  > PaceBandLimits.much => PaceBand.muchSlower,
  > PaceBandLimits.little => PaceBand.slower,
  < -PaceBandLimits.much => PaceBand.muchFaster,
  < -PaceBandLimits.little => PaceBand.faster,
  _ => PaceBand.average,
};
