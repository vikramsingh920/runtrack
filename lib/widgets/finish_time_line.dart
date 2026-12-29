import 'package:material_ui/material_ui.dart';

import '../analysis/finish_time.dart';
import '../best/race_distance.dart';
import '../format.dart';
import '../tracking/run_tracker.dart';
import '../tracking/tracking_services.dart';

/// The chosen distance and when the runner will finish it. Tapping it chooses
/// another distance.
class FinishTimeLine extends StatelessWidget {
  const FinishTimeLine(this.tracker, {super.key});

  final RunTracker tracker;

  @override
  Widget build(BuildContext context) {
    final services = TrackingServices.of(context);
    final settings = services.settings;
    final times = services.bestTimes;
    return ListenableBuilder(
      listenable: Listenable.merge([settings, times]),
      builder: (context, _) {
        final chosen = settings.liveMeters;
        // Null too if the runner's own distance has been removed since.
        final distance = chosen == null ? null : times.distance(chosen);
        final finish = distance == null
            ? null
            : finishTime(tracker.counted, tracker.elapsed, distance.meters);
        final comparison = distance == null || finish == null
            ? null
            : _compare(
                finish.time,
                distance.target,
                times.best(distance.meters)?.time,
              );
        return Column(
          children: [
            TextButton(
              onPressed: () => _choose(context),
              child: Text(_text(distance, finish), textAlign: TextAlign.center),
            ),
            if (comparison != null)
              Text(
                comparison,
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
          ],
        );
      },
    );
  }

  static String _text(RaceDistance? distance, FinishTime? finish) {
    if (distance == null) return 'Finish time: choose a distance';
    if (finish == null) return '${distance.name} finish time: after 0.5 km';
    final time = formatRaceTime(finish.time);
    return finish.done
        ? '${distance.name} done in $time'
        : '${distance.name} in about $time';
  }

  static String? _compare(Duration time, Duration? target, Duration? best) {
    final goal = target ?? best;
    if (goal == null) return null;
    final name = target != null ? 'your target' : 'your best';
    final behind = wholeSeconds(time) - wholeSeconds(goal);
    if (behind == 0) return 'Level with $name';
    final gap = formatDuration(Duration(seconds: behind.abs()));
    return '$gap ${behind > 0 ? 'behind' : 'ahead of'} $name';
  }

  Future<void> _choose(BuildContext context) async {
    final services = TrackingServices.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final answer = await showDialog<({int? meters})>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('Show finish time for'),
        children: [
          for (final distance in services.bestTimes.distances)
            SimpleDialogOption(
              onPressed: () =>
                  Navigator.of(context).pop((meters: distance.meters)),
              child: Text(distance.name),
            ),
          SimpleDialogOption(
            onPressed: () => Navigator.of(context).pop((meters: null)),
            child: const Text('None'),
          ),
        ],
      ),
    );
    if (answer == null) return;
    try {
      await services.settings.setLiveMeters(answer.meters);
    } catch (error) {
      debugPrint('Could not save the distance: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save your choice.')),
      );
    }
  }
}
