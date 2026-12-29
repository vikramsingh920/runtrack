import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../history/calendar.dart';
import '../history/saved_run.dart';
import 'totals_card.dart';

/// This month's totals, and how far along the goal is if there is one.
class MonthCard extends StatelessWidget {
  const MonthCard({
    super.key,
    required this.totals,
    required this.today,
    this.goalKm,
  });

  final RunTotals totals;
  final DateTime today;
  final int? goalKm;

  @override
  Widget build(BuildContext context) {
    final goal = goalKm;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TotalsCard(totals),
        if (goal != null) ...[
          const SizedBox(height: 8),
          LinearProgressIndicator(
            value: (totals.distanceMeters / (goal * 1000)).clamp(0.0, 1.0),
            minHeight: 8,
            borderRadius: BorderRadius.circular(4),
            semanticsLabel: 'Monthly goal',
          ),
          const SizedBox(height: 8),
          Text(_progress(goal)),
        ],
      ],
    );
  }

  String _progress(int goal) {
    final done = '${formatKm(totals.distanceMeters)} of $goal km';
    final left = goal * 1000 - totals.distanceMeters;
    if (left <= 0) return '$done · Goal reached';
    // Rounded up, so that it never says 0.00 km while short.
    final toGo = formatKm((left / 10).ceil() * 10);
    final days = daysIn(monthOf(today)) - today.day + 1;
    return '$done · $toGo km to go · ${formatDays(days)} left';
  }
}
