import 'saved_run.dart';

/// The first day of the month, in UTC like [dateOf].
DateTime monthOf(DateTime date) => DateTime.utc(date.year, date.month);

/// [count] months after [month], or before it if negative.
DateTime addMonths(DateTime month, int count) =>
    DateTime.utc(month.year, month.month + count);

int daysIn(DateTime month) => DateTime.utc(month.year, month.month + 1, 0).day;

/// Distance run on each date up to [today], which leaves out runs dated in
/// the future by a wrong phone clock.
Map<DateTime, double> metersByDay(Iterable<SavedRun> runs, DateTime today) {
  final last = dateOf(today);
  final meters = <DateTime, double>{};
  for (final run in runs) {
    final day = dateOf(run.localStart);
    if (day.isAfter(last)) continue;
    meters[day] = (meters[day] ?? 0) + run.distanceMeters;
  }
  return meters;
}

typedef MonthTotal = ({DateTime month, RunTotals totals});

/// The last [count] months, oldest first, ending with the one [today] is in.
List<MonthTotal> monthTotals(
  Iterable<SavedRun> runs,
  DateTime today, {
  int count = 12,
}) => [
  for (var back = count - 1; back >= 0; back--)
    if (addMonths(monthOf(today), -back) case final month)
      (month: month, totals: RunTotals.of(runsInMonth(runs, month))),
];
