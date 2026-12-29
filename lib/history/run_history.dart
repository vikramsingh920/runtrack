import 'package:flutter/foundation.dart';

import 'calendar.dart';
import 'run_store.dart';
import 'saved_run.dart';
import 'streak.dart';

/// The saved runs that screens show. Listeners redraw after every change.
class RunHistory extends ChangeNotifier {
  RunHistory(this.store, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  final RunStore store;
  final DateTime Function() _clock;

  List<SavedRun> _runs = const [];
  List<SavedRun> get runs => _runs;

  /// True once the runs have been read.
  bool loaded = false;

  /// True if the runs could not be read.
  bool failed = false;

  bool _recovered = false;

  Future<void> load() async {
    try {
      // Only once: later, a run being recorded must not look interrupted.
      if (!_recovered) {
        await store.recover();
        _recovered = true;
      }
      await reload();
    } catch (error) {
      debugPrint('Could not read runs: $error');
      failed = true;
      notifyListeners();
    }
  }

  Future<void> reload() async {
    _runs = await store.list();
    failed = false;
    loaded = true;
    notifyListeners();
  }

  Future<void> delete(int id) async {
    await store.delete(id);
    await reload();
  }

  /// Redraws what depends on today's date, such as after midnight.
  void refresh() => notifyListeners();

  /// Now, on the runner's clock.
  DateTime get today => _clock().toLocal();

  Streak get streak => Streak.from(_runs, today);
  List<MonthTotal> get months => monthTotals(_runs, today);
  RunTotals get allTime => RunTotals.of(_runs);
  RunTotals get thisWeek => RunTotals.of(runsInWeek(_runs, today));
  RunTotals get thisMonth => RunTotals.of(runsInMonth(_runs, today));
}
