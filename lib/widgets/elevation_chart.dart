import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../analysis/elevation.dart';
import '../format.dart';

/// Height compared with the start, along the distance.
class ElevationChart extends StatelessWidget {
  const ElevationChart(this.elevation, {super.key});

  final Elevation elevation;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final all = elevation.stretches.expand((s) => s);
    final highest = all.map((a) => a.height).reduce(math.max);
    final lowest = all.map((a) => a.height).reduce(math.min);
    final meters = all.map((a) => a.meters).reduce(math.max);
    final muted = TextStyle(color: theme.colorScheme.onSurfaceVariant);
    String signed(double h) => '${h.round() > 0 ? '+' : ''}${h.round()} m';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Elevation', style: theme.textTheme.titleMedium),
        Text(
          'Compared with your start: highest ${signed(highest)}, '
          'lowest ${signed(lowest)}',
          style: muted,
        ),
        const SizedBox(height: 8),
        SizedBox(
          height: 120,
          child: CustomPaint(
            painter: _ElevationPainter(
              elevation,
              highest: highest,
              lowest: lowest,
              meters: meters,
              line: theme.colorScheme.primary,
              start: theme.colorScheme.outlineVariant,
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          children: [
            Text('0 km', style: muted),
            Text('${formatKm(meters)} km', style: muted),
          ],
        ),
      ],
    );
  }
}

class _ElevationPainter extends CustomPainter {
  _ElevationPainter(
    this.elevation, {
    required this.highest,
    required this.lowest,
    required this.meters,
    required this.line,
    required this.start,
  });

  /// The graph never spans less than this (metres), so that flat ground does
  /// not look like hills.
  static const minSpan = 20.0;

  final Elevation elevation;
  final double highest;
  final double lowest;
  final double meters;
  final Color line;
  final Color start;

  @override
  void paint(Canvas canvas, Size size) {
    final span = math.max(minSpan, highest - lowest);
    final bottom = (highest + lowest - span) / 2;
    double y(double height) =>
        size.height - (height - bottom) / span * size.height;
    double x(double at) => at / meters * size.width;

    canvas.drawLine(
      Offset(0, y(0)),
      Offset(size.width, y(0)),
      Paint()
        ..color = start
        ..strokeWidth = 1,
    );
    final paint = Paint()
      ..color = line
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final stretch in elevation.stretches) {
      final path = Path()
        ..moveTo(x(stretch.first.meters), y(stretch.first.height));
      for (final at in stretch.skip(1)) {
        path.lineTo(x(at.meters), y(at.height));
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(_ElevationPainter old) => old.elevation != elevation;
}
