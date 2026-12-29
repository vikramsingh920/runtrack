import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../analysis/prediction.dart';
import '../format.dart';

/// The time of each run over one distance, oldest first. Higher is faster.
class EffortChart extends StatelessWidget {
  const EffortChart(this.efforts, {super.key, this.target});

  /// In date order.
  final List<Effort> efforts;
  final Duration? target;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final times = [for (final e in efforts) wholeSeconds(e.time)];
    final fastest = times.reduce(math.min);
    final slowest = times.reduce(math.max);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    String time(int seconds) => formatDuration(Duration(seconds: seconds));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Fastest ${time(fastest)}, slowest ${time(slowest)}. '
          'Higher is faster.'
          '${target == null ? '' : ' The flat line is your target.'}',
          style: muted,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 120,
          child: CustomPaint(
            painter: _EffortPainter(
              times,
              target: target?.inSeconds,
              line: theme.colorScheme.primary,
              targetLine: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          children: [
            Text(formatDate(efforts.first.localStart), style: muted),
            Text(formatDate(efforts.last.localStart), style: muted),
          ],
        ),
      ],
    );
  }
}

class _EffortPainter extends CustomPainter {
  _EffortPainter(
    this.times, {
    required this.target,
    required this.line,
    required this.targetLine,
  });

  final List<int> times;
  final int? target;
  final Color line;
  final Color targetLine;

  @override
  void paint(Canvas canvas, Size size) {
    const edge = 5.0; // keeps the dots inside
    final all = [...times, ?target];
    final low = all.reduce(math.min);
    final span = math.max(1, all.reduce(math.max) - low);
    double y(int seconds) =>
        edge + (seconds - low) / span * (size.height - 2 * edge);
    double x(int i) => times.length == 1
        ? size.width / 2
        : edge + i / (times.length - 1) * (size.width - 2 * edge);

    if (target case final target?) {
      canvas.drawLine(
        Offset(0, y(target)),
        Offset(size.width, y(target)),
        Paint()
          ..color = targetLine
          ..strokeWidth = 1,
      );
    }
    final paint = Paint()
      ..color = line
      ..strokeWidth = 2;
    for (var i = 0; i < times.length; i++) {
      final at = Offset(x(i), y(times[i]));
      if (i > 0) canvas.drawLine(Offset(x(i - 1), y(times[i - 1])), at, paint);
      canvas.drawCircle(at, 4, paint);
    }
  }

  @override
  bool shouldRepaint(_EffortPainter old) => true;
}
