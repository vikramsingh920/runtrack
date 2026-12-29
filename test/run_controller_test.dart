import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/history/run_history.dart';
import 'package:runtrack/history/saved_run.dart';
import 'package:runtrack/settings/app_settings.dart';
import 'package:runtrack/tracking/run_controller.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';

void main() {
  late FakeClock clock;
  late FakeLocationSource source;
  late FakeRunService service;
  late RunController run;
  late FakeRunStore store;
  late RunHistory history;

  setUp(() {
    clock = FakeClock();
    source = FakeLocationSource();
    service = FakeRunService();
    store = FakeRunStore();
    history = RunHistory(store, clock: () => clock.now);
  });

  Future<void> wait(WidgetTester tester, int seconds) async {
    for (var i = 0; i < seconds; i++) {
      clock.advance(1);
      await tester.pump(const Duration(seconds: 1));
    }
  }

  Future<void> startRun(WidgetTester tester) async {
    run = RunController(
      source: source,
      service: service,
      history: history,
      clock: () => clock.now,
    );
    addTearDown(run.dispose);
    await run.prepare();
    source.controller.add(pointAt(clock.now));
    await tester.pump();
    await run.start();
    await tester.pump();
  }

  Future<void> move(WidgetTester tester, int seconds, {int from = 0}) async {
    for (var i = from + 1; i <= from + seconds; i++) {
      await wait(tester, 1);
      source.controller.add(pointAt(clock.now, north: i * 3.0));
      await tester.pump();
    }
  }

  testWidgets('a run keeps the weight set when it started', (tester) async {
    store.settings['weight_kg'] = '70';
    final settings = AppSettings(store);
    await settings.load();
    run = RunController(
      source: source,
      service: service,
      history: history,
      settings: settings,
      clock: () => clock.now,
    );
    addTearDown(run.dispose);
    await run.prepare();
    source.controller.add(pointAt(clock.now));
    await tester.pump();
    await run.start();
    await settings.setWeight(80);
    await move(tester, 20);
    run.pause();
    run.finish();
    await tester.pump();
    expect(history.runs.single.weightKg, 70);
  });

  testWidgets('the service starts with the run and stops on finish', (
    tester,
  ) async {
    await startRun(tester);
    expect(service.calls.first, 'start');
    run.pause();
    expect(service.calls, isNot(contains('stop')));
    run.finish();
    await tester.pump();
    expect(service.calls.last, 'stop');
  });

  testWidgets('leaving before Start never touches the service', (tester) async {
    run = RunController(source: source, service: service, history: history);
    await run.prepare();
    run.dispose();
    await tester.pump();
    expect(service.calls, isEmpty);
  });

  testWidgets('the notification button pauses and resumes', (tester) async {
    await startRun(tester);
    service.onToggle!();
    await tester.pump();
    expect(run.tracker.state, RunState.paused);
    expect(service.shown.last.title, startsWith('Paused'));

    service.onToggle!();
    await tester.pump();
    expect(run.tracker.state, RunState.running);
    expect(service.shown.last.title, startsWith('Running'));
  });

  testWidgets('finish works if the notification resumed meanwhile', (
    tester,
  ) async {
    await startRun(tester);
    run.pause();
    service.onToggle!();
    run.finish();
    expect(run.tracker.state, RunState.finished);
  });

  testWidgets('distance is sent at most every 5 seconds', (tester) async {
    await startRun(tester);
    final before = service.shown.length;
    await move(tester, 20);
    expect(service.shown.length - before, inInclusiveRange(3, 4));
    expect(service.shown.last.title, matches(r'Running · 0\.0\d km'));
  });

  testWidgets('nothing is sent while nothing changes', (tester) async {
    await startRun(tester);
    run.pause();
    await tester.pump();
    final before = service.shown.length;
    await wait(tester, 30);
    expect(service.shown.length, before);
  });

  testWidgets('a service that cannot start is reported', (tester) async {
    service.startWorks = false;
    await startRun(tester);
    expect(run.serviceFailed, isTrue);
    expect(run.tracker.state, RunState.running);
  });

  testWidgets('a later service failure is reported', (tester) async {
    await startRun(tester);
    service.onFailed!();
    expect(run.serviceFailed, isTrue);
  });

  testWidgets('a run is saved as it goes and listed when finished', (
    tester,
  ) async {
    await startRun(tester);
    await move(tester, 25);
    expect(store.saves, greaterThanOrEqualTo(3));
    expect(store.runs.values.single.status, SavedStatus.recording);
    expect(history.runs, isEmpty);

    run.pause();
    run.finish();
    await tester.pump();
    expect(run.saveStatus, SaveStatus.saved);
    final saved = history.runs.single;
    expect(saved.status, SavedStatus.finished);
    expect(saved.distanceMeters, run.tracker.distanceMeters);
    expect(saved.elapsed, const Duration(seconds: 25));
    // Each point once, ending at the total distance.
    final points = await store.points(saved.id);
    expect(points, hasLength(run.tracker.counted.length));
    expect(points.last.distanceMeters, saved.distanceMeters);
  });

  testWidgets('a discarded run is deleted', (tester) async {
    await startRun(tester);
    await move(tester, 25);
    run.discard();
    await tester.pump();
    await move(tester, 15, from: 25);
    expect(store.runs, isEmpty);
  });

  testWidgets('a run with no distance is not saved', (tester) async {
    await startRun(tester);
    run.pause();
    run.finish();
    await tester.pump();
    expect(run.saveStatus, SaveStatus.nothing);
    expect(store.runs, isEmpty);
  });

  testWidgets('a failed save can be tried again without losing points', (
    tester,
  ) async {
    await startRun(tester);
    store.full = true;
    await move(tester, 25);
    expect(run.saveFailed, isTrue);
    run.pause();
    run.finish();
    await tester.pump();
    expect(run.saveStatus, SaveStatus.failed);

    store.full = false;
    run.retrySave();
    await tester.pump();
    expect(run.saveStatus, SaveStatus.saved);
    expect(run.saveFailed, isFalse);
    final saved = history.runs.single;
    expect(await store.points(saved.id), hasLength(run.tracker.counted.length));
  });

  testWidgets('refused notifications are reported', (tester) async {
    service.notificationsAllowed = false;
    await startRun(tester);
    expect(run.notificationsOff, isTrue);
  });
}
