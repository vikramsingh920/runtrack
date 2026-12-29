import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../analysis/pace_bands.dart';
import '../analysis/run_analysis.dart';
import '../format.dart';
import '../history/saved_run.dart';
import '../map/pace_key.dart';
import '../map/route_lines.dart';
import '../map/route_map.dart';
import '../tracking/tracking_services.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/elevation_chart.dart';
import '../widgets/run_bests.dart';
import '../widgets/run_figures.dart';
import '../widgets/splits_table.dart';
import '../widgets/stat_tile.dart';
import 'full_map_screen.dart';
import 'share_screen.dart';

class RunDetailsScreen extends StatefulWidget {
  const RunDetailsScreen(this.run, {super.key});

  final SavedRun run;

  @override
  State<RunDetailsScreen> createState() => _RunDetailsScreenState();
}

class _RunDetailsScreenState extends State<RunDetailsScreen> {
  SavedRun get run => widget.run;

  // Loaded once and shared by everything that needs the points.
  late final Future<RunPoints> _points = TrackingServices.of(context)
      .history
      .store
      .points(run.id);
  late final Future<({List<List<LatLng>> lines, List<PaceStretch> pace})>
  _route = _points.then(
    (points) => (lines: routeLines(points), pace: paceStretches(points)),
  );
  late final Future<RunAnalysis> _analysis = _points.then(
    (points) => RunAnalysis.of(points, run.elapsed),
  );

  /// Calories, climb, splits and the graph. Shows nothing if it fails, so
  /// that the rest of the screen still works.
  Widget _details() {
    return FutureBuilder(
      future: _analysis,
      builder: (context, snapshot) {
        final analysis = snapshot.data;
        if (analysis == null) return const SizedBox.shrink();
        final elevation = analysis.elevation;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: 16),
            RunFigures(analysis: analysis, weightKg: run.weightKg),
            if (analysis.splits.isNotEmpty) ...[
              const SizedBox(height: 16),
              SplitsTable(analysis.splits),
            ],
            if (elevation != null) ...[
              const SizedBox(height: 16),
              ElevationChart(elevation),
            ],
          ],
        );
      },
    );
  }

  Widget _map() {
    return FutureBuilder(
      future: _route,
      builder: (context, snapshot) => Column(
        children: [
          SizedBox(height: 220, child: _mapFor(snapshot)),
          if (snapshot.data?.pace.isNotEmpty ?? false) ...[
            const SizedBox(height: 8),
            const PaceKey(),
          ],
        ],
      ),
    );
  }

  Widget _mapFor(
    AsyncSnapshot<({List<List<LatLng>> lines, List<PaceStretch> pace})>
    snapshot,
  ) {
    if (snapshot.hasError) {
      return const Center(child: Text('Could not load the route.'));
    }
    final route = snapshot.data;
    if (route == null) {
      return const Center(child: Text('Loading route…'));
    }
    return RouteMap(
      lines: route.lines,
      pace: route.pace,
      onTap: () => FullMapScreen.open(context, route.lines, pace: route.pace),
    );
  }

  Future<void> _share() async {
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final points = await _points;
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => ShareScreen(run, points)),
      );
    } catch (error) {
      debugPrint('Could not read the run: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not load the route.')),
      );
    }
  }

  Future<void> _delete(BuildContext context) async {
    final history = TrackingServices.of(context).history;
    final navigator = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final yes = await confirm(
      context,
      'Delete this run?',
      'This cannot be undone.',
      'Delete run',
    );
    if (!yes) return;
    try {
      await history.delete(run.id);
      navigator.pop();
    } catch (error) {
      debugPrint('Delete failed: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not delete the run.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final start = run.localStart;
    final muted = TextStyle(
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(formatDate(start)),
        actions: [
          IconButton(
            tooltip: 'Share',
            icon: const Icon(Icons.share),
            onPressed: _share,
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Text(
              'Started at ${formatTime(start)}',
              textAlign: TextAlign.center,
              style: muted,
            ),
            const SizedBox(height: 12),
            _map(),
            const SizedBox(height: 16),
            StatTile(
              label: 'km',
              value: formatKm(run.distanceMeters),
              valueSize: 48,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'time',
                    value: formatDuration(run.elapsed),
                  ),
                ),
                Expanded(
                  child: StatTile(
                    label: 'average pace /km',
                    value: formatPace(run.averagePace),
                  ),
                ),
              ],
            ),
            RunBests(run.id),
            _details(),
            const SizedBox(height: 16),
            Text(
              'Longest GPS gap: ${run.longestGap.inSeconds} s',
              textAlign: TextAlign.center,
              style: muted,
            ),
            if (run.status == SavedStatus.recovered) ...[
              const SizedBox(height: 8),
              Text(
                'Recovered: this run was interrupted, so its last few seconds '
                'may be missing.',
                textAlign: TextAlign.center,
                style: muted,
              ),
            ],
            const SizedBox(height: 16),
            OutlinedButton.icon(
              onPressed: () => _delete(context),
              icon: const Icon(Icons.delete_outline),
              label: const Text('Delete'),
            ),
          ],
        ),
      ),
    );
  }
}
