/// A distance that best times are kept for.
class RaceDistance {
  const RaceDistance(this.meters, {this.custom = false, this.target});

  static const standard = [1000, 3000, 5000, 10000, 21098, 42195];

  /// Limits for the runner's own distances, in metres.
  static const minCustom = 400;
  static const maxCustom = 100000;

  final int meters;

  /// Added by the runner.
  final bool custom;

  /// The time the runner is aiming for.
  final Duration? target;

  String get name => distanceName(meters);
}

String distanceName(int meters) => switch (meters) {
  21098 => 'Half marathon',
  42195 => 'Marathon',
  _ =>
    '${(meters / 1000).toStringAsFixed(2).replaceAll(RegExp(r'\.?0+$'), '')} km',
};
