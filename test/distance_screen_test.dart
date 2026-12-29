import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:runtrack/widgets/effort_chart.dart';

import 'best_times_test.dart' show addRun;
import 'fakes.dart';

void main() {
  late FakeApp app;

  setUp(() => app = FakeApp());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> show(WidgetTester tester, Finder finder) async {
    await tester.scrollUntilVisible(
      finder,
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openProgress(WidgetTester tester) async {
    await app.pump(tester);
    await tap(
      tester,
      find.descendant(
        of: find.byType(NavigationBar),
        matching: find.text('Progress'),
      ),
    );
  }

  Future<void> open(WidgetTester tester, String name) async {
    await show(tester, find.text(name));
    await tap(tester, find.text(name));
  }

  Future<void> enterTarget(WidgetTester tester, String min, String sec) async {
    await tester.enterText(find.widgetWithText(TextField, 'Minutes'), min);
    await tester.enterText(find.widgetWithText(TextField, 'Seconds'), sec);
    await tap(tester, find.text('Save'));
  }

  testWidgets('with no runs there are no times', (tester) async {
    await openProgress(tester);
    await show(tester, find.text('5 km'));
    expect(find.text('Best --'), findsWidgets);
    await open(tester, '5 km');
    expect(find.text('No time yet. Run 5 km to get one.'), findsOneWidget);
    await show(tester, find.text('Set target'));
  });

  testWidgets('set, reach and remove a target', (tester) async {
    addRun(app, 1200, 360, day: 1);
    addRun(app, 1200, 300, day: 2);
    await openProgress(tester);
    await open(tester, '1 km');
    expect(find.text('5:00'), findsWidgets);

    await show(tester, find.text('Set target'));
    await tap(tester, find.text('Set target'));
    await enterTarget(tester, '4', '75');
    expect(find.text('Minutes and seconds go up to 59'), findsOneWidget);
    await enterTarget(tester, '1', '0');
    expect(find.text('That is faster than 2:00 /km'), findsOneWidget);
    await enterTarget(tester, '4', '30');
    expect(find.text('0:30 to go · needs 4:30 /km'), findsOneWidget);

    await tap(tester, find.text('Change target'));
    await enterTarget(tester, '5', '10');
    expect(find.text('Target reached'), findsOneWidget);
    await show(tester, find.byType(EffortChart));

    await tester.scrollUntilVisible(
      find.text('Remove target'),
      -100,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(tester, find.text('Remove target'));
    expect(find.text('No target set.'), findsOneWidget);
  });

  testWidgets('add a distance, then remove it', (tester) async {
    addRun(app, 2500, 360);
    await openProgress(tester);
    await show(tester, find.text('Add distance'));
    await tap(tester, find.text('Add distance'));
    for (final (text, error) in [
      ('0.2', 'Enter 0.4 to 100 km, with up to 2 decimals'),
      ('2.555', 'Enter 0.4 to 100 km, with up to 2 decimals'),
      ('5', 'That distance is already listed'),
    ]) {
      await tester.enterText(find.byType(TextField), text);
      await tap(tester, find.text('Add'));
      expect(find.text(error), findsOneWidget);
    }
    await tester.enterText(find.byType(TextField), '2,0');
    await tap(tester, find.text('Add'));

    await tester.scrollUntilVisible(
      find.text('2 km'),
      -100,
      scrollable: find.byType(Scrollable).last,
    );
    await tap(tester, find.text('2 km'));
    expect(find.text('12:00'), findsWidgets);
    await show(tester, find.text('Remove distance'));
    await tap(tester, find.text('Remove distance'));
    await tap(tester, find.widgetWithText(TextButton, 'Remove distance'));
    expect(find.text('2 km'), findsNothing);
    expect(app.store.runs, hasLength(1));
  });

  testWidgets('a best time opens its run, which lists it', (tester) async {
    addRun(app, 1200, 300);
    await openProgress(tester);
    await open(tester, '1 km');
    await tap(tester, find.text('5:00').first);
    expect(find.textContaining('Started at'), findsOneWidget);
    await show(tester, find.text('Best times in this run'));
    expect(find.text('5:00 · Your best'), findsOneWidget);
  });

  testWidgets('the finish screen announces a first and a new best', (
    tester,
  ) async {
    Future<void> runKm(double step) async {
      var north = 0.0;
      Future<void> gps() async {
        app.clock.advance(1);
        app.source.controller.add(pointAt(app.clock.now, north: north));
        north += step;
        await tester.pump();
      }

      await tap(tester, find.text('Start Run'));
      await gps();
      await tap(tester, find.text('Start'));
      while (north <= 1050) {
        await gps();
      }
      await tap(tester, find.text('Pause'));
      await tap(tester, find.text('Finish'));
      await tap(tester, find.text('Finish run'));
    }

    await app.pump(tester);
    await runKm(6);
    await show(tester, find.textContaining('First 1 km time: '));
    await tap(tester, find.text('Done'));
    await runKm(7);
    await show(tester, find.textContaining('New best 1 km: '));
    await tap(tester, find.text('Done'));
    await runKm(5);
    expect(find.textContaining('New best', skipOffstage: false), findsNothing);
  });

  testWidgets('small screen with large text does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    addRun(app, 10100, 360, day: 1);
    addRun(app, 10100, 390, day: 2);
    await openProgress(tester);
    await open(tester, '10 km');
    await show(tester, find.text('Set target'));
    await tap(tester, find.text('Set target'));
    expect(tester.takeException(), isNull, reason: 'dialog');
    await tap(tester, find.text('Cancel'));
    await show(tester, find.byType(EffortChart));
    expect(tester.takeException(), isNull);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await show(tester, find.text('Add distance'));
    expect(tester.takeException(), isNull);
  });
}
