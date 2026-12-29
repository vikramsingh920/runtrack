import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../analysis/pace_bands.dart';
import '../analysis/run_analysis.dart';
import '../format.dart';
import '../map/pace_key.dart';
import '../map/route_lines.dart';
import '../map/route_map.dart';
import '../tracking/location_source.dart';
import '../tracking/run_controller.dart';
import '../tracking/run_tracker.dart';
import '../tracking/tracking_services.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/finish_time_line.dart';
import '../widgets/run_bests.dart';
import '../widgets/run_figures.dart';
import '../widgets/stat_tile.dart';
import 'full_map_screen.dart';

class LiveRunScreen extends StatefulWidget {
  const LiveRunScreen({super.key});

  @override
  State<LiveRunScreen> createState() => _LiveRunScreenState();
}

class _LiveRunScreenState extends State<LiveRunScreen> {
  late final RunController _run;
  late final AppLifecycleListener _lifecycle;

  // Rebuilt only when a new point is counted.
  List<List<LatLng>> _lines = const [];
  int _linePoints = 0;

  // These are worked out once, when the run has finished.
  late final List<PaceStretch> _pace = paceStretches(_run.tracker.counted);
  late final RunAnalysis _analysis = RunAnalysis.of(
    _run.tracker.counted,
    _run.tracker.elapsed,
  );

