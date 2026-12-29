import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../format.dart';
import 'calendar.dart';
import 'saved_run.dart';

/// The streak rules.
abstract final class StreakRules {
  /// A day counts once its runs add up to this many metres.
  static const minMeters = 1000.0;

  /// Days that may be missed from Monday to Sunday without ending a streak.
  static const restDaysPerWeek = 2;
}

/// How one day of the current week went.
enum DayState { ran, noRun, today, toCome }

/// The running streak, worked out from the saved runs.
@immutable
class Streak {
  const Streak._({
    required this.current,
    required this.longest,
    required this.restDaysLeft,
    required this.todayMeters,
    required this.week,
  });

  factory Streak.from(Iterable<SavedRun> runs, DateTime today) {
    final now = dateOf(today);
    final meters = metersByDay(runs, now);
    bool ran(DateTime day) => (meters[day] ?? 0) >= StreakRules.minMeters;

    var current = 0;
    var longest = 0;
    var missed = 0; // in the current week, while a streak is alive
    final runningDays = meters.keys.where(ran).toList()..sort();
    if (runningDays.isNotEmpty) {
      for (var day = runningDays.first; !day.isAfter(now); day = _next(day)) {
        if (day.weekday == DateTime.monday) missed = 0;
        if (ran(day)) {
          // Days before a streak's first run are not held against it.
          if (current == 0) missed = 0;
          current++;
          longest = math.max(longest, current);
        } else if (current > 0 && day != now) {
          // Today is not missed until it is over.
          if (++missed > StreakRules.restDaysPerWeek) current = 0;
        }
      }
    }

    final monday = mondayOf(now);
    return Streak._(
      current: current,
      longest: longest,
      restDaysLeft: current == 0
          ? StreakRules.restDaysPerWeek
          : StreakRules.restDaysPerWeek - missed,
      todayMeters: meters[now] ?? 0,
      week: [
        for (var i = 0; i < 7; i++)
          switch (monday.add(Duration(days: i))) {
            final day when ran(day) => DayState.ran,
            final day when day == now => DayState.today,
            final day when day.isAfter(now) => DayState.toCome,
            _ => DayState.noRun,
          },
      ],
    );
  }

  /// Running days in the streak that is still alive.
  final int current;
  final int longest;

  /// Days that may still be missed this week, counting today.
  final int restDaysLeft;
  final double todayMeters;

  /// Monday to Sunday of the current week.
  final List<DayState> week;

  /// Where the runner stands today, and what to do.
  String get message {
    if (doneToday) return 'Done for today';
    if (todayMeters > 0) {
      // Rounded up, so that it never says 0.00 km while short.
      final left = StreakRules.minMeters - todayMeters;
      return '${formatKm((left / 10).ceil() * 10)} km to go today';
    }
    if (current == 0) return 'Run 1 km to start a streak';
    final rest = restDaysLeft;
    if (rest == 0) return 'Run 1 km today to keep your streak';
    return 'You can rest today. $rest rest ${rest == 1 ? 'day' : 'days'} '
        'left this week';
  }

  bool get doneToday => todayMeters >= StreakRules.minMeters;

  // Dates are in UTC, where every day is 24 hours long.
  static DateTime _next(DateTime day) => day.add(const Duration(days: 1));
}
