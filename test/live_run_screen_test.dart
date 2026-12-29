import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:runtrack/tracking/location_source.dart';

import 'fakes.dart';

void main() {
  late FakeApp app;

  setUp(() => app = FakeApp());

  Future<void> openRun(WidgetTester tester) async {
    await app.pump(tester);
    await tester.tap(find.text('Start Run'));
    await tester.pumpAndSettle();
  }

  Future<void> gps(WidgetTester tester, double north) async {
    app.clock.advance(1);
    app.source.controller.add(pointAt(app.clock.now, north: north));
    await tester.pump();
    await tester.pump();
  }

  Future<void> tap(WidgetTester tester, String label) async {
    await tester.tap(find.text(label));
    await tester.pumpAndSettle();
  }

  bool startEnabled(WidgetTester tester) =>
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, 'Start'))
          .onPressed !=
      null;

  testWidgets('start, pause, resume and finish', (tester) async {
    await openRun(tester);
    expect(find.textContaining('Finding GPS'), findsOneWidget);
    expect(startEnabled(tester), isFalse);

    await gps(tester, 0);
    expect(find.textContaining('GPS ready'), findsOneWidget);
    await tap(tester, 'Start');
    for (var i = 1; i <= 42; i++) {
      await gps(tester, i * 3.0);
    }
    expect(find.text('0:42'), findsOneWidget);
    expect(find.text('0.12'), findsOneWidget);

    await tap(tester, 'Pause');
    app.clock.advance(100);
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('0:42'), findsOneWidget);
    await tap(tester, 'Resume');
    await tap(tester, 'Pause');

    await tap(tester, 'Finish');
    await tap(tester, 'Cancel');
    expect(find.text('Resume'), findsOneWidget);
    await tap(tester, 'Finish');
    await tap(tester, 'Finish run');
    expect(find.text('Run finished'), findsOneWidget);
    expect(find.text('Saved to History'), findsOneWidget);
    expect(app.history.runs, hasLength(1));
    expect(app.service.calls.first, 'start');
    expect(app.service.calls.last, 'stop');
    expect(app.source.controller.hasListener, isFalse);
    await tester.scrollUntilVisible(
      find.text('Climb'),
      100,
      scrollable: find.byType(Scrollable).last,
    );
    expect(find.text('Add your weight'), findsOneWidget);

    await tap(tester, 'Done');
    expect(find.text('Start Run'), findsOneWidget);
  });

  testWidgets('leaving mid-run asks first', (tester) async {
    await openRun(tester);
    await gps(tester, 0);
    await tap(tester, 'Start');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tap(tester, 'Cancel');
    expect(find.text('Pause'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, 'Discard');
    expect(find.text('Start Run'), findsOneWidget);
    expect(app.source.controller.hasListener, isFalse);
    expect(app.service.calls.last, 'stop');
    expect(app.service.onToggle, isNull);
  });

  testWidgets('permission denied can be asked again', (tester) async {
    app.source.status = LocationStatus.denied;
    await openRun(tester);
    expect(startEnabled(tester), isFalse);

    app.source.status = LocationStatus.ready;
    await tap(tester, 'Allow location');
    expect(find.textContaining('Finding GPS'), findsOneWidget);
    expect(app.source.asked, [true, true]);
  });

  for (final (status, button) in [
    (LocationStatus.serviceOff, 'Turn on location'),
    (LocationStatus.deniedForever, 'Open settings'),
    (LocationStatus.approximate, 'Open settings'),
  ]) {
    testWidgets('$status offers "$button"', (tester) async {
      app.source.status = status;
      await openRun(tester);
      await tap(tester, button);
      expect(app.source.opened, [status]);
      expect(startEnabled(tester), isFalse);
    });
  }

  testWidgets('returning from settings checks again without asking', (
    tester,
  ) async {
    app.source.status = LocationStatus.serviceOff;
    await openRun(tester);
    app.source.status = LocationStatus.ready;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.textContaining('Finding GPS'), findsOneWidget);
    expect(app.source.asked, [true, false]);
  });

  testWidgets('GPS switched off mid-run is shown', (tester) async {
    await openRun(tester);
    await gps(tester, 0);
    await tap(tester, 'Start');
    app.source.controller.addError(Exception('location off'));
    await tester.pumpAndSettle();
    expect(find.text('Location is turned off.'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
  });

  testWidgets('small screen with large text does not overflow', (tester) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);

    app.source.status = LocationStatus.approximate;
    await app.pump(tester);
    await tester.scrollUntilVisible(
      find.text('Start Run'),
      100,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.ensureVisible(find.text('Start Run'));
    await tester.pumpAndSettle();
    await tap(tester, 'Start Run');
    expect(tester.takeException(), isNull, reason: 'problem message');

    app.source.status = LocationStatus.ready;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    await gps(tester, 0);
    for (final label in ['Start', 'Pause', 'Finish', 'Finish run']) {
      await tap(tester, label);
      expect(tester.takeException(), isNull, reason: label);
    }
  });

  testWidgets('battery card is shown only when restricted', (tester) async {
    app.service.restricted = true;
    await openRun(tester);
    await tap(tester, 'Allow background use');
    expect(app.service.backgroundRequests, 1);

    app.service.restricted = false;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
    expect(find.text('Allow background use'), findsNothing);
  });
}
