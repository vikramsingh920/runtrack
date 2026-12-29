import 'package:flutter_test/flutter_test.dart';
import 'package:runtrack/history/run_history.dart';
import 'package:runtrack/history/streak.dart';
import 'package:runtrack/home_widget/home_widget.dart';

import 'fakes.dart';

void main() {
  test('each day matches what Home would show then', () {
    // Ran Mon 28 Dec to Wed 30 Dec 2026, over a new week and a new year.
    final store = FakeRunStore();
    for (var day = 28; day <= 30; day++) {
      store.add(DateTime.utc(2026, 12, day, 6), meters: 4130);
    }
    final runs = store.runs.values.toList();
    final days = widgetTexts(runs, DateTime(2026, 12, 30, 23));
    expect(days, hasLength(14));
    expect(days.first, (
      date: '2026-12-30',
      streak: '🔥 3 days',
      today: 'Done for today',
      week: '12.39 km this week',
    ));
    expect(days[2].date, '2027-01-01');
    expect(days[1].today, 'You can rest today. 2 rest days left this week');
    expect(days[3].today, 'Run 1 km today to keep your streak');
    expect(days[4].streak, '🔥 0 days'); // the third missed day
    expect(days[5].week, '0.00 km this week');
    expect(days.last.today, 'Run 1 km to start a streak');
    for (final (i, day) in days.indexed) {
      final home = Streak.from(runs, DateTime(2026, 12, 30 + i, 8));
      expect(day.today, home.message);
      expect(day.streak, contains('${home.current}'));
    }
  });

  test('is sent after changes only, and never before runs are read', () async {
    final clock = FakeClock();
    final store = FakeRunStore()..add(DateTime.utc(2026, 1, 1, 5));
    final history = RunHistory(store, clock: () => clock.now);
    final sent = <String>[];
    var fail = false;
    final widget = HomeWidget(
      history,
      send: (json) async {
        if (fail) throw Exception('no widget');
        sent.add(json);
      },
    );
    history.refresh();
    expect(sent, isEmpty);
    await history.load();
    history.refresh();
    expect(sent, hasLength(1));
    fail = true;
    await history.delete(1);
    await pumpEventQueue();
    fail = false;
    history.refresh();
    expect(sent, hasLength(2));
    widget.dispose();
  });
}
