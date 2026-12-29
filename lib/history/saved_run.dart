import 'package:flutter/foundation.dart';

import '../tracking/run_tracker.dart';

/// [recording] is a run still in progress. [recovered] is one that was
/// interrupted, such as by the app being swiped away.
enum SavedStatus { recording, finished, recovered }

/// One run as stored on the phone.
@immutable
class SavedRun {
  const SavedRun({
    required this.id,
    required this.startedAt,
    required this.utcOffset,
    required this.elapsed,
    required this.distanceMeters,
    required this.longestGap,
    required this.status,
    this.weightKg,
  });

  final int id;

  /// In UTC.
  final DateTime startedAt;

  /// The time zone the run happened in.
  final Duration utcOffset;

  final Duration elapsed;
  final double distanceMeters;
  final Duration longestGap;
  final SavedStatus status;

  /// The runner's weight at the time, if it was set.
  final double? weightKg;

  /// Date and time on the runner's clock when the run started.
  DateTime get localStart => startedAt.add(utcOffset);

  double? get averagePace => paceFor(elapsed, distanceMeters);
}

/// Distance, time and number of runs added together.
@immutable
class RunTotals {
  const RunTotals({
    this.distanceMeters = 0,
    this.elapsed = Duration.zero,
    this.count = 0,
  });

  factory RunTotals.of(Iterable<SavedRun> runs) => runs.fold(
    const RunTotals(),
    (total, run) => RunTotals(
      distanceMeters: total.distanceMeters + run.distanceMeters,
      elapsed: total.elapsed + run.elapsed,
      count: total.count + 1,
    ),
  );

  final double distanceMeters;
  final Duration elapsed;
  final int count;
}

/// The date alone, in UTC, so that daylight saving cannot shift it.
DateTime dateOf(DateTime time) => DateTime.utc(time.year, time.month, time.day);

/// Weeks start on Monday.
DateTime mondayOf(DateTime date) =>
    dateOf(date).subtract(Duration(days: date.weekday - 1));

/// Runs from the week containing [today].
Iterable<SavedRun> runsInWeek(Iterable<SavedRun> runs, DateTime today) {
  final monday = mondayOf(today);
  final nextMonday = monday.add(const Duration(days: 7));
  return runs.where((run) {
    final date = dateOf(run.localStart);
    return !date.isBefore(monday) && date.isBefore(nextMonday);
  });
}

Iterable<SavedRun> runsInMonth(Iterable<SavedRun> runs, DateTime today) =>
    runs.where(
      (run) =>
          run.localStart.year == today.year &&
          run.localStart.month == today.month,
    );

/// The points a run is made of; see [RunTracker.counted].
typedef RunPoints = List<CountedPoint>;
