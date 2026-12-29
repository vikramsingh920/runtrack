import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/history/run_history.dart';

import 'fakes.dart';

void main() {
  late FakeRunStore store;

  setUp(() => store = FakeRunStore());

  Future<RunHistory> load(DateTime today) async {
    final history = RunHistory(store, clock: () => today);
    await history.load();
    return history;
  }

  // Local times, so these hold in any time zone.
  void runOn(DateTime local, double meters) =>
      store.add(local.toUtc(), meters: meters, utcOffset: local.timeZoneOffset);

  test('totals for all time, this week and this month', () async {
    runOn(DateTime(2026, 11, 30, 7), 1); // Monday of the week, last month
    runOn(DateTime(2026, 11, 29, 23), 10); // Sunday before it
    runOn(DateTime(2026, 12, 6, 23), 100); // Sunday, end of the week
    runOn(DateTime(2026, 12, 7, 0, 30), 1000); // next Monday
    final history = await load(DateTime(2026, 12, 2, 12));

    expect(history.allTime.distanceMeters, 1111);
    expect(history.allTime.count, 4);
    expect(history.allTime.elapsed, const Duration(minutes: 24));
    expect(history.thisWeek.distanceMeters, 101);
    expect(history.thisMonth.distanceMeters, 1100);
  });

  test('deleting a run lowers the totals', () async {
    runOn(DateTime(2026, 12, 1), 3000);
    runOn(DateTime(2026, 12, 2), 2000);
    final history = await load(DateTime(2026, 12, 2));
    await history.delete(history.runs.first.id);
    expect(history.allTime.distanceMeters, 3000);
  });

  test('an unreadable store is reported', () async {
    final history = RunHistory(_BrokenStore());
    await history.load();
    expect(history.failed, isTrue);
    expect(history.runs, isEmpty);
  });
}

class _BrokenStore extends FakeRunStore {
  @override
  Future<void> recover() async => throw Exception('broken');
}
