import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:runtrack/screens/full_map_screen.dart';
import 'package:runtrack/widgets/run_tile.dart';

import 'fakes.dart';
import 'route_lines_test.dart' show counted;

void main() {
  late FakeApp app;

  setUp(() => app = FakeApp());

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  MapController controller(WidgetTester tester) =>
      tester.widget<FlutterMap>(find.byType(FlutterMap)).mapController!;

  List<Polyline> lines(WidgetTester tester) => tester
      .widget<PolylineLayer>(find.byType(PolylineLayer))
      .polylines
      .cast<Polyline>();

  Future<void> gps(WidgetTester tester, double north) async {
    app.clock.advance(1);
    app.source.controller.add(pointAt(app.clock.now, north: north));
    await tester.pump();
    await tester.pumpAndSettle();
  }

  Future<void> openRun(WidgetTester tester) async {
    await app.pump(tester);
    await tap(tester, find.text('Start Run'));
  }

  testWidgets('no map until the GPS finds a position', (tester) async {
    await openRun(tester);
    expect(find.text('Waiting for GPS…'), findsOneWidget);
    expect(find.byType(FlutterMap), findsNothing);

    await gps(tester, 0);
    expect(find.byType(FlutterMap), findsOneWidget);
    expect(find.text('© OpenStreetMap contributors'), findsOneWidget);
  });

  testWidgets('follows the runner until dragged, then can re-centre', (
    tester,
  ) async {
    await openRun(tester);
    await gps(tester, 0);
    await tap(tester, find.text('Start'));
    for (var i = 1; i <= 20; i++) {
      await gps(tester, i * 3.0);
    }
    expect(
      controller(tester).camera.center.latitude,
      closeTo(60 * metre, 1e-7),
    );
    expect(lines(tester), hasLength(1));

    await tester.drag(find.byType(FlutterMap), const Offset(80, 0));
    await tester.pumpAndSettle();
    final dragged = controller(tester).camera.center;
    await gps(tester, 63);
    expect(controller(tester).camera.center, dragged);

    await tap(tester, find.byTooltip('Re-centre'));
    expect(
      controller(tester).camera.center.latitude,
      closeTo(63 * metre, 1e-7),
    );
    expect(find.byTooltip('Re-centre'), findsNothing);
  });

  testWidgets('a pause splits the route, and finishing fits all of it', (
    tester,
  ) async {
    await openRun(tester);
    await gps(tester, 0);
    await tap(tester, find.text('Start'));
    for (var i = 1; i <= 10; i++) {
      await gps(tester, i * 3.0);
    }
    await tap(tester, find.text('Pause'));
    for (var i = 11; i <= 30; i++) {
      await gps(tester, i * 3.0);
    }
    await tap(tester, find.text('Resume'));
    for (var i = 31; i <= 40; i++) {
      await gps(tester, i * 3.0);
    }
    expect(lines(tester), hasLength(2));

    await tap(tester, find.text('Pause'));
    await tap(tester, find.text('Finish'));
    await tap(tester, find.text('Finish run'));
    final bounds = controller(tester).camera.visibleBounds;
    expect(bounds.contains(const LatLng(0, 0)), isTrue);
    expect(bounds.contains(LatLng(120 * metre, 0)), isTrue);
    await tap(tester, find.byType(FlutterMap));
    expect(find.byType(FullMapScreen), findsOneWidget);
  });

  group('run details', () {
    Future<void> openDetails(WidgetTester tester) async {
      await app.pump(tester);
      await tester.scrollUntilVisible(
        find.byType(RunTile),
        100,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.byType(RunTile));
      await tester.pumpAndSettle();
      await tap(tester, find.byType(RunTile));
    }

    testWidgets('shows the saved route, full screen when tapped', (
      tester,
    ) async {
      final id = app.store.add(DateTime.utc(2026));
      app.store.saved[id] = [counted(0, 0), counted(500, 0), counted(1000, 0)];
      await openDetails(tester);
      expect(lines(tester).single.points, hasLength(3));

      await tap(tester, find.byType(FlutterMap));
      expect(find.byType(FullMapScreen), findsOneWidget);
    });

    testWidgets('a run with one point still shows a map', (tester) async {
      final id = app.store.add(DateTime.utc(2026));
      // The same place twice cannot be fitted, only centred.
      app.store.saved[id] = [counted(0, 0), counted(0, 0)];
      await openDetails(tester);
      expect(find.byType(FlutterMap), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a run without points says so', (tester) async {
      app.store.add(DateTime.utc(2026));
      await openDetails(tester);
      expect(find.text('No route to show'), findsOneWidget);
    });

    testWidgets('a route that cannot be loaded says so', (tester) async {
      app.store.add(DateTime.utc(2026));
      app.store.pointsFail = true;
      await openDetails(tester);
      expect(find.text('Could not load the route.'), findsOneWidget);
    });
  });
}
