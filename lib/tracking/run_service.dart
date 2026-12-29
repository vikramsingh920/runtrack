import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../format.dart';

/// What the lock-screen notification shows.
@immutable
class RunSnapshot {
  const RunSnapshot({
    required this.paused,
    required this.elapsed,
    required this.distanceMeters,
    required this.averagePace,
    this.autoPaused = false,
  });

  final bool paused;

  /// Paused by the app, until the runner moves again.
  final bool autoPaused;
  final Duration elapsed;
  final double distanceMeters;
  final double? averagePace;

  String get title {
    final state = autoPaused ? 'Auto-paused' : (paused ? 'Paused' : 'Running');
    return '$state · ${formatKm(distanceMeters)} km';
  }

  String get text {
    final pace = 'Average ${formatPace(averagePace)} /km';
    // While running, Android shows its own clock.
    return paused ? '${formatDuration(elapsed)} · $pace' : pace;
  }
}

/// Keeps a run recording while the phone is locked. Tests use a fake one.
abstract class RunService {
  /// Returns false if tracking cannot continue while locked.
  Future<bool> start(RunSnapshot run);
  Future<void> update(RunSnapshot run);
  Future<void> stop();

  /// Returns false if the notification will not be shown.
  Future<bool> requestNotifications();

  /// Whether Android may limit the app to save battery.
  Future<bool> batteryRestricted();
  Future<void> allowBackground();

  /// Sets who hears the notification's Pause/Resume button and failures.
  void listen({VoidCallback? onToggle, VoidCallback? onFailed});
}

class AndroidRunService implements RunService {
  const AndroidRunService();

  static const _channel = MethodChannel('runtrack/run_service');

  Map<String, Object> _arguments(RunSnapshot run) => {
    'title': run.title,
    'text': run.text,
    'paused': run.paused,
    'elapsedMs': run.elapsed.inMilliseconds,
  };

  @override
  Future<bool> start(RunSnapshot run) async =>
      await _channel.invokeMethod<bool>('start', _arguments(run)) ?? false;

  @override
  Future<void> update(RunSnapshot run) =>
      _channel.invokeMethod<void>('update', _arguments(run));

  @override
  Future<void> stop() => _channel.invokeMethod<void>('stop');

  @override
  Future<bool> requestNotifications() async =>
      await _channel.invokeMethod<bool>('requestNotifications') ?? false;

  @override
  Future<bool> batteryRestricted() async =>
      await _channel.invokeMethod<bool>('batteryRestricted') ?? false;

  @override
  Future<void> allowBackground() =>
      _channel.invokeMethod<void>('allowBackground');

  @override
  void listen({VoidCallback? onToggle, VoidCallback? onFailed}) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'toggle') onToggle?.call();
      if (call.method == 'failed') onFailed?.call();
    });
  }
}
