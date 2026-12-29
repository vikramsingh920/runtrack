import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/history/calendar.dart';
import 'package:runtrack/history/saved_run.dart';

import 'fakes.dart';

void main() {
  List<SavedRun> runs(List<DateTime> starts) {
    final store = FakeRunStore();
    for (final start in starts) {
      store.add(start, meters: 1500);
    }
    return store.runs.values.toList();
  }

  test('months and their lengths, over years and leap years', () {
    expect(addMonths(DateTime.utc(2027, 1), -1), DateTime.utc(2026, 12));
    expect(addMonths(DateTime.utc(2026, 12), 1), DateTime.utc(2027, 1));
    expect(daysIn(DateTime.utc(2028, 2)), 29);
    expect(daysIn(DateTime.utc(2027, 2)), 28);
    expect(daysIn(DateTime.utc(2026, 12)), 31);
  });

  test('the last 12 months, with empty ones', () {
    final months = monthTotals(
      runs([
        DateTime.utc(2026, 1, 31),
        DateTime.utc(2026, 2, 1),
        DateTime.utc(2027, 1, 5),
        DateTime.utc(2027, 1, 6),
      ]),
      DateTime(2027, 1, 20),
    );
    expect(months.length, 12);
    expect(months.first.month, DateTime.utc(2026, 2));
    expect(months.first.totals.count, 1);
    expect(months.last.totals.distanceMeters, 3000);
    expect(months[5].totals.count, 0);
  });

  test('distance per day leaves out future dates', () {
    final meters = metersByDay(
      runs([
        DateTime.utc(2027, 1, 5, 6),
        DateTime.utc(2027, 1, 5, 18),
        DateTime.utc(2027, 1, 9),
      ]),
      DateTime(2027, 1, 8),
    );
    expect(meters, {DateTime.utc(2027, 1, 5): 3000});
  });
}
