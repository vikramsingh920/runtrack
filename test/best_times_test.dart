import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/best/best_times.dart';
import 'package:runtrack/tracking/run_tracker.dart';

import 'fakes.dart';

/// Saves a run at an even pace with a point every 10 m.
int addRun(FakeApp app, double meters, int secondsPerKm, {int day = 1}) {
  final start = DateTime.utc(2025, 12, day, 6);
  final points = [
    for (var at = 0.0; at <= meters; at += 10)
      CountedPoint(
        point: pointAt(start, north: at),
        segment: 0,
        elapsed: Duration(milliseconds: (at * secondsPerKm).round()),
        distanceMeters: at,
      ),
  ];
  final id = app.store.add(start, meters: meters, elapsed: points.last.elapsed);
  app.store.saved[id] = points;
  return id;
}

void main() {
  late FakeApp app;
  late BestTimes times;

  setUp(() => app = FakeApp());

  Future<void> load() async {
    await app.history.load();
    times = app.bestTimes;
    await times.settled;
  }

  Future<void> reload() async {
    await app.history.reload();
    await times.settled;
  }

  test('first times, then a new best, a tie, and a deletion', () async {
    final first = addRun(app, 5200, 360, day: 1);
    await load();
    expect(times.best(1000)!.time, const Duration(minutes: 6));
    expect(times.best(5000)!.time, const Duration(minutes: 30));
    expect(times.best(10000), isNull);

    final faster = addRun(app, 3000, 300, day: 2);
    final same = addRun(app, 1000, 300, day: 3);
    await reload();
    expect(times.best(1000)!.runId, faster); // the earlier of two equal runs
    expect(times.efforts(1000).map((e) => e.runId), [faster, same, first]);
    expect(times.best(5000)!.runId, first);

    await app.history.delete(faster);
    await times.settled;
    expect(times.best(1000)!.runId, same);
    expect(times.best(3000)!.runId, first);
  });

  test('works each run out once, even after a restart', () async {
    final long = addRun(app, 3500, 360);
    addRun(app, 800, 360, day: 2); // too short for any distance
    await load();
    expect(app.store.pointsRead, [long]);

    await reload();
    final restarted = BestTimes(app.history);
    await restarted.settled;
    expect(app.store.pointsRead, [long]);
    expect(restarted.best(3000)!.time, const Duration(minutes: 18));
    restarted.dispose();
  });

  test('a distance added later is worked out, and can be removed', () async {
    addRun(app, 2500, 360);
    await load();
    expect(times.isNew(1000), isFalse);
    expect(times.isNew(21100), isFalse);
    expect(times.isNew(2000), isTrue);

    await times.addDistance(2000);
    expect(times.distances.map((d) => d.meters).take(2), [1000, 2000]);
    expect(times.best(2000)!.time, const Duration(minutes: 12));
    await times.setTarget(2000, const Duration(minutes: 11));
    expect(times.distance(2000)!.custom, isTrue);
    expect(times.distance(2000)!.target, const Duration(minutes: 11));

    await times.removeDistance(2000);
    expect(times.distance(2000), isNull);
    expect(times.best(2000), isNull);
  });

  test('a target on a standard distance stays standard', () async {
    await load();
    await times.setTarget(5000, const Duration(minutes: 25));
    expect(times.distance(5000)!.custom, isFalse);
    await times.setTarget(5000, null);
    expect(times.distance(5000)!.target, isNull);
    expect(times.distances.length, 6);
  });

  test('one unreadable run does not hide the others', () async {
    final bad = addRun(app, 1500, 200);
    final good = addRun(app, 1500, 360, day: 2);
    app.store.unreadable.add(bad);
    await load();
    expect(times.efforts(1000).map((e) => e.runId), [good]);
    expect(times.failed, isFalse);
  });
}
