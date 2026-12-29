import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../history/saved_run.dart';
import '../screens/run_details_screen.dart';

/// A saved run in a list. Tapping it opens its details.
class RunTile extends StatelessWidget {
  const RunTile(this.run, {super.key});

  final SavedRun run;

  @override
  Widget build(BuildContext context) {
    final start = run.localStart;
    final recovered = run.status == SavedStatus.recovered ? ' · Recovered' : '';
    return Card(
      child: ListTile(
        title: Text(
          '${formatKm(run.distanceMeters)} km',
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        subtitle: Text(
          '${formatDate(start)} · ${formatTime(start)}$recovered\n'
          '${formatDuration(run.elapsed)} · '
          '${formatPace(run.averagePace)} /km',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.of(
          context,
        ).push(MaterialPageRoute<void>(builder: (_) => RunDetailsScreen(run))),
      ),
    );
  }
}
