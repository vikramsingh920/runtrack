import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import 'fakes.dart';

Finder tab(String label) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(label));

void main() {
  testWidgets('opens on Home', (tester) async {
    await FakeApp().pump(tester);
    expect(find.text('Start Run'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('No runs yet'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('No runs yet'), findsOneWidget);
  });

  testWidgets('every tab opens its screen', (tester) async {
    await FakeApp().pump(tester);
    const expected = {
      'History': 'Saved runs will be listed here.',
      'Progress': 'This month',
      'Settings': 'Version 1.0.4\nMade with ❤️ by Vikram',
      'Home': 'Start Run',
    };
    for (final entry in expected.entries) {
      await tester.tap(tab(entry.key));
      await tester.pumpAndSettle();
      expect(find.text(entry.value), findsOneWidget, reason: entry.key);
    }
  });

  testWidgets('Start Run opens the run screen and back returns', (
    tester,
  ) async {
    await FakeApp().pump(tester);
    await tester.tap(find.text('Start Run'));
    await tester.pumpAndSettle();
    expect(find.text('current pace /km'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Start Run'), findsOneWidget);
  });

  testWidgets('back on another tab returns to Home', (tester) async {
    await FakeApp().pump(tester);
    await tester.tap(tab('Settings'));
    await tester.pumpAndSettle();

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Start Run'), findsOneWidget);
  });

  testWidgets('small screen with large text does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    await FakeApp().pump(tester);
    for (final label in ['History', 'Progress', 'Settings', 'Home']) {
      await tester.tap(tab(label));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull, reason: label);
    }
    await tester.scrollUntilVisible(
      find.text('Start Run'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Start Run'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start Run'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull, reason: 'run screen');
  });
}
