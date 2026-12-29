import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../history/saved_run.dart';
import 'stat_tile.dart';

/// Distance, time and number of runs side by side.
class TotalsCard extends StatelessWidget {
  const TotalsCard(this.totals, {super.key});

  final RunTotals totals;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 8),
        child: Row(
          children: [
            Expanded(
              child: StatTile(
                label: 'km',
                value: formatKm(totals.distanceMeters),
              ),
            ),
            Expanded(
              child: StatTile(
                label: 'time',
                value: formatDuration(totals.elapsed),
              ),
            ),
            Expanded(
              child: StatTile(label: 'runs', value: '${totals.count}'),
            ),
          ],
        ),
      ),
    );
  }
}
