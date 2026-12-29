import '../history/saved_run.dart';

/// Phone GPS height is rough, so these are deliberately cautious.
abstract final class ElevationLimits {
  /// Height is averaged over this distance (metres).
  static const smoothing = 100.0;

  /// Rises smaller than this (metres) are treated as GPS noise.
  static const minRise = 5.0;

  /// Shorter runs (metres) show no elevation.
  static const minDistance = 500.0;

  /// The share of points that must have a height.
  static const minCoverage = 0.5;
  static const minHeights = 10;
}

typedef HeightAt = ({double meters, double height});

/// How hilly a run was.
class Elevation {
  const Elevation({required this.climb, required this.stretches});

  /// Metres gone up, not counting pauses.
  final double climb;

  /// Smoothed height compared with the start, along the distance. A new list
  /// begins after each pause or GPS jump.
  final List<List<HeightAt>> stretches;

  /// Null if there is not enough to go on.
  static Elevation? from(RunPoints points) {
    if (points.isEmpty ||
        points.last.distanceMeters < ElevationLimits.minDistance) {
      return null;
    }
    final segments = <int, List<HeightAt>>{};
    var count = 0;
    for (final counted in points) {
      final height = counted.point.altitude;
      // Exactly zero is what a phone reports when it has no height.
      if (height == 0 || !height.isFinite) continue;
      count++;
      segments.putIfAbsent(counted.segment, () => []).add((
        meters: counted.distanceMeters,
        height: height,
      ));
    }
    if (count < ElevationLimits.minHeights ||
        count < points.length * ElevationLimits.minCoverage) {
      return null;
    }

    var climb = 0.0;
    double? start;
    final stretches = <List<HeightAt>>[];
    for (final segment in segments.values) {
      final smooth = _smooth(segment);
      start ??= smooth.first.height;
      var low = smooth.first.height;
      for (final at in smooth) {
        if (at.height < low) {
          low = at.height;
        } else if (at.height - low >= ElevationLimits.minRise) {
          climb += at.height - low;
          low = at.height;
        }
      }
      stretches.add([
        for (final at in smooth) (meters: at.meters, height: at.height - start),
      ]);
    }
    return Elevation(climb: climb, stretches: stretches);
  }

  /// Averages each height with those within half the window either side.
  static List<HeightAt> _smooth(List<HeightAt> raw) {
    const half = ElevationLimits.smoothing / 2;
    var first = 0;
    var end = 0;
    var sum = 0.0;
    return [
      for (final at in raw)
        () {
          while (end < raw.length && raw[end].meters <= at.meters + half) {
            sum += raw[end++].height;
          }
          while (raw[first].meters < at.meters - half) {
            sum -= raw[first++].height;
          }
          return (meters: at.meters, height: sum / (end - first));
        }(),
    ];
  }
}
