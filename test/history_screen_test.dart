import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:runtrack/history/saved_run.dart';

import 'fakes.dart';

void main() {
  late FakeApp app;

  setUp(() {
    app = FakeApp()..clock.now = DateTime.utc(2026, 12, 2, 12);
    app.store.add(DateTime.utc(2026, 11, 10, 6), meters: 5000);
    app.store.add(
      DateTime.utc(2026, 12, 1, 6),
      meters: 2500,
      status: SavedStatus.recovered,
    );
  });

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder tab(String label) => find.descendant(
    of: find.byType(NavigationBar),
    matching: find.text(label),
  );

  testWidgets('Home shows the all-time distance and the last run', (
    tester,
  ) async {
    await app.pump(tester);
    await tester.scrollUntilVisible(
      find.text('All-time distance'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('7.50 km'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Recovered'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Tue 1 Dec 2026'), findsOneWidget);
  });

  testWidgets('History lists runs, and deleting one updates the total', (
    tester,
  ) async {
    await app.pump(tester);
    await tap(tester, tab('History'));
    expect(find.text('7.50'), findsOneWidget);
    expect(find.text('2.50 km'), findsOneWidget);
    expect(find.text('5.00 km'), findsOneWidget);

    await tap(tester, find.text('5.00 km'));
    await tester.scrollUntilVisible(
      find.text('Delete'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Longest GPS gap: 2 s'), findsOneWidget);
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Cancel'));
    await tap(tester, find.text('Delete'));
    await tap(tester, find.text('Delete run'));

    expect(find.text('5.00 km'), findsNothing);
    expect(find.text('2.50'), findsOneWidget);
    expect(app.store.runs, hasLength(1));
  });

  testWidgets('Progress shows week, month and all-time distance', (
    tester,
  ) async {
    await app.pump(tester);
    await tap(tester, tab('Progress'));
    expect(find.text('2.50'), findsOneWidget); // month
    await tester.scrollUntilVisible(
      find.text('All time'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('2.50 km'), findsOneWidget); // week
    expect(find.text('7.50 km'), findsOneWidget);
  });

  testWidgets('small screen with large text does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    app.store.add(DateTime.utc(2026, 12, 2, 6), meters: 1234567);

    await app.pump(tester);
    expect(tester.takeException(), isNull, reason: 'Home');
    for (final label in ['Progress', 'History']) {
      await tap(tester, tab(label));
      expect(tester.takeException(), isNull, reason: label);
    }
    await tester.scrollUntilVisible(
      find.text('2.50 km'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('2.50 km'));
    await tester.pumpAndSettle();
    await tap(tester, find.text('2.50 km'));
    expect(find.textContaining('Started at'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Delete'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(tester.takeException(), isNull, reason: 'details');
  });
}
