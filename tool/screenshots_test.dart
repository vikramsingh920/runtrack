// Makes the pictures in docs/screenshots from made-up runs:
//
//   flutter test tool/screenshots_test.dart
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:runtrack/app_shell.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/screens/run_details_screen.dart';
import 'package:runtrack/share/share_card.dart';
import 'package:runtrack/theme.dart';
import 'package:runtrack/tracking/run_tracker.dart';
import 'package:runtrack/tracking/track_point.dart';
import 'package:runtrack/widgets/splits_table.dart';

import '../test/fakes.dart';

const folder = 'docs/screenshots';
const pixelRatio = 2.75;

/// A loop of [meters] in the sea off Africa, where nobody runs.
RunPoints sampleRun(DateTime start, double meters, double pace, int seed) {
  final random = Random(seed);
  final a = random.nextDouble() * 2 * pi;
  final b = random.nextDouble() * 2 * pi;
  final stretch = 0.6 + random.nextDouble() * 0.3;
  Offset shape(double t) {
    final r = 1 + 0.22 * sin(2 * t + a) + 0.13 * sin(3 * t + b);
    return Offset(r * cos(t), r * stretch * sin(t));
  }

  // The loop's length, to scale it to the distance.
  const steps = 2000;
  final along = [0.0];
  for (var i = 1; i <= steps; i++) {
    final step = shape(2 * pi * i / steps) - shape(2 * pi * (i - 1) / steps);
    along.add(along.last + step.distance);
  }
  final scale = meters / along.last;

  final points = <CountedPoint>[];
  var seconds = 0.0;
  var i = 0;
  for (var at = 0.0; at <= meters; at += 10) {
    while (i < steps && along[i] * scale < at) {
      i++;
    }
    final place = shape(2 * pi * i / steps) * scale;
    if (at > 0) {
      final wave = 22 * sin(at / 420 + a) + 12 * sin(at / 1100 + b);
      seconds += (pace + wave - 14 * at / meters) / 100;
    }
    final elapsed = Duration(milliseconds: (seconds * 1000).round());
    points.add(
      CountedPoint(
        point: TrackPoint(
          latitude: place.dy * metre,
          longitude: place.dx * metre,
          time: start.add(elapsed),
          accuracy: 5,
          altitude:
              40 +
              11 * sin(6 * pi * i / steps + a) +
              6 * sin(14 * pi * i / steps + b),
        ),
        segment: 0,
        elapsed: elapsed,
        distanceMeters: at,
      ),
    );
  }
  return points;
}

/// About three months of running, slowly getting faster.
void addSampleRuns(FakeApp app) {
  final random = Random(7);
  final today = DateTime.utc(2026, 6, 28);
  app.clock.now = today.add(const Duration(hours: 9));
  for (var day = 88; day >= 0; day--) {
    final date = today.subtract(Duration(days: day));
    // Rests on Mondays and Fridays, and one week off.
    if (date.weekday == DateTime.monday || date.weekday == DateTime.friday) {
      continue;
    }
    if (day > 58 && day < 65) continue;
    final sunday = date.weekday == DateTime.sunday;
    final meters = day == 0
        ? 10240.0
        : sunday
        ? 8000.0 + random.nextInt(400) * 10
        : 3000.0 + random.nextInt(350) * 10;
    final pace = 345 + day * 0.5 + random.nextInt(20) + (sunday ? 8 : 0);
    final start = date.add(Duration(hours: 6, minutes: random.nextInt(50)));
    final points = sampleRun(start, meters, pace, day);
    final id = app.store.add(
      start,
      meters: points.last.distanceMeters,
      elapsed: points.last.elapsed,
      weightKg: 70,
    );
    app.store.saved[id] = points;
  }
  app.store.settings['weight_kg'] = '70';
  app.store.settings['month_goal_km'] = '120';
  // Backed up, so that Home shows no reminder.
  app.store.settings['backup_last_at'] =
      '${app.clock.now.millisecondsSinceEpoch}';
  app.store.settings['backup_last_id'] = '${app.store.runs.length}';
}

Future<void> loadFonts() async {
  final root = Platform.environment['FLUTTER_ROOT']!;
  final fonts = '$root/bin/cache/artifacts/material_fonts';
  Future<void> load(String family, List<String> files) async {
    for (final file in files) {
      await ui.loadFontFromList(
        File(file).readAsBytesSync(),
        fontFamily: family,
      );
    }
  }

  await load('Roboto', [
    '$fonts/roboto-regular.ttf',
    '$fonts/roboto-medium.ttf',
    '$fonts/roboto-bold.ttf',
  ]);
  await load('Emoji', [
    for (final file in [
      'C:/Windows/Fonts/seguiemj.ttf',
      '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf',
      '/System/Library/Fonts/Apple Color Emoji.ttc',
    ])
      if (File(file).existsSync()) file,
  ]);
  await load('MaterialIcons', ['$fonts/materialicons-regular.otf']);
}

Future<void> snap(WidgetTester tester, Finder screen, String name) async {
  RenderRepaintBoundary? boundary;
  for (
    RenderObject? at = tester.renderObject(screen);
    at != null;
    at = at.parent
  ) {
    if (at is RenderRepaintBoundary) boundary = at;
  }
  await tester.runAsync(() async {
    final image = await boundary!.toImage(pixelRatio: pixelRatio);
    final data = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$folder/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    image.dispose();
  });
}

/// The app, with a font for emoji, which Android normally supplies.
class _SampleApp extends StatelessWidget {
  const _SampleApp();

  @override
  Widget build(BuildContext context) {
    final theme = buildAppTheme();
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      theme: theme.copyWith(
        textTheme: theme.textTheme.apply(fontFamilyFallback: ['Emoji']),
      ),
      home: const AppShell(),
    );
  }
}

void main() {
  testWidgets('screenshots', (tester) async {
    await tester.runAsync(loadFonts);
    Directory(folder).createSync(recursive: true);
    tester.view
      ..physicalSize = const Size(1080, 2280)
      ..devicePixelRatio = pixelRatio;
    addTearDown(tester.view.reset);
    debugDisableShadows = false;

    final app = FakeApp();
    addTearDown(app.files.remove);
    addSampleRuns(app);
    await app.pump(tester, app: const _SampleApp());
    await app.bestTimes.settled;
    await tester.pumpAndSettle();
    final shell = find.byType(Scaffold).first;
    await snap(tester, shell, 'home');

    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    await snap(tester, shell, 'progress');

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();
    final run = app.history.runs.first;
    tester
        .state<NavigatorState>(find.byType(Navigator).first)
        .push(MaterialPageRoute<void>(builder: (_) => RunDetailsScreen(run)));
    await tester.pumpAndSettle();
    final details = find.byType(RunDetailsScreen);
    await snap(tester, details, 'run');
    await tester.dragUntilVisible(
      find.byType(SplitsTable),
      find.byType(ListView).last,
      const Offset(0, -200),
    );
    await tester.drag(find.byType(ListView).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    await snap(tester, details, 'splits');

    await tester.runAsync(() async {
      final card = await drawShareCard(run, app.store.saved[run.id]!);
      File('$folder/share-card.png').writeAsBytesSync(card);
    });
    debugDisableShadows = true;
  });
}
