import 'package:material_ui/material_ui.dart';

import '../tracking/tracking_services.dart';
import '../widgets/empty_message.dart';
import '../widgets/run_tile.dart';
import '../widgets/totals_card.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final history = TrackingServices.of(context).history;
    return Scaffold(
      appBar: AppBar(title: const Text('History')),
      body: ListenableBuilder(
        listenable: history,
        builder: (context, _) {
          final runs = history.runs;
          if (runs.isEmpty) {
            return Center(
              child: SingleChildScrollView(
                child: history.failed
                    ? Column(
                        children: [
                          const EmptyMessage(
                            icon: Icons.error_outline,
                            title: 'Could not read your runs',
                            detail: 'They have not been deleted.',
                          ),
                          TextButton(
                            onPressed: history.load,
                            child: const Text('Try again'),
                          ),
                        ],
                      )
                    : const EmptyMessage(
                        icon: Icons.history,
                        title: 'No runs yet',
                        detail: 'Saved runs will be listed here.',
                      ),
              ),
            );
          }
          // The totals come first, then one row for each run.
          return ListView.builder(
            padding: const EdgeInsets.all(16),
            itemCount: runs.length + 1,
            itemBuilder: (context, index) {
              if (index > 0) return RunTile(runs[index - 1]);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'All time',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  TotalsCard(history.allTime),
                  const SizedBox(height: 16),
                ],
              );
            },
          );
        },
      ),
    );
  }
}
