import 'package:material_ui/material_ui.dart';

import '../analysis/prediction.dart';
import '../best/best_times.dart';
import '../best/race_distance.dart';
import '../format.dart';
import '../screens/distance_screen.dart';

/// One distance in the best times list. Tapping it opens the distance.
class BestTimeRow extends StatelessWidget {
  const BestTimeRow(this.times, this.distance, {super.key});

  final BestTimes times;
  final RaceDistance distance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final best = times.best(distance.meters);
    final prediction = times.prediction(distance.meters);
    return Card(
      child: InkWell(
        onTap: () => DistanceScreen.open(context, distance.meters),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: MergeSemantics(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(distance.name, style: theme.textTheme.titleMedium),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 16,
                  children: [
                    Text(
                      'Best ${best == null ? '--' : formatRaceTime(best.time)}',
                    ),
                    Text('Predicted ${_predicted(prediction)}'),
                  ],
                ),
                if (distance.target case final target?)
                  Text(
                    'Target ${formatRaceTime(target)} '
                    '(${_progress(best, target)})',
                    style: TextStyle(color: theme.colorScheme.primary),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _predicted(Prediction? prediction) {
    if (prediction == null) return '--';
    final rough = prediction.rough ? ' (rough)' : '';
    return '${formatRaceTime(prediction.time)}$rough';
  }

  static String _progress(Effort? best, Duration target) {
    if (best == null) return 'no time yet';
    final left = wholeSeconds(best.time) - target.inSeconds;
    return left <= 0
        ? 'reached'
        : '${formatDuration(Duration(seconds: left))} to go';
  }
}
