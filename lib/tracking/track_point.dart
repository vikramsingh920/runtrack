/// One GPS reading.
class TrackPoint {
  const TrackPoint({
    required this.latitude,
    required this.longitude,
    required this.time,
    required this.accuracy,
    this.altitude = 0,
    this.speed,
  });

  final double latitude;
  final double longitude;
  final DateTime time;

  /// Estimated horizontal error in metres. Smaller is better.
  final double accuracy;

  /// Metres. Not very reliable from GPS.
  final double altitude;

  /// Metres per second as measured by the GPS chip, or null if unknown.
  final double? speed;
}
