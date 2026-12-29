import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../tracking/tracking_services.dart';
import '../widgets/backup_reminder.dart';
import '../widgets/empty_message.dart';
import '../widgets/label_value_row.dart';
import '../widgets/run_tile.dart';
import '../widgets/streak_card.dart';
import '../widgets/totals_card.dart';
import 'live_run_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final history = TrackingServices.of(context).history;
    final titleStyle = Theme.of(context).textTheme.titleMedium;
    return Scaffold(
      appBar: AppBar(title: const Text('RunTrack')),
      body: ListenableBuilder(
        listenable: history,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            StreakCard(history.streak),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const LiveRunScreen()),
              ),
              icon: const Icon(Icons.directions_run, size: 28),
              label: const Text('Start Run'),
            ),
            const BackupReminder(),
            const SizedBox(height: 24),
            Text('This week', style: titleStyle),
            const SizedBox(height: 8),
            TotalsCard(history.thisWeek),
            const SizedBox(height: 16),
            Card(
              child: LabelValueRow(
                'All-time distance',
                '${formatKm(history.allTime.distanceMeters)} km',
                valueStyle: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 24),
            Text('Last run', style: titleStyle),
            const SizedBox(height: 8),
            if (history.runs.isEmpty)
              const Card(
                child: EmptyMessage(
                  icon: Icons.route,
                  title: 'No runs yet',
                  detail: 'Your most recent run will show here.',
                ),
              )
            else
              RunTile(history.runs.first),
          ],
        ),
      ),
    );
  }
}
