import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:runtrack/screens/run_details_screen.dart';
import 'package:runtrack/tracking/run_tracker.dart';
import 'package:runtrack/tracking/track_point.dart';
import 'package:runtrack/widgets/elevation_chart.dart';
import 'package:runtrack/widgets/splits_table.dart';

import 'fakes.dart';

/// Saves a run with a point every 10 m, a little faster in the second km.
int addRun(FakeApp app, double meters, {double? weightKg}) {
  final start = DateTime.utc(2026, 1, 1, 6);
  var time = 0.0;
  final points = <CountedPoint>[];
  for (var at = 0.0; at <= meters; at += 10) {
    if (at > 0) time += at <= 1000 || at > 2000 ? 3.6 : 3.3;
    final elapsed = Duration(milliseconds: (time * 1000).round());
    points.add(
      CountedPoint(
        point: TrackPoint(
          latitude: at * metre,
          longitude: 0,
          time: start.add(elapsed),
          accuracy: 5,
          altitude: 100 + at / 100,
        ),
        segment: 0,
        elapsed: elapsed,
        distanceMeters: at,
      ),
    );
  }
  final id = app.store.add(
    start,
    meters: meters,
    elapsed: points.last.elapsed,
    weightKg: weightKg,
  );
  app.store.saved[id] = points;
  return id;
}

void main() {
  Future<void> open(WidgetTester tester, FakeApp app) async {
    await app.pump(tester);
    final context = tester.element(find.byType(NavigationBar));
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => RunDetailsScreen(app.history.runs.first),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  testWidgets('shows splits, climb and graph, and asks for a weight', (
    tester,
  ) async {
    final app = FakeApp();
    addRun(app, 3400);
    await open(tester, app);

    await show(tester, find.text('Add your weight'));
    expect(find.textContaining(RegExp(r'about \d+ m')), findsOneWidget);
    await tester.tap(find.text('Add your weight'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), '12');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter 30 to 250 kg'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '70,5');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.settings.weightKg, 70.5);
    expect(find.textContaining(RegExp(r'about \d+ kcal')), findsOneWidget);

    await show(tester, find.byType(SplitsTable));
    expect(find.text('Km 1 · Slowest'), findsOneWidget);
    expect(find.text('Km 2 · Fastest'), findsOneWidget);
    expect(find.text('Last 0.40 km'), findsOneWidget);
    await show(tester, find.byType(ElevationChart));
  });

  testWidgets('uses the weight saved with the run', (tester) async {
    final app = FakeApp();
    app.store.settings['weight_kg'] = '90';
    addRun(app, 1000, weightKg: 70);
    await open(tester, app);
    await show(tester, find.text('about 70 kcal'));
  });

  testWidgets('a run too short for a graph', (tester) async {
    final app = FakeApp();
    addRun(app, 300);
    await open(tester, app);
    await show(tester, find.byType(SplitsTable));
    expect(find.text('--'), findsOneWidget); // climb
    expect(find.byType(ElevationChart), findsNothing);
  });

  testWidgets('still works when the points cannot be read', (tester) async {
    final app = FakeApp();
    addRun(app, 2000);
    app.store.pointsFail = true;
    await open(tester, app);
    expect(tester.takeException(), isNull);
    expect(find.byType(SplitsTable), findsNothing);
    await show(tester, find.text('Delete'));
  });

  testWidgets('a marathon fits a small phone with large text', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    final app = FakeApp();
    addRun(app, 42200);
    await open(tester, app);
    await show(tester, find.text('Add your weight'));
    await tester.tap(find.text('Add your weight'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await show(tester, find.byType(ElevationChart));
    await show(tester, find.text('Delete'));
    expect(tester.takeException(), isNull);
  });
}
