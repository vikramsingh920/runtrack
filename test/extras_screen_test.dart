import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/map/pace_key.dart';
import 'package:runtrack/share/share_card.dart';

import 'fakes.dart';
import 'finish_time_test.dart' show run;

/// The names of the parts a PNG file is made of.
List<String> pngParts(Uint8List png) {
  final data = ByteData.sublistView(png);
  final parts = <String>[];
  for (var at = 8; at < png.length; at += data.getUint32(at) + 12) {
    parts.add(ascii.decode(png.sublist(at + 4, at + 8)));
  }
  return parts;
}

void main() {
  late FakeApp app;

  setUp(() => app = FakeApp());

  int addRun(double meters, double Function(double) pace) {
    final points = run(meters, pace);
    final id = app.store.add(
      DateTime.utc(2026, 1, 1, 5),
      meters: meters,
      elapsed: points.last.elapsed,
    );
    app.store.saved[id] = points;
    return id;
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder tab(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );

  void smallPhone(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
  }

  Future<void> openRun(WidgetTester tester) async {
    await app.pump(tester);
    await tap(tester, tab('History'));
    await tap(tester, find.byIcon(Icons.chevron_right).first);
  }

  Future<void> gps(WidgetTester tester, double north, {double? speed}) async {
    app.clock.advance(1);
    app.source.controller.add(
      pointAt(app.clock.now, north: north, speed: speed),
    );
    await tester.pump();
    await tester.pump();
  }

  testWidgets('pace colours can be turned off on the full map', (tester) async {
    addRun(3000, (at) => at < 1500 ? 300 : 420);
    await openRun(tester);
    int lines() => tester
        .widget<PolylineLayer>(find.byType(PolylineLayer).last)
        .polylines
        .length;
    expect(find.byType(PaceKey), findsOneWidget);
    expect(lines(), greaterThan(2));
    await tester.tap(find.byType(FlutterMap));
    await tester.pumpAndSettle();
    expect(lines(), greaterThan(2));
    await tap(tester, find.byTooltip('Hide pace colours'));
    expect(lines(), 1);
    expect(find.byType(PaceKey), findsNothing);
  });

  testWidgets('the share card is shown and then shared', (tester) async {
    smallPhone(tester);
    addRun(3000, (_) => 300);
    await openRun(tester);
    expect(tester.takeException(), isNull);
    await tester.tap(find.byTooltip('Share'));
    await tester.pump();
    for (var i = 0; i < 100 && find.byType(Image).evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(FilledButton, 'Share'));
    expect(app.sharer.shared, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('cards have the right size and no hidden data', (tester) async {
    SavedRun saved(double meters, Duration elapsed) => SavedRun(
      id: 1,
      startedAt: DateTime.utc(2026, 9, 30, 5),
      utcOffset: Duration.zero,
      elapsed: elapsed,
      distanceMeters: meters,
      longestGap: Duration.zero,
      status: SavedStatus.finished,
    );
    await tester.runAsync(() async {
      for (final (meters, elapsed) in [
        (0.0, Duration.zero),
        (10.0, const Duration(seconds: 3)),
        (42200.0, const Duration(hours: 123, minutes: 59)),
      ]) {
        final png = await drawShareCard(
          saved(meters, elapsed),
          run(meters, (_) => 300),
        );
        final size = ByteData.sublistView(png);
        expect((size.getUint32(16), size.getUint32(20)), (1080, 1350));
        expect(
          pngParts(png).toSet().difference({
            'IHDR', 'IDAT', 'IEND', 'sRGB', 'sBIT', 'gAMA', 'cHRM', 'iCCP', //
          }),
          isEmpty,
        );
      }
    });
  });

  testWidgets('auto-pause is off at first, then shows on the run', (
    tester,
  ) async {
    await app.pump(tester);
    expect(app.settings.autoPause, isFalse);
    await tap(tester, tab('Settings'));
    await tap(tester, find.text('Auto-pause'));
    expect(app.settings.autoPause, isTrue);
    await tap(tester, tab('Home'));
    await tap(tester, find.text('Start Run'));
    await gps(tester, 0, speed: 0);
    await tap(tester, find.text('Start'));
    for (var i = 1; i <= 20; i++) {
      await gps(tester, i * 3, speed: 3);
    }
    for (var i = 0; i < 8; i++) {
      await gps(tester, 60, speed: 0.1);
    }
    expect(find.text('Auto-paused'), findsOneWidget);
    expect(app.service.shown.last.title, startsWith('Auto-paused'));
    for (var i = 1; i <= 4; i++) {
      await gps(tester, 60 + i * 3, speed: 3);
    }
    expect(find.text('Auto-paused'), findsNothing);
    expect(app.service.shown.last.title, startsWith('Running'));
  });

  testWidgets('the live finish time, with a target', (tester) async {
    smallPhone(tester);
    await app.store.saveDistance(
      1000,
      custom: false,
      target: const Duration(minutes: 5),
    );
    await app.pump(tester);
    await tap(tester, find.text('Start Run'));
    await gps(tester, 0);
    Future<void> show(Finder finder) => tester.scrollUntilVisible(
      finder,
      40,
      scrollable: find.byType(Scrollable).last,
    );
    await show(find.text('Finish time: choose a distance'));
    await tap(tester, find.text('Finish time: choose a distance'));
    expect(tester.takeException(), isNull, reason: 'dialog');
    await tap(tester, find.text('1 km'));
    expect(app.settings.liveMeters, 1000);
    expect(find.text('1 km finish time: after 0.5 km'), findsOneWidget);
    await tester.tap(find.text('Start'));
    await tester.pumpAndSettle();
    for (var i = 1; i <= 100; i++) {
      await gps(tester, i * 6);
    }
    expect(find.textContaining('1 km in about 2:4'), findsOneWidget);
    await show(find.textContaining('ahead of your target'));
    for (var i = 101; i <= 170; i++) {
      await gps(tester, i * 6);
    }
    expect(find.textContaining('1 km done in 2:4'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
