import 'dart:math' as math;

import 'track_point.dart';

/// The limits used to clean up GPS data. Tune these after real runs.
abstract final class TrackingLimits {
  /// Points less accurate than this (metres) are ignored.
  static const maxAccuracy = 25.0;

  /// Faster than this (m/s, 43 km/h) is treated as a GPS jump.
  static const maxSpeed = 12.0;

  /// Movement smaller than this (metres) is treated as standing still.
  static const minStep = 5.0;

  /// A point delivered this much later than usual is out of date.
  static const maxDelay = Duration(seconds: 10);

  /// This many jumped points that agree with each other are believed.
  static const pointsToRecover = 3;

  /// Current pace averages the GPS chip's speed over this long. Longer is
  /// steadier but slower to react.
  static const speedWindow = Duration(seconds: 3);

  /// Below this (m/s) the runner is treated as standing still.
  static const minPaceSpeed = 0.5;

  /// Without a measured speed, pace comes from the distance over this long.
  static const paceWindow = Duration(seconds: 20);

  /// Auto-pause after standing still this long, going by the chip's speed.
  static const stillFor = Duration(seconds: 5);

  /// The same without a measured speed, which needs longer to be sure.
  static const stillForNoSpeed = Duration(seconds: 15);

  /// Without a measured speed, points must be this accurate (metres).
  static const stillAccuracy = 10.0;

  /// Points further apart than this say nothing about standing still.
  static const stillMaxGap = Duration(seconds: 3);

  /// Two points in a row at this speed (m/s) end an auto-pause.
  static const resumeSpeed = 1.0;

  /// So does moving this far (metres), or further with a weak signal. When
  /// the chip says the runner is still, it takes [resumeStepStill].
  static const resumeStep = 10.0;
  static const resumeStepStill = 25.0;
}

enum RunState { idle, running, paused, finished }

/// A point that counts towards the run, with the running time and distance
/// reached there.
class CountedPoint {
  const CountedPoint({
    required this.point,
    required this.segment,
    required this.elapsed,
    required this.distanceMeters,
  });

  final TrackPoint point;

  /// Which unbroken stretch it belongs to; see [RunTracker.segments].
  final int segment;
  final Duration elapsed;
  final double distanceMeters;
}

/// The average pace in seconds per kilometre, once there is enough distance.
double? paceFor(Duration elapsed, double meters) =>
    meters < 20 ? null : elapsed.inMilliseconds / meters;

typedef _Sample = ({Duration elapsed, double distance});
typedef _Speed = ({Duration elapsed, double speed});

