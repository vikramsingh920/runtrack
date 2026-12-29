import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../analysis/splits.dart';
import '../format.dart';

/// One row for each kilometre. A longer bar means faster.
class SplitsTable extends StatelessWidget {
  const SplitsTable(this.splits, {super.key});

  final List<KmSplit> splits;

  @override
  Widget build(BuildContext context) {
    final marks = extremes(splits);
    final best = splits.map((s) => s.secondsPerKm).reduce(math.min);
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Splits', style: theme.textTheme.titleMedium),
        for (final (i, split) in splits.indexed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: MergeSemantics(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: 12,
                    children: [
                      Text(
                        [
                          split.full
                              ? 'Km ${i + 1}'
                              : 'Last ${formatKm(split.meters)} km',
                          if (i == marks?.fastest) 'Fastest',
                          if (i == marks?.slowest) 'Slowest',
                        ].join(' · '),
                      ),
                      Text(
                        split.full
                            ? formatDuration(_rounded(split.time))
                            : '${formatDuration(_rounded(split.time))} '
                                  '(${formatPace(split.secondsPerKm)} /km)',
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  FractionallySizedBox(
                    alignment: Alignment.centerLeft,
                    widthFactor: split.secondsPerKm > 0
                        ? (best / split.secondsPerKm).clamp(0.05, 1.0)
                        : 1.0,
                    child: Container(
                      height: 6,
                      decoration: BoxDecoration(
                        color: i == marks?.fastest
                            ? theme.colorScheme.primary
                            : theme.colorScheme.primary.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  static Duration _rounded(Duration time) =>
      Duration(seconds: (time.inMilliseconds / 1000).round());
}
