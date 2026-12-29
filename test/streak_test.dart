import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/history/streak.dart';

import 'fakes.dart';

void main() {
  late FakeRunStore store;

  setUp(() => store = FakeRunStore());

  /// Monday 7 December 2026, plus [day] days.
  DateTime date(int day) => DateTime.utc(2026, 12, 7 + day, 7);

  void runOn(Iterable<int> days, {double meters = 2000}) {
    for (final day in days) {
      store.add(date(day), meters: meters);
    }
  }

  Streak on(int day) => Streak.from(store.runs.values, date(day));

  test('no runs', () {
    final streak = on(2);
    expect((streak.current, streak.longest), (0, 0));
    expect(streak.restDaysLeft, 2);
    expect(streak.week, [
      DayState.noRun,
      DayState.noRun,
      DayState.today,
      ...List.filled(4, DayState.toCome),
    ]);
  });

  test('the first run starts a streak', () {
    runOn([0]);
    expect(on(0).current, 1);
    expect(on(0).doneToday, isTrue);
    expect(on(0).week.first, DayState.ran);
  });

  test('two missed days in a week keep it, a third ends it', () {
    runOn([0, 1, 3]);
    expect(on(5).current, 3); // missed Wednesday and Friday
    expect(on(5).restDaysLeft, 0);
    expect(on(6).current, 0); // and then Saturday
    expect(on(6).longest, 3);
  });

  test('the example week adds five', () {
    runOn([0, 1, 3, 5, 6]);
    expect(on(6).current, 5);
  });

  test('a new week brings new rest days', () {
    runOn([0, 1, 2, 3, 4]); // then rests Saturday, Sunday, Monday, Tuesday
    expect(on(8).current, 5);
    expect(on(8).restDaysLeft, 1);
    runOn([9]);
    expect(on(9).current, 6);
  });

  test('today is not missed until it is over', () {
    runOn([0, 1]);
    expect(on(4).current, 2); // Wednesday and Thursday missed; it is Friday
    expect(on(4).restDaysLeft, 0);
    expect(on(5).current, 0);
  });

  test('days before a streak starts are not missed', () {
    runOn([4]); // Friday
    expect(on(5).restDaysLeft, 2);
    expect(on(6).current, 1); // only Saturday missed
  });

  test('a new streak after a break starts again at one', () {
    runOn([0, 1, 2, 3, 6]); // Friday and Saturday missed, ran Sunday
    expect(on(6).current, 5);
    store = FakeRunStore();
    runOn([0, 4, 7]); // three missed days after Monday
    expect(on(4).current, 1);
    expect(on(7).current, 2);
    expect(on(7).longest, 2);
  });

  test('short runs on one day are added together', () {
    runOn([0, 0], meters: 500);
    expect(on(0).current, 1);
  });

  test('999 m does not count', () {
    runOn([0], meters: 999);
    expect(on(0).current, 0);
    expect(on(0).todayMeters, 999);
    expect(on(0).week.first, DayState.today);
  });

  test('the longest streak is kept after a break', () {
    runOn([0, 1, 2, 3, 4, 5, 6, 20, 21]);
    expect(on(21).current, 2);
    expect(on(21).longest, 7);
  });

  test('deleting a run corrects the streak', () {
    runOn([0, 1, 2]);
    store.runs.remove(store.runs.keys.first);
    expect(on(2).current, 2);
  });

  test('a streak carries over the end of the year', () {
    for (var day = 28; day <= 34; day++) {
      store.add(DateTime.utc(2026, 12, day, 7)); // to 3 January
    }
    final streak = Streak.from(store.runs.values, DateTime.utc(2027, 1, 3, 20));
    expect(streak.current, 7);
  });

  test('the date is the one where the run happened', () {
    // 23:30 on Monday in India is 18:00 UTC.
    store.add(
      DateTime.utc(2026, 12, 7, 18, 0),
      utcOffset: const Duration(hours: 5, minutes: 30),
    );
    // 00:30 on Tuesday there is still Monday in UTC.
    store.add(
      DateTime.utc(2026, 12, 7, 19, 0),
      utcOffset: const Duration(hours: 5, minutes: 30),
    );
    expect(on(1).current, 2);
  });

  test('runs dated in the future are ignored', () {
    runOn([0, 5]);
    expect(on(1).current, 1);
    expect(on(1).longest, 1);
    expect(on(1).week[5], DayState.toCome);
  });
}
