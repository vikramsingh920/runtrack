import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../history/calendar.dart';
import '../history/saved_run.dart';
import '../history/streak.dart';
import 'run_tile.dart';

/// One month of running days. Tapping a day shows its runs.
class StreakCalendar extends StatefulWidget {
  const StreakCalendar({super.key, required this.runs, required this.today});

  /// Newest first.
  final List<SavedRun> runs;
  final DateTime today;

  @override
  State<StreakCalendar> createState() => _StreakCalendarState();
}

class _StreakCalendarState extends State<StreakCalendar> {
  /// Null follows the current month, also past midnight.
  DateTime? _month;
  DateTime? _day;

  void _show(DateTime month) => setState(() {
    _month = month == monthOf(widget.today) ? null : month;
    _day = null;
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final today = dateOf(widget.today);
    final thisMonth = monthOf(today);
    final month = _month ?? thisMonth;
    final meters = metersByDay(widget.runs, today);
    final first = meters.keys.fold(
      thisMonth,
      (first, day) => day.isBefore(first) ? monthOf(day) : first,
    );
    final day = _day;
    final onDay = [
      if (day != null)
        for (final run in widget.runs)
          if (dateOf(run.localStart) == day) run,
    ];

    // Blank cells before the 1st and after the last day fill whole weeks.
    final before = month.weekday - 1;
    final weeks = ((before + daysIn(month)) / 7).ceil();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: month.isAfter(first)
                  ? () => _show(addMonths(month, -1))
                  : null,
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(formatMonth(month), textAlign: TextAlign.center),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: month.isBefore(thisMonth)
                  ? () => _show(addMonths(month, 1))
                  : null,
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final letter in 'MTWTFSS'.split(''))
                Expanded(
                  child: FittedBox(fit: BoxFit.scaleDown, child: Text(letter)),
                ),
            ],
          ),
        ),
        for (var week = 0; week < weeks; week++)
          Row(
            children: [
              for (var i = 0; i < 7; i++)
                Expanded(
                  child: switch (month.add(
                    Duration(days: week * 7 + i - before),
                  )) {
                    final date when date.month != month.month =>
                      const SizedBox.shrink(),
                    final date => _cell(theme, date, today, meters[date] ?? 0),
                  },
                ),
            ],
          ),
        const SizedBox(height: 8),
        if (day == null)
          Text(
            'A tick is 1 km or more. A half circle is less. Tap a day to see '
            'its runs.',
            style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
          )
        else ...[
          Text(onDay.isEmpty ? '${formatDate(day)}: no run' : formatDate(day)),
          for (final run in onDay) RunTile(run),
        ],
      ],
    );
  }

  Widget _cell(ThemeData theme, DateTime date, DateTime today, double meters) {
    final scheme = theme.colorScheme;
    final toCome = date.isAfter(today);
    // A different shape for each state, not only a different colour.
    final (icon, colour, label) = switch (meters) {
      >= StreakRules.minMeters => (Icons.check_circle, scheme.primary, 'ran'),
      > 0 => (Icons.contrast, scheme.primary, 'ran less than 1 km'),
      _ => (
        Icons.circle_outlined,
        scheme.onSurfaceVariant.withValues(alpha: toCome ? 0.2 : 0.5),
        toCome ? 'still to come' : 'no run',
      ),
    };
    final chosen = date == _day;
    void choose() => setState(() => _day = chosen ? null : date);
    return Semantics(
      container: true,
      button: !toCome,
      selected: chosen,
      label: '${formatDate(date)}${date == today ? ', today' : ''}: $label',
      excludeSemantics: true,
      onTap: toCome ? null : choose,
      child: InkWell(
        key: ValueKey(date),
        onTap: toCome ? null : choose,
        child: Container(
          margin: const EdgeInsets.all(1),
          padding: const EdgeInsets.symmetric(vertical: 4),
          decoration: BoxDecoration(
            color: chosen ? scheme.primary.withValues(alpha: 0.2) : null,
            border: Border.all(
              color: date == today ? scheme.primary : Colors.transparent,
              width: 2,
            ),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Column(
            children: [
              FittedBox(fit: BoxFit.scaleDown, child: Text('${date.day}')),
              Icon(icon, color: colour, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
