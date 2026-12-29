import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../format.dart';
import '../history/run_history.dart';
import '../history/saved_run.dart';
import '../history/streak.dart';

/// What the Home screen widget shows on one day.
typedef WidgetDay = ({String date, String streak, String today, String week});

/// The widget cannot work out the streak itself, so it is told in advance
/// what to show if there are no more runs. By then nothing changes any more:
/// the streak has ended and the week is empty.
const widgetDays = 14;

List<WidgetDay> widgetTexts(List<SavedRun> runs, DateTime today) => [
  for (var i = 0; i < widgetDays; i++)
    if (DateTime(today.year, today.month, today.day + i) case final day)
      if (Streak.from(runs, day) case final streak)
        (
          date: dateOf(day).toIso8601String().substring(0, 10),
          streak: '🔥 ${formatDays(streak.current)}',
          today: streak.message,
          week:
              '${formatKm(RunTotals.of(runsInWeek(runs, day)).distanceMeters)} '
              'km this week',
        ),
];

/// Keeps the Home screen widget up to date with the saved runs.
class HomeWidget {
  HomeWidget(this.history, {Future<void> Function(String json)? send})
    : _send = send ?? _toAndroid {
    history.addListener(_update);
  }

  final RunHistory history;
  final Future<void> Function(String json) _send;
  String? _sent;

  static const _channel = MethodChannel('runtrack/widget');

  static Future<void> _toAndroid(String json) =>
      _channel.invokeMethod<void>('update', json);

  Future<void> _update() async {
    // Before the runs are read, the streak would look like zero.
    if (!history.loaded) return;
    final json = jsonEncode([
      for (final day in widgetTexts(history.runs, history.today))
        {
          'date': day.date,
          'streak': day.streak,
          'today': day.today,
          'week': day.week,
        },
    ]);
    if (json == _sent) return;
    _sent = json;
    try {
      await _send(json);
    } catch (error) {
      debugPrint('Could not update the widget: $error');
      _sent = null; // try again next time
    }
  }

  void dispose() => history.removeListener(_update);
}
