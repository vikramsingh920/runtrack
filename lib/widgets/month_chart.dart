import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../history/calendar.dart';

/// A bar for each month. Tapping one shows its totals.
class MonthChart extends StatefulWidget {
  const MonthChart(this.months, {super.key});

  /// Oldest first.
  final List<MonthTotal> months;

  @override
  State<MonthChart> createState() => _MonthChartState();
}

class _MonthChartState extends State<MonthChart> {
  DateTime? _chosen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final months = widget.months;
    final shown = months.firstWhere(
      (m) => m.month == _chosen,
      orElse: () => months.last,
    );
    final most = months.map((m) => m.totals.distanceMeters).reduce(math.max);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            for (final m in months)
              Expanded(
                child: Semantics(
                  container: true,
                  button: true,
                  selected: m == shown,
                  label:
                      '${formatMonth(m.month)}: '
                      '${formatKm(m.totals.distanceMeters)} km',
                  excludeSemantics: true,
                  onTap: () => setState(() => _chosen = m.month),
                  child: InkWell(
                    key: ValueKey(m.month),
                    onTap: () => setState(() => _chosen = m.month),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: Column(
                        children: [
                          SizedBox(
                            height: 120,
                            child: Align(
                              alignment: Alignment.bottomCenter,
                              child: Container(
                                // An empty month still shows a thin line.
                                height: most == 0
                                    ? 2
                                    : 2 + 118 * m.totals.distanceMeters / most,
                                decoration: BoxDecoration(
                                  color: scheme.primary.withValues(
                                    alpha: m == shown ? 1 : 0.45,
                                  ),
                                  borderRadius: const BorderRadius.vertical(
                                    top: Radius.circular(3),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 4),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(formatMonth(m.month)[0]),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          '${formatMonth(shown.month)}: '
          '${formatKm(shown.totals.distanceMeters)} km · '
          '${formatDuration(shown.totals.elapsed)} · '
          '${formatRuns(shown.totals.count)}',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