  @override
  void initState() {
    super.initState();
    final services = TrackingServices.of(context);
    _run =
        RunController(
            source: services.source,
            service: services.service,
            history: services.history,
            settings: services.settings,
            clock: services.clock,
          )
          ..prepare()
          ..checkBattery();
    // Check again after the runner returns from the phone's settings. Without
    // asking, or closing the permission dialog would open it again.
    _lifecycle = AppLifecycleListener(
      onResume: () {
        _run.prepare(askPermission: false);
        _run.checkBattery();
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _run.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final yes = await confirm(
      context,
      'Finish this run?',
      'You cannot resume it afterwards.',
      'Finish run',
    );
    if (yes && mounted) _run.finish();
  }

  Future<void> _leave() async {
    final unsaved = _run.saveStatus == SaveStatus.failed;
    final yes = await confirm(
      context,
      unsaved ? 'Leave without saving?' : 'Discard this run?',
      unsaved
          ? 'The run could not be saved in full.'
          : 'Leaving now stops tracking and the run is lost.',
      unsaved ? 'Leave' : 'Discard',
    );
    if (!yes || !mounted) return;
    // A run that failed to save keeps what was saved along the way.
    if (!unsaved) _run.discard();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _run,
      builder: (context, _) {
        final state = _run.tracker.state;
        final active = state == RunState.running || state == RunState.paused;
        final unsaved = _run.saveStatus == SaveStatus.failed;
        return PopScope(
          canPop: !active && !unsaved,
          onPopInvokedWithResult: (didPop, result) {
            if (!didPop) _leave();
          },
          child: Scaffold(
            appBar: AppBar(
              title: Text(switch (state) {
                RunState.paused =>
                  _run.tracker.autoPaused ? 'Auto-paused' : 'Paused',
                RunState.finished => 'Run finished',
                _ => 'Run',
              }),
            ),
            body: SafeArea(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Large text needs more of the screen for the numbers.
                  final large = MediaQuery.textScalerOf(context).scale(10) > 13;
                  return Column(
                    children: [
                      SizedBox(
                        height: constraints.maxHeight * (large ? 0.22 : 0.4),
                        width: double.infinity,
                        child: _map(state),
                      ),
                      Expanded(child: _stats(state)),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: _buttons(state),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _map(RunState state) {
    final tracker = _run.tracker;
    if (tracker.counted.length != _linePoints) {
      _linePoints = tracker.counted.length;
      _lines = routeLines(tracker.counted);
    }
    final finished = state == RunState.finished;
    final position = tracker.latestPosition;
    return RouteMap(
      // The summary is a new map, fitted to the whole route.
      key: ValueKey(finished),
      lines: _lines,
      pace: finished ? _pace : const [],
      follow: !finished,
      position: position == null ? null : toLatLng(position),
      onTap: finished && _lines.isNotEmpty
          ? () => FullMapScreen.open(context, _lines, pace: _pace)
          : null,
    );
  }

  Widget _stats(RunState state) {
    final tracker = _run.tracker;
    final finished = state == RunState.finished;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      children: [
        if (!finished && _run.status != LocationStatus.ready) _gpsCard(),
        if (state == RunState.idle && _run.batteryRestricted) _batteryCard(),
        Row(
          children: [
            Expanded(
              child: StatTile(
                label: 'time',
                value: formatDuration(tracker.elapsed),
                valueSize: 44,
              ),
            ),
            Expanded(
              child: StatTile(
                label: 'km',
                value: formatKm(tracker.distanceMeters),
                valueSize: 44,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            if (!finished)
              Expanded(
                child: StatTile(
                  label: 'current pace /km',
                  value: formatPace(tracker.currentPace),
                ),
              ),
            Expanded(
              child: StatTile(
                label: 'average pace /km',
                value: formatPace(tracker.averagePace),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (!finished) FinishTimeLine(tracker),
        if (finished && _pace.isNotEmpty) ...[
          const PaceKey(),
          const SizedBox(height: 8),
        ],
        if (!finished && _run.status == LocationStatus.ready) ...[
          _gpsLine(),
          const SizedBox(height: 8),
        ],
        if (finished) ...[
          _note('Longest GPS gap: ${tracker.longestGap.inSeconds} s'),
          const SizedBox(height: 8),
          _saveResult(),
          if (_run.saveStatus == SaveStatus.saved)
            if (_run.runId case final id?) RunBests(id, onlyRecords: true),
          if (_run.saveStatus != SaveStatus.nothing) ...[
            const SizedBox(height: 8),
            RunFigures(analysis: _analysis, weightKg: _run.weightKg),
          ],
        ] else if (_run.serviceFailed)
          _note(
            'Locked-screen tracking could not start. Keep the screen on and '
            'this app open.',
          )
        else ...[
          _note(
            'You can lock your phone. Do not swipe RunTrack away from recent '
            'apps during a run.',
          ),
          if (_run.notificationsOff) ...[
            const SizedBox(height: 8),
            _note(
              'Notifications are off, so the lock screen will not show your '
              'run.',
            ),
          ],
        ],
        if (!finished && _run.saveFailed) ...[
          const SizedBox(height: 8),
          _note(
            'Could not save the run. Your phone may be full. RunTrack will '
            'keep trying.',
          ),
        ],
      ],
    );
  }

  Widget _saveResult() {
    return switch (_run.saveStatus) {
      SaveStatus.saved => Column(
        children: [
          _note('Saved to History'),
          if (_run.history.streak case final streak when streak.doneToday) ...[
            const SizedBox(height: 8),
            _note('🔥 ${formatDays(streak.current)} streak'),
          ],
        ],
      ),
      SaveStatus.nothing => _note(
        'No distance recorded, so nothing was saved.',
      ),
      SaveStatus.failed => Column(
        children: [
          _note('Could not save the run. Free some space and try again.'),
          TextButton(onPressed: _run.retrySave, child: const Text('Try again')),
        ],
      ),
      _ => _note('Saving…'),
    };
  }

  Widget _note(String text) {
    return Text(
      text,
      textAlign: TextAlign.center,
      style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
    );
  }

  Widget _batteryCard() {
    return Card(
      margin: const EdgeInsets.only(top: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            const Text(
              'Your phone may stop RunTrack while locked. Allow it below. On '
              'Xiaomi phones, also set Settings > Apps > Manage apps > '
              'RunTrack > Battery saver > No restrictions.',
              textAlign: TextAlign.center,
            ),
            TextButton(
              onPressed: _run.allowBackground,
              child: const Text('Allow background use'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _gpsLine() {
    final tracker = _run.tracker;
    final accuracy = tracker.lastAccuracy;
    final accuracyText = accuracy == null ? '' : ' (±${accuracy.round()} m)';
    return _note(
      '${tracker.hasGoodSignal ? 'GPS ready' : 'Finding GPS…'}$accuracyText',
    );
  }

  Widget _gpsCard() {
    final (icon, message, fix) = switch (_run.status) {
      null => (Icons.gps_not_fixed, 'Checking location…', null),
      LocationStatus.serviceOff => (
        Icons.location_off,
        'Location is turned off.',
        'Turn on location',
      ),
      LocationStatus.denied => (
        Icons.location_disabled,
        'RunTrack needs your location to track a run.',
        'Allow location',
      ),
      LocationStatus.deniedForever => (
        Icons.location_disabled,
        'Location is blocked. Allow it in the app settings.',
        'Open settings',
      ),
      LocationStatus.approximate => (
        Icons.location_searching,
        'Only approximate location is allowed. Turn on "Use precise location".',
        'Open settings',
      ),
      LocationStatus.ready => (Icons.gps_fixed, 'GPS ready', null),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          children: [
            Icon(icon, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 4),
            Text(message, textAlign: TextAlign.center),
            if (fix != null)
              TextButton(
                // Asking again only works while Android still shows a dialog.
                onPressed: _run.status == LocationStatus.denied
                    ? _run.prepare
                    : _run.openSettings,
                child: Text(fix),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buttons(RunState state) {
    switch (state) {
      case RunState.idle:
        final ready =
            _run.status == LocationStatus.ready && _run.tracker.hasGoodSignal;
        return _button('Start', ready ? _run.start : null);
      case RunState.running:
        return _button('Pause', _run.pause);
      case RunState.paused:
        return Row(
          children: [
            Expanded(child: _button('Resume', _run.resume)),
            const SizedBox(width: 12),
            Expanded(child: _button('Finish', _finish)),
          ],
        );
      case RunState.finished:
        return _button('Done', switch (_run.saveStatus) {
          SaveStatus.saving => null,
          SaveStatus.failed => _leave,
          _ => () => Navigator.of(context).pop(),
        });
    }
  }

  Widget _button(String label, VoidCallback? onPressed) {
    return FilledButton(
      onPressed: onPressed,
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label)),
    );
  }
}
