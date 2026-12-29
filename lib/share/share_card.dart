import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';

import '../analysis/pace_bands.dart';
import '../credit.dart';
import '../format.dart';
import '../history/saved_run.dart';
import '../theme.dart';

const shareCardSize = Size(1080, 1350);

/// Draws a run as a PNG picture: the shape of its route and its numbers. It
/// never holds coordinates, place names or the time of day.
Future<Uint8List> drawShareCard(SavedRun run, RunPoints points) async {
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder);
  canvas.drawRect(
    Offset.zero & shareCardSize,
    Paint()..color = AppColors.background,
  );
  _text(
    canvas,
    'RunTrack',
    const Rect.fromLTWH(80, 60, 460, 60),
    44,
    AppColors.accent,
    TextAlign.left,
  );
  _text(
    canvas,
    formatDate(run.localStart),
    const Rect.fromLTWH(540, 60, 460, 60),
    36,
    AppColors.mutedText,
    TextAlign.right,
  );
  _route(canvas, points, const Rect.fromLTWH(140, 190, 800, 640));
  _text(
    canvas,
    '${formatKm(run.distanceMeters)} km',
    const Rect.fromLTWH(80, 900, 920, 170),
    140,
    AppColors.text,
    TextAlign.center,
  );
  _figure(canvas, formatDuration(run.elapsed), 'time', 80);
  _figure(canvas, formatPace(run.averagePace), 'average pace /km', 540);
  _text(
    canvas,
    shareFooter,
    const Rect.fromLTWH(80, 1280, 920, 44),
    30,
    AppColors.accent,
    TextAlign.center,
  );

  final picture = recorder.endRecording();
  final image = await picture.toImage(
    shareCardSize.width.toInt(),
    shareCardSize.height.toInt(),
  );
  try {
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    return data!.buffer.asUint8List();
  } finally {
    image.dispose();
    picture.dispose();
  }
}

void _figure(Canvas canvas, String value, String label, double left) {
  _text(
    canvas,
    value,
    Rect.fromLTWH(left, 1110, 460, 90),
    72,
    AppColors.text,
    TextAlign.center,
  );
  _text(
    canvas,
    label,
    Rect.fromLTWH(left, 1205, 460, 50),
    34,
    AppColors.mutedText,
    TextAlign.center,
  );
}

/// Writes one line in the middle of [box], smaller if it does not fit.
void _text(
  Canvas canvas,
  String text,
  Rect box,
  double size,
  Color colour,
  TextAlign align,
) {
  final painter = TextPainter(
    text: TextSpan(
      text: text,
      style: TextStyle(
        fontFamily: 'Roboto',
        color: colour,
        fontSize: size,
        fontWeight: FontWeight.bold,
      ),
    ),
    textDirection: TextDirection.ltr,
    maxLines: 1,
  )..layout();
  final scale = math.min(
    1.0,
    math.min(box.width / painter.width, box.height / painter.height),
  );
  final spare = box.width - painter.width * scale;
  canvas
    ..save()
    ..translate(
      box.left +
          switch (align) {
            TextAlign.left => 0,
            TextAlign.right => spare,
            _ => spare / 2,
          },
      box.top + (box.height - painter.height * scale) / 2,
    )
    ..scale(scale);
  painter.paint(canvas, Offset.zero);
  canvas.restore();
  painter.dispose();
}

void _route(Canvas canvas, RunPoints points, Rect box) {
  final stretches = paceStretches(points);
  if (stretches.isEmpty) return;
  final all = [for (final s in stretches) ...s.points];
  final middle = all.first.latitude * math.pi / 180;
  // Degrees of longitude get narrower away from the equator.
  Offset flat(double latitude, double longitude) =>
      Offset(longitude * math.cos(middle), -latitude);
  final flatAll = [for (final p in all) flat(p.latitude, p.longitude)];
  final left = flatAll.map((o) => o.dx).reduce(math.min);
  final right = flatAll.map((o) => o.dx).reduce(math.max);
  final top = flatAll.map((o) => o.dy).reduce(math.min);
  final bottom = flatAll.map((o) => o.dy).reduce(math.max);
  final width = right - left;
  final height = bottom - top;
  if (width == 0 && height == 0) return;
  final scale = math.min(
    width == 0 ? double.infinity : box.width / width,
    height == 0 ? double.infinity : box.height / height,
  );
  final centre = Offset((left + right) / 2, (top + bottom) / 2);

  for (final stretch in stretches) {
    final path = Path();
    for (final (i, p) in stretch.points.indexed) {
      final at = box.center + (flat(p.latitude, p.longitude) - centre) * scale;
      i == 0 ? path.moveTo(at.dx, at.dy) : path.lineTo(at.dx, at.dy);
    }
    canvas.drawPath(
      path,
      Paint()
        ..color = AppColors.pace[stretch.band.index]
        ..style = PaintingStyle.stroke
        ..strokeWidth = 14
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }
}
