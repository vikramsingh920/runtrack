import 'dart:async';

import 'package:flutter/foundation.dart';

import '../history/run_history.dart';
import '../settings/app_settings.dart';
import 'location_source.dart';
import 'run_service.dart';
import 'run_tracker.dart';

/// Where a finished run has got to. [nothing] means it had no distance.
enum SaveStatus { none, saving, saved, nothing, failed }

/// Connects the GPS to a [RunTracker] and tells the screen when to redraw.
class RunController extends ChangeNotifier {
  RunController({
    required this.source,
    required this.service,
    required this.history,
    this.settings,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now,
       tracker = RunTracker(clock: clock) {
    service.listen(onToggle: _toggle, onFailed: _onServiceFailed);
  }

  /// The notification's distance and pace change at most this often (seconds).
  static const notificationInterval = 5;

  /// A run in progress is saved this often (seconds).
  static const saveInterval = 10;

  final LocationSource source;
  final RunService service;
  final RunTracker tracker;
  final RunHistory history;
  final AppSettings? settings;
  final DateTime Function() _clock;

  SaveStatus saveStatus = SaveStatus.none;

  /// True if the last attempt to save failed, such as on a full phone.
  bool saveFailed = false;

  DateTime? _startedAt;

  /// The saved run's id, once it has one.
  int? get runId => _runId;

  /// The weight when the run started.
  double? get weightKg => _weightKg;
  double? _weightKg;
  int? _runId;
  int _savedPoints = 0;
  bool _discarded = false;
  int _secondsSinceSave = 0;
  Future<void> _saveQueue = Future.value();

  /// Null while still checking.
  LocationStatus? status;

  /// True if tracking cannot continue with the phone locked.
  bool serviceFailed = false;

  /// True if the user refused the notification.
  bool notificationsOff = false;

  /// True if Android may limit the app to save battery.
  bool batteryRestricted = false;

  bool _serviceStarted = false;
  Future<void> _serviceQueue = Future.value();
  int _secondsSinceUpdate = 0;
  String? _shown;

  StreamSubscription<Object?>? _subscription;
  Timer? _timer;
  bool _preparing = false;
  bool _disposed = false;

  /// Checks permission and starts listening to the GPS.
  Future<void> prepare({bool askPermission = true}) async {
    if (_preparing || _disposed || tracker.state == RunState.finished) return;
    _preparing = true;
    LocationStatus result;
    try {
      result = await source.prepare(askPermission: askPermission);
    } catch (error) {
      debugPrint('Location check failed: $error');
      result = LocationStatus.serviceOff;
    }
    _preparing = false;
    if (_disposed) return;

    status = result;
    if (result == LocationStatus.ready) {
      _subscription ??= source.positions().listen(
        (point) {
          final before = tracker.state;
          tracker.add(point);
          // Auto-pause may have stopped or restarted the clock.
          if (tracker.state != before) {
            _updateNotification();
            _save();
          }
          notifyListeners();
        },
        onError: (Object error) {
          debugPrint('GPS stopped: $error');
          _stopListening();
          status = LocationStatus.serviceOff;
          notifyListeners();
        },
      );
    } else {
      _stopListening();
    }
    // Keeps the time and signal display up to date.
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    notifyListeners();
  }

  Future<void> checkBattery() async {
    try {
      final restricted = await service.batteryRestricted();
      if (_disposed) return;
      batteryRestricted = restricted;
      notifyListeners();
    } catch (error) {
      debugPrint('Battery check failed: $error');
    }
  }

  void allowBackground() => _call(service.allowBackground);

  Future<void> start() async {
    tracker.autoPause = settings?.autoPause ?? false;
    tracker.start();
    _startedAt = _clock();
    _weightKg = settings?.weightKg;
    notifyListeners();
    _save();
    _serviceStarted = true;
    _call(() async {
      if (!await service.start(_snapshot())) _onServiceFailed();
    });
    // Asked after the service starts, so that the run is already protected.
    try {
      final allowed = await service.requestNotifications();
      if (_disposed) return;
      notificationsOff = !allowed;
      if (allowed) _updateNotification();
      notifyListeners();
    } catch (error) {
      debugPrint('Notification permission failed: $error');
    }
  }

  void pause() {
    tracker.pause();
    _updateNotification();
    _save();
    notifyListeners();
  }

  void resume() {
    tracker.resume();
    _updateNotification();
    notifyListeners();
  }

  void finish() {
    // The notification may have resumed the run while the dialog was open.
    tracker.pause();
    tracker.finish();
    if (tracker.state == RunState.finished) {
      _shutDown();
      if (tracker.distanceMeters > 0) {
        saveStatus = SaveStatus.saving;
        _save();
      } else {
        saveStatus = SaveStatus.nothing;
        _delete();
      }
    }
    notifyListeners();
  }

  void retrySave() {
    if (saveStatus != SaveStatus.failed) return;
    saveStatus = SaveStatus.saving;
    notifyListeners();
    _save();
  }

  /// Throws the run away. Leaving without this keeps it, to be recovered.
  void discard() {
    _discarded = true;
    _delete();
  }

  /// Writes run one at a time, in the order they were asked for.
  void _queue(Future<void> Function() action) {
    _saveQueue = _saveQueue.then((_) => action()).catchError((Object e) {
      debugPrint('Saving failed: $e');
      saveFailed = true;
      if (saveStatus == SaveStatus.saving) saveStatus = SaveStatus.failed;
      if (!_disposed) notifyListeners();
    });
  }

  void _save() {
    _secondsSinceSave = 0;
    _queue(() async {
      final started = _startedAt;
      if (started == null || _discarded || saveStatus == SaveStatus.nothing) {
        return;
      }
      final store = history.store;
      final id = _runId ??= await store.create(
        started.toUtc(),
        started.toLocal().timeZoneOffset,
        weightKg: _weightKg,
      );
      final finished = tracker.state == RunState.finished;
      final count = tracker.counted.length;
      await store.save(
        id,
        newPoints: tracker.counted.sublist(_savedPoints, count),
        elapsed: tracker.elapsed,
        distanceMeters: tracker.distanceMeters,
        longestGap: tracker.longestGap,
        finished: finished,
      );
      _savedPoints = count;
      saveFailed = false;
      if (finished) {
        saveStatus = SaveStatus.saved;
        await history.reload();
      }
      if (!_disposed) notifyListeners();
    });
  }

  void _delete() {
    _queue(() async {
      final id = _runId;
      if (id == null) return;
      await history.store.delete(id);
      _runId = null;
    });
  }

  void openSettings() {
    final problem = status;
    if (problem != null) source.openSettings(problem);
  }

  void _stopListening() {
    _subscription?.cancel();
    _subscription = null;
  }

  RunSnapshot _snapshot() => RunSnapshot(
    paused: tracker.state == RunState.paused,
    autoPaused: tracker.autoPaused,
    elapsed: tracker.elapsed,
    distanceMeters: tracker.distanceMeters,
    averagePace: tracker.averagePace,
  );

  bool get _active =>
      tracker.state == RunState.running || tracker.state == RunState.paused;

  /// Runs service calls one at a time, so that stop never overtakes start.
  void _call(Future<void> Function() action) {
    _serviceQueue = _serviceQueue.then((_) => action()).catchError((Object e) {
      debugPrint('Run service: $e');
      if (tracker.state != RunState.finished && !_disposed) _onServiceFailed();
    });
  }

  void _updateNotification() {
    if (!_active || !_serviceStarted) return;
    final run = _snapshot();
    _secondsSinceUpdate = 0;
    _shown = '${run.title}|${run.text}';
    _call(() => service.update(run));
  }

  void _tick() {
    _secondsSinceUpdate++;
    if (++_secondsSinceSave >= saveInterval && _active) _save();
    if (_secondsSinceUpdate >= notificationInterval && _active) {
      final run = _snapshot();
      if ('${run.title}|${run.text}' != _shown) _updateNotification();
    }
    notifyListeners();
  }

  void _toggle() {
    if (tracker.state == RunState.running) {
      pause();
    } else if (tracker.state == RunState.paused) {
      resume();
    }
  }

  void _onServiceFailed() {
    if (_disposed) return;
    serviceFailed = true;
    notifyListeners();
  }

  void _shutDown() {
    _stopListening();
    _timer?.cancel();
    _timer = null;
    if (_serviceStarted) {
      _serviceStarted = false;
      _call(service.stop);
    }
  }

  @override
  void dispose() {
    _disposed = true;
    service.listen();
    _shutDown();
    super.dispose();
  }
}
