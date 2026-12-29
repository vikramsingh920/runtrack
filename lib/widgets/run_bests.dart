import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../tracking/tracking_services.dart';
import 'label_value_row.dart';

/// The best times one run took part in.
class RunBests extends StatelessWidget {
  const RunBests(this.runId, {super.key, this.onlyRecords = false});

  final int runId;

  /// Show only the distances this run holds the best time for, as news.
  final bool onlyRecords;

  @override
  Widget build(BuildContext context) {
    final times = TrackingServices.of(context).bestTimes;
    return ListenableBuilder(
      listenable: times,
      builder: (context, _) {
        final rows = <Widget>[];
        for (final distance in times.distances) {
          final efforts = times.efforts(distance.meters);
          final mine = efforts.where((e) => e.runId == runId).firstOrNull;
          if (mine == null) continue;
          final record = efforts.first.runId == runId;
          final time = formatRaceTime(mine.time);
          if (!onlyRecords) {
            rows.add(
              LabelValueRow(distance.name, record ? '$time · Your best' : time),
            );
          } else if (record) {
            rows.add(
              Text(
                efforts.length == 1
                    ? 'First ${distance.name} time: $time'
                    : 'New best ${distance.name}: $time',
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            );
          }
        }
        if (rows.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!onlyRecords) ...[
                Text(
                  'Best times in this run',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                Card(child: Column(children: rows)),
              ] else
                ...rows,
            ],
          ),
        );
      },
    );
  }
}
