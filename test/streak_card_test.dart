import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

void main() {
  late FakeApp app;

  /// Monday 7 December 2026, plus [day] days.
  DateTime date(int day) => DateTime.utc(2026, 12, 7 + day, 12);

  setUp(() => app = FakeApp()..clock.now = date(3));

  void runOn(Iterable<int> days, {double meters = 2000}) {
    for (final day in days) {
      app.store.add(date(day), meters: meters);
    }
  }

  Future<void> shows(WidgetTester tester, String count, String message) async {
    await app.pump(tester);
    expect(find.text(count), findsOneWidget);
    expect(find.text(message), findsOneWidget);
  }

  testWidgets('no streak yet', (tester) async {
    await shows(tester, '🔥 0 days', 'Run 1 km to start a streak');
  });

  testWidgets('done today', (tester) async {
    runOn([3]);
    await shows(tester, '🔥 1 day', 'Done for today');
  });

  testWidgets('partly done today', (tester) async {
    runOn([3], meters: 400);
    await shows(tester, '🔥 0 days', '0.60 km to go today');
  });

  testWidgets('can rest today', (tester) async {
    runOn([0, 2]);
    await shows(
      tester,
      '🔥 2 days',
      'You can rest today. 1 rest day left this week',
    );
  });

  testWidgets('must run today', (tester) async {
    runOn([0]);
    await shows(tester, '🔥 1 day', 'Run 1 km today to keep your streak');
  });

  testWidgets('each day is described for screen readers', (tester) async {
    final semantics = tester.ensureSemantics();
    runOn([0]);
    await app.pump(tester);
    for (final label in [
      'Monday: ran',
      'Tuesday: no run',
      'Thursday: today, not run yet',
      'Sunday: still to come',
    ]) {
      expect(find.bySemanticsLabel(label), findsOneWidget, reason: label);
    }
    semantics.dispose();
  });

  testWidgets('returning to the app after midnight updates it', (tester) async {
    runOn([3]);
    await shows(tester, '🔥 1 day', 'Done for today');
    app.clock.now = date(4);
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(
      find.text('You can rest today. 2 rest days left this week'),
      findsOneWidget,
    );
  });

  testWidgets('Progress shows current and longest streak', (tester) async {
    app.clock.now = date(15);
    runOn([0, 1, 2, 15]);
    await app.pump(tester);
    await tester.tap(find.text('Progress'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Longest'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('1 day'), findsOneWidget);
    expect(find.text('3 days'), findsOneWidget);
  });

  testWidgets('the finish screen shows the streak once today reaches 1 km', (
    tester,
  ) async {
    runOn([3], meters: 950);
    await app.pump(tester);
    Future<void> tap(String label) async {
      await tester.tap(find.text(label));
      await tester.pumpAndSettle();
    }

    Future<void> gps(int second) async {
      app.clock.advance(1);
      app.source.controller.add(pointAt(app.clock.now, north: second * 3.0));
      await tester.pump();
      await tester.pump();
    }

    await tap('Start Run');
    await gps(0);
    await tap('Start');
    for (var i = 1; i <= 30; i++) {
      await gps(i);
    }
    await tap('Pause');
    await tap('Finish');
    await tap('Finish run');
    await tester.scrollUntilVisible(
      find.text('🔥 1 day streak'),
      60,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('🔥 1 day streak'), findsOneWidget);
  });
}
