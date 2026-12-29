import 'package:material_ui/material_ui.dart';

import '../analysis/prediction.dart';
import '../best/best_times.dart';
import '../best/race_distance.dart';
import '../format.dart';
import '../tracking/run_tracker.dart';
import '../tracking/tracking_services.dart';
import '../widgets/confirm_dialog.dart';
import '../widgets/effort_chart.dart';
import '../widgets/label_value_row.dart';
import '../widgets/target_dialog.dart';
import 'run_details_screen.dart';

/// Everything about one distance.
class DistanceScreen extends StatelessWidget {
  const DistanceScreen(this.meters, {super.key});

  final int meters;

  static void open(BuildContext context, int meters) => Navigator.of(context)
      .push(MaterialPageRoute<void>(builder: (_) => DistanceScreen(meters)));

  void _openRun(BuildContext context, int runId) {
    final history = TrackingServices.of(context).history;
    final run = history.runs.where((r) => r.id == runId).firstOrNull;
    if (run == null) return;
    Navigator.of(context)
        .push(MaterialPageRoute<void>(builder: (_) => RunDetailsScreen(run)));
  }

  /// Says so if a change could not be saved.
  Future<void> _change(
    BuildContext context,
    Future<void> Function() change,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      await change();
    } catch (error) {
      debugPrint('Could not save: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save the change.')),
      );
    }
  }

  Future<void> _setTarget(BuildContext context, RaceDistance distance) async {
    final times = TrackingServices.of(context).bestTimes;
    final target = await askTarget(context, distance);
    if (target == null || !context.mounted) return;
    await _change(context, () => times.setTarget(meters, target));
  }

  Future<void> _remove(BuildContext context, RaceDistance distance) async {
    final times = TrackingServices.of(context).bestTimes;
    final navigator = Navigator.of(context);
    final yes = await confirm(
      context,
      'Remove ${distance.name}?',
      'Its target is removed too. Your runs are not affected.',
      'Remove distance',
    );
    if (!yes || !context.mounted) return;
    await _change(context, () async {
      await times.removeDistance(meters);
      navigator.pop();
    });
  }

  @override
  Widget build(BuildContext context) {
    final times = TrackingServices.of(context).bestTimes;
    return ListenableBuilder(
      listenable: times,
      builder: (context, _) {
        final distance = times.distance(meters);
        return Scaffold(
          appBar: AppBar(title: Text(distanceName(meters))),
          body: SafeArea(
            child: distance == null
                ? const SizedBox.shrink() // just removed
                : ListView(
                    padding: const EdgeInsets.all(16),
                    children: _sections(context, times, distance),
                  ),
          ),
        );
      },
    );
  }

  List<Widget> _sections(
    BuildContext context,
    BestTimes times,
    RaceDistance distance,
  ) {
    final theme = Theme.of(context);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    final efforts = times.efforts(meters);
    final best = efforts.firstOrNull;
    final prediction = times.prediction(meters);
    final target = distance.target;
    Widget title(String text) => Padding(
      padding: const EdgeInsets.only(top: 24, bottom: 8),
      child: Text(text, style: theme.textTheme.titleMedium),
    );
    Widget card(List<Widget> children, {VoidCallback? onTap}) => Card(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: children,
          ),
        ),
      ),
    );
    Widget big(String text) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(
        text,
        style: const TextStyle(fontSize: 36, fontWeight: FontWeight.bold),
      ),
    );

    return [
      if (times.working) Text('Working out your best times…', style: muted),
      title('Best time'),
      card(
        best == null
            ? [Text('No time yet. Run ${distance.name} to get one.')]
            : [
                big(formatRaceTime(best.time)),
                Text(
                  '${formatPace(paceFor(best.time, meters.toDouble()))} /km · '
                  '${formatDate(best.localStart)}',
                  style: muted,
                ),
              ],
        onTap: best == null ? null : () => _openRun(context, best.runId),
      ),
      title('Predicted time'),
      card(
        prediction == null
            ? const [Text('Run at least 1 km to get a prediction.')]
            : _predicted(prediction, big, muted),
      ),
      title('Target'),
      card([
        if (target == null)
          const Text('No target set.')
        else ...[
          big(formatRaceTime(target)),
          Text(_toGo(best, target), style: muted),
        ],
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => _setTarget(context, distance),
              child: Text(target == null ? 'Set target' : 'Change target'),
            ),
            if (target != null)
              TextButton(
                onPressed: () =>
                    _change(context, () => times.setTarget(meters, null)),
                child: const Text('Remove target'),
              ),
          ],
        ),
      ]),
      title('Your times'),
      if (efforts.length < 2)
        Text('A graph appears after 2 runs of this distance.', style: muted)
      else
        EffortChart(
          [...efforts]..sort((a, b) => a.startedAt.compareTo(b.startedAt)),
          target: target,
        ),
      if (efforts.isNotEmpty) ...[
        title('Fastest runs'),
        Card(
          child: Column(
            children: [
              for (final effort in efforts.take(5))
                InkWell(
                  onTap: () => _openRun(context, effort.runId),
                  child: LabelValueRow(
                    formatDate(effort.localStart),
                    formatRaceTime(effort.time),
                  ),
                ),
            ],
          ),
        ),
      ],
      if (distance.custom) ...[
        const SizedBox(height: 24),
        OutlinedButton.icon(
          onPressed: () => _remove(context, distance),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Remove distance'),
        ),
      ],
    ];
  }

  List<Widget> _predicted(
    Prediction prediction,
    Widget Function(String) big,
    TextStyle muted,
  ) {
    final from = prediction.from;
    return [
      big(formatRaceTime(prediction.time)),
      Text(
        'From your ${distanceName(from.meters)} in '
        '${formatRaceTime(from.time)} on ${formatDate(from.localStart)}',
        style: muted,
      ),
      if (prediction.rough)
        Text('Rough: you have not run anything close to this.', style: muted),
      if (prediction.older)
        Text(
          'No runs in the last 90 days, so this uses older ones.',
          style: muted,
        ),
    ];
  }

  String _toGo(Effort? best, Duration target) {
    final pace = formatPace(paceFor(target, meters.toDouble()));
    if (best == null) return 'Needs $pace /km';
    final left = wholeSeconds(best.time) - target.inSeconds;
    return left <= 0
        ? 'Target reached'
        : '${formatDuration(Duration(seconds: left))} to go · needs $pace /km';
  }
}
