import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:runtrack/widgets/month_chart.dart';
import 'package:runtrack/widgets/streak_calendar.dart';

import 'fakes.dart';

void main() {
  late FakeApp app;

  setUp(() {
    app = FakeApp()..clock.now = DateTime(2027, 1, 23, 12);
  });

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

  Finder tab(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );

  void add(int year, int month, int day, double meters) =>
      app.store.add(DateTime.utc(year, month, day, 6), meters: meters);

  /// Real files take real time, so wait until the result shows.
  Future<void> tapAndWait(
    WidgetTester tester,
    String label,
    Finder result,
  ) async {
    await tester.runAsync(() => tester.tap(find.text(label)));
    for (var i = 0; i < 200 && result.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
  }

  testWidgets('the goal can be set, reached and removed', (tester) async {
    add(2027, 1, 5, 38200);
    await app.pump(tester);
    await tap(tester, tab('Settings'));
    await tap(tester, find.text('Monthly goal'));
    await tester.enterText(find.byType(TextField), '0');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a whole number from 1 to 2000'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '60');
    await tap(tester, find.text('Save'));
    expect(find.text('60 km'), findsOneWidget);

    await tap(tester, tab('Progress'));
    expect(
      find.text('38.20 of 60 km · 21.80 km to go · 9 days left'),
      findsOneWidget,
    );

    await app.settings.setMonthGoal(30);
    await tester.pumpAndSettle();
    expect(find.text('38.20 of 30 km · Goal reached'), findsOneWidget);

    await tap(tester, tab('Settings'));
    await tap(tester, find.text('Monthly goal'));
    await tap(tester, find.text('Remove goal'));
    expect(app.settings.monthGoalKm, isNull);
    await tap(tester, tab('Progress'));
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('tapping a month bar shows its totals', (tester) async {
    add(2026, 12, 10, 5000);
    add(2027, 1, 5, 2000);
    await app.pump(tester);
    await tap(tester, tab('Progress'));
    await show(tester, find.byType(MonthChart));
    expect(find.text('Jan 2027: 2.00 km · 6:00 · 1 run'), findsOneWidget);
    await tap(tester, find.byKey(ValueKey(DateTime.utc(2026, 12))));
    expect(find.text('Dec 2026: 5.00 km · 6:00 · 1 run'), findsOneWidget);
  });

  testWidgets('the calendar shows each day and its runs', (tester) async {
    add(2026, 12, 10, 5000);
    add(2027, 1, 5, 2000);
    add(2027, 1, 6, 400);
    await app.pump(tester);
    await tap(tester, tab('Progress'));
    await show(tester, find.byType(StreakCalendar));

    Finder day(int year, int month, int d) =>
        find.byKey(ValueKey(DateTime.utc(year, month, d)));
    Finder icon(Finder cell, IconData icon) =>
        find.descendant(of: cell, matching: find.byIcon(icon));
    await show(tester, day(2027, 1, 31));
    expect(icon(day(2027, 1, 5), Icons.check_circle), findsOneWidget);
    expect(icon(day(2027, 1, 6), Icons.contrast), findsOneWidget);
    expect(icon(day(2027, 1, 7), Icons.circle_outlined), findsOneWidget);

    await tap(tester, day(2027, 1, 7));
    await show(tester, find.text('Thu 7 Jan 2027: no run'));
    await show(tester, day(2027, 1, 5));
    await tap(tester, day(2027, 1, 5));
    await show(tester, find.text('2.00 km').first);

    IconButton arrow(String tooltip) => tester.widget<IconButton>(
      find.ancestor(
        of: find.byTooltip(tooltip),
        matching: find.byType(IconButton),
      ),
    );
    await tester.scrollUntilVisible(
      find.byTooltip('Previous month'),
      -100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(arrow('Next month').onPressed, isNull);
    await tap(tester, find.byTooltip('Previous month'));
    expect(find.text('Dec 2026'), findsWidgets);
    expect(arrow('Previous month').onPressed, isNull); // no older runs
    await show(tester, day(2026, 12, 10));
    expect(icon(day(2026, 12, 10), Icons.check_circle), findsOneWidget);
  });

  testWidgets('every month shape lays out', (tester) async {
    // 2027 has months starting on every weekday.
    for (var month = 1; month <= 12; month++) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: StreakCalendar(
                runs: const [],
                today: DateTime(2027, month, 15),
              ),
            ),
          ),
        ),
      );
      final days = DateTime(2027, month + 1, 0).day;
      expect(find.byIcon(Icons.circle_outlined), findsNWidgets(days));
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('back up from the Home reminder, then restore', (tester) async {
    addTearDown(app.files.remove);
    add(2027, 1, 1, 2000);
    await app.pump(tester);
    expect(find.text('1 run is not backed up'), findsOneWidget);
    await tap(tester, find.text('Later'));
    expect(find.text('1 run is not backed up'), findsNothing);

    await tap(tester, tab('Settings'));
    expect(find.textContaining('Never backed up'), findsOneWidget);
    await tapAndWait(tester, 'Back up now', find.text('Backed up 1 run.'));
    expect(find.text('Backed up 1 run.'), findsOneWidget);
    expect(find.textContaining('no new runs since'), findsOneWidget);
    // Let the message go away.
    await tester.pump(const Duration(seconds: 10));
    await tester.pumpAndSettle();

    await app.history.delete(app.history.runs.first.id);
    await tester.pumpAndSettle();
    app.files.picked = File(app.files.kept!.path);
    final question = find.textContaining('1 is not on this phone');
    await tapAndWait(tester, 'Restore a backup', question);
    expect(question, findsOneWidget);
    await tapAndWait(tester, 'Add 1 run', find.text('Added 1 run.'));
    expect(find.text('Added 1 run.'), findsOneWidget);
    expect(app.history.runs, hasLength(1));
  });

  testWidgets('small screen with large text does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    add(2027, 1, 1, 1234567);
    await app.settings.setMonthGoal(2000);
    await app.pump(tester);
    expect(tester.takeException(), isNull, reason: 'Home');
    await tap(tester, tab('Progress'));
    await show(tester, find.byType(MonthChart));
    await show(tester, find.byKey(ValueKey(DateTime.utc(2027, 1, 31))));
    expect(tester.takeException(), isNull, reason: 'Progress');
    await tap(tester, tab('Settings'));
    await show(tester, find.text('Restore a backup'));
    await tester.scrollUntilVisible(
      find.text('Monthly goal'),
      -100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Monthly goal'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('Monthly goal'));
    expect(tester.takeException(), isNull, reason: 'Goal');
  });
}
