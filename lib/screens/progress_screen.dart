import 'package:material_ui/material_ui.dart';

import '../best/best_times.dart';
import '../format.dart';
import '../history/saved_run.dart';
import '../tracking/tracking_services.dart';
import '../widgets/best_time_row.dart';
import '../widgets/distance_dialog.dart';
import '../widgets/label_value_row.dart';
import '../widgets/month_card.dart';
import '../widgets/month_chart.dart';
import '../widgets/streak_calendar.dart';

class ProgressScreen extends StatelessWidget {
  const ProgressScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final services = TrackingServices.of(context);
    final history = services.history;
    final times = services.bestTimes;
    final titleStyle = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('Progress')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          ListenableBuilder(
            listenable: Listenable.merge([history, services.settings]),
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('This month', style: titleStyle),
                const SizedBox(height: 8),
                MonthCard(
                  totals: history.thisMonth,
                  today: history.today,
                  goalKm: services.settings.monthGoalKm,
                ),
                const SizedBox(height: 24),
                Text('Months', style: titleStyle),
                const SizedBox(height: 8),
                MonthChart(history.months),
                const SizedBox(height: 24),
                Text('Streak calendar', style: titleStyle),
                StreakCalendar(runs: history.runs, today: history.today),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text('Totals', style: titleStyle),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: history,
            builder: (context, _) => Card(
              child: Column(
                children: [
                  _TotalRow('This week', history.thisWeek),
                  _TotalRow('All time', history.allTime),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text('Streak', style: titleStyle),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: history,
            builder: (context, _) {
              final streak = history.streak;
              return Card(
                child: Column(
                  children: [
                    LabelValueRow('Current', formatDays(streak.current)),
                    LabelValueRow('Longest', formatDays(streak.longest)),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: 24),
          Text('Best times', style: titleStyle),
          const SizedBox(height: 8),
          ListenableBuilder(
            listenable: times,
            builder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (times.working)
                  const Text('Working out your best times…')
                else if (times.failed)
                  const Text('Could not work out your best times.'),
                for (final distance in times.distances)
                  BestTimeRow(times, distance),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: () => _addDistance(context, times),
                  icon: const Icon(Icons.add),
                  label: const Text('Add distance'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _addDistance(BuildContext context, BestTimes times) async {
    final messenger = ScaffoldMessenger.of(context);
    final meters = await askDistance(context, times);
    if (meters == null) return;
    try {
      await times.addDistance(meters);
    } catch (error) {
      debugPrint('Could not add the distance: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not add the distance.')),
      );
    }
  }
}

class _TotalRow extends StatelessWidget {
  const _TotalRow(this.label, this.totals);

  final String label;
  final RunTotals totals;

  @override
  Widget build(BuildContext context) {
    return LabelValueRow(label, '${formatKm(totals.distanceMeters)} km');
  }
}