/// Turns GPS points into time, distance and pace.
class RunTracker {
  RunTracker({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  final DateTime Function() _clock;

  RunState _state = RunState.idle;
  RunState get state => _state;

  /// Whether to pause while the runner stands still.
  bool autoPause = false;

  /// True if the current pause was not made by the runner.
  bool get autoPaused => _state == RunState.paused && _autoPaused;
  bool _autoPaused = false;

  /// False after the runner resumes by hand, until they move.
  bool _mayAutoPause = true;
  TrackPoint? _stillFrom; // where and when standing still began
  TrackPoint? _lastChecked;
  int _fastPoints = 0; // in a row, while auto-paused

  /// False once the chip said still while the runner clearly moved.
  bool _trustChip = true;

  double _distance = 0;
  double get distanceMeters => _distance;

  /// The counted points. A new list starts after each pause or GPS jump, so
  /// that a map never draws a line across the gap.
  final List<List<TrackPoint>> segments = [];

  /// The same points in order, as they are saved.
  final List<CountedPoint> counted = [];

  void _count(TrackPoint point) {
    counted.add(
      CountedPoint(
        point: point,
        segment: segments.length - 1,
        elapsed: elapsed,
        distanceMeters: _distance,
      ),
    );
  }

  Duration _timeBeforePause = Duration.zero;
  DateTime? _resumedAt;

  /// Running time, without pauses.
  Duration get elapsed {
    final since = _resumedAt;
    return since == null
        ? _timeBeforePause
        : _timeBeforePause + _clock().difference(since);
  }

  TrackPoint? _previous; // last believable point, counted or not
  TrackPoint? _anchor; // last point counted towards distance
  final List<TrackPoint> _jumped = [];
  final List<_Sample> _samples = [];
  final List<_Speed> _speeds = [];
  bool _hasSpeed = false; // whether the latest good point had a measured speed
  DateTime? _latestTime;
  Duration? _usualDelay;

  Duration _lastFixAt = Duration.zero; // running time of the last good point
  Duration _longestGap = Duration.zero;

  /// The longest running time without a good GPS point. A large value on an
  /// open road suggests the phone stopped the app.
  Duration get longestGap => _longestGap;

  void _noteGap() {
    final now = elapsed;
    if (now - _lastFixAt > _longestGap) _longestGap = now - _lastFixAt;
    _lastFixAt = now;
  }

  double? lastAccuracy;

  /// Where the runner is now, from the latest believable point.
  TrackPoint? get latestPosition => _previous;
  DateTime? _lastGoodAt;

  /// Whether an accurate point arrived in the last few seconds.
  bool get hasGoodSignal {
    final at = _lastGoodAt;
    return at != null && _clock().difference(at) <= TrackingLimits.maxDelay;
  }

  void start() {
    if (_state != RunState.idle) return;
    _state = RunState.running;
    _resumedAt = _clock();
    // Count from where the runner is now, if that is known.
    if (hasGoodSignal && _previous != null) _beginSegment(_previous!);
  }

  void pause() {
    // Now it is the runner's own pause, which only they can end.
    _autoPaused = false;
    if (_state != RunState.running) return;
    _noteGap();
    _timeBeforePause = elapsed;
    _resumedAt = null;
    _state = RunState.paused;
    _anchor = null; // movement during the pause is never counted
    _samples.clear();
    _speeds.clear();
  }

  void resume() {
    if (_state != RunState.paused) return;
    _mayAutoPause = false;
    _resume();
  }

  void _resume() {
    _autoPaused = false;
    _stillFrom = null;
    _state = RunState.running;
    _resumedAt = _clock();
    _lastFixAt = elapsed; // the pause is not a gap
    if (hasGoodSignal && _previous != null) _beginSegment(_previous!);
  }

  void finish() {
    if (_state != RunState.paused) return;
    _state = RunState.finished;
  }

  /// Feed every GPS point here, in every state.
  void add(TrackPoint point) {
    if (_state == RunState.finished) return;

    // Out of order or repeated.
    final latest = _latestTime;
    if (latest != null && !point.time.isAfter(latest)) return;

    // Out of date. Compared with the usual delay, so that a phone clock which
    // differs from GPS time does not reject everything.
    final delay = _clock().difference(point.time);
    final usual = _usualDelay;
    if (usual == null || delay < usual) _usualDelay = delay;
    if (delay - _usualDelay! > TrackingLimits.maxDelay) return;

    _latestTime = point.time;
    lastAccuracy = point.accuracy;
    if (point.accuracy > TrackingLimits.maxAccuracy) return;

    final previous = _previous;
    if (previous != null && _isJump(previous, point)) {
      _handleJump(point);
      return;
    }
    _jumped.clear();
    _previous = point;
    _lastGoodAt = _clock();

    if (autoPaused) _checkMoving(point);
    if (_state != RunState.running) return;
    _noteGap();
    _noteSpeed(point.speed);
    final anchor = _anchor;
    if (anchor == null) {
      _beginSegment(point);
      return;
    }
    _countStep(anchor, point);
    if (autoPause) _checkStill(point);
  }

  void _countStep(TrackPoint anchor, TrackPoint point) {
    final step = distanceBetween(anchor, point);
    // A weak signal wanders further, so it needs a bigger movement.
    if (step < math.max(TrackingLimits.minStep, point.accuracy)) return;
    _distance += step;
    _anchor = point;
    segments.last.add(point);
    _count(point);
    _samples.add((elapsed: elapsed, distance: _distance));
  }

  /// Pauses once the runner has stood still for long enough. Only a steady
  /// supply of points can show that, so a lost signal never pauses a run.
  void _checkStill(TrackPoint point) {
    final last = _lastChecked;
    _lastChecked = point;
    final speed = _trustChip ? point.speed : null;
    final from = _stillFrom;
    final gap =
        last == null ||
        point.time.difference(last.time) > TrackingLimits.stillMaxGap;
    if (from == null || gap) {
      _stillFrom = point;
      if (speed != null && speed >= TrackingLimits.minPaceSpeed) _moved(point);
      return;
    }
    final moved = distanceBetween(from, point);
    // Trust the chip, unless the positions clearly say otherwise.
    final still = speed != null
        ? speed < TrackingLimits.minPaceSpeed &&
              moved <= math.max(TrackingLimits.resumeStepStill, point.accuracy)
        : moved <= math.max(TrackingLimits.minStep, point.accuracy);
    if (!still) return _moved(point);
    if (speed == null && point.accuracy > TrackingLimits.stillAccuracy) return;
    final enough = speed != null
        ? TrackingLimits.stillFor
        : TrackingLimits.stillForNoSpeed;
    if (!_mayAutoPause || point.time.difference(from.time) < enough) return;
    pause();
    _autoPaused = true;
    _stillFrom = point;
    _fastPoints = 0;
  }

  void _moved(TrackPoint point) {
    _stillFrom = point;
    _mayAutoPause = true;
  }

  /// Ends an auto-pause once the runner sets off.
  void _checkMoving(TrackPoint point) {
    final speed = point.speed;
    _fastPoints = speed != null && speed >= TrackingLimits.resumeSpeed
        ? _fastPoints + 1
        : 0;
    final step = speed != null && speed < TrackingLimits.minPaceSpeed
        ? TrackingLimits.resumeStepStill
        : TrackingLimits.resumeStep;
    final from = _stillFrom;
    final away =
        from != null &&
        distanceBetween(from, point) > math.max(step, 2 * point.accuracy);
    if (_fastPoints < 2 && !away) return;
    if (away && step == TrackingLimits.resumeStepStill) _trustChip = false;
    _mayAutoPause = true;
    _resume();
  }

  void _noteSpeed(double? speed) {
    _hasSpeed = speed != null && speed <= TrackingLimits.maxSpeed;
    if (!_hasSpeed) return;
    final now = elapsed;
    _speeds
      ..removeWhere((s) => now - s.elapsed >= TrackingLimits.speedWindow)
      ..add((elapsed: now, speed: speed!));
  }

  void _beginSegment(TrackPoint point) {
    _anchor = point;
    segments.add([point]);
    _count(point);
    _samples
      ..clear()
      ..add((elapsed: elapsed, distance: _distance));
  }

  bool _isJump(TrackPoint from, TrackPoint to) {
    final seconds = to.time.difference(from.time).inMilliseconds / 1000;
    // Allow for the error in the two points themselves.
    final moved =
        distanceBetween(from, to) - math.max(from.accuracy, to.accuracy);
    return moved > TrackingLimits.maxSpeed * seconds;
  }

  void _handleJump(TrackPoint point) {
    if (_jumped.isNotEmpty && _isJump(_jumped.last, point)) _jumped.clear();
    _jumped.add(point);
    if (_jumped.length < TrackingLimits.pointsToRecover) return;

    // The new place is real. Carry on from it without counting the jump.
    _jumped.clear();
    _previous = point;
    _lastGoodAt = _clock();
    if (autoPaused) _resume();
    if (_state == RunState.running) {
      _noteGap();
      _beginSegment(point);
    }
  }

  /// Seconds per kilometre over the last few seconds, or null if nearly still.
  double? get currentPace {
    if (_state != RunState.running) return null;
    return _hasSpeed ? _measuredPace : _distancePace;
  }

  /// From the GPS chip's speed. Reacts within a few seconds.
  double? get _measuredPace {
    // No recent reading means the signal is lost.
    if (_speeds.isEmpty ||
        elapsed - _speeds.last.elapsed > const Duration(seconds: 5)) {
      return null;
    }
    final total = _speeds.fold(0.0, (sum, s) => sum + s.speed);
    final speed = total / _speeds.length;
    return speed < TrackingLimits.minPaceSpeed ? null : 1000 / speed;
  }

  /// From distance covered, for phones that do not report speed. Slower.
  double? get _distancePace {
    if (_samples.length < 2) return null;
    final last = _samples.last;
    if (elapsed - last.elapsed > const Duration(seconds: 10)) return null;
    final from = last.elapsed - TrackingLimits.paceWindow;
    final first = _samples.firstWhere((s) => s.elapsed >= from);
    final seconds = (last.elapsed - first.elapsed).inMilliseconds / 1000;
    final meters = last.distance - first.distance;
    if (seconds < 4 || meters / seconds < TrackingLimits.minPaceSpeed) {
      return null;
    }
    return seconds / meters * 1000;
  }

  /// Seconds per kilometre for the whole run, once there is enough distance.
  double? get averagePace => paceFor(elapsed, _distance);
}

/// Metres between two points (haversine formula).
double distanceBetween(TrackPoint a, TrackPoint b) {
  const earthRadius = 6371000.0;
  double radians(double degrees) => degrees * math.pi / 180;
  final dLat = radians(b.latitude - a.latitude);
  final dLon = radians(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(radians(a.latitude)) *
          math.cos(radians(b.latitude)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * earthRadius * math.asin(math.min(1, math.sqrt(h)));
}
