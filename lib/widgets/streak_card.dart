import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../history/streak.dart';

/// The current streak, this week's days and what to do today.
class StreakCard extends StatelessWidget {
  const StreakCard(this.streak, {super.key});

  final Streak streak;

  static const _days = [
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '🔥 ${formatDays(streak.current)}',
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(child: _Day(_days[i], streak.week[i])),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              streak.message,
              textAlign: TextAlign.center,
              style: TextStyle(color: theme.colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

/// A marker with its own shape for each state, not only its own colour.
class _Day extends StatelessWidget {
  const _Day(this.name, this.state);

  final String name;
  final DayState state;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, colour, label) = switch (state) {
      DayState.ran => (Icons.check_circle, scheme.primary, 'ran'),
      DayState.noRun => (
        Icons.remove_circle_outline,
        scheme.onSurfaceVariant,
        'no run',
      ),
      DayState.today => (
        Icons.radio_button_checked,
        scheme.onSurface,
        'today, not run yet',
      ),
      DayState.toCome => (
        Icons.circle_outlined,
        scheme.onSurfaceVariant.withValues(alpha: 0.4),
        'still to come',
      ),
    };
    return Semantics(
      container: true,
      label: '$name: $label',
      excludeSemantics: true,
      child: Column(
        children: [
          FittedBox(fit: BoxFit.scaleDown, child: Text(name[0])),
          const SizedBox(height: 4),
          Icon(icon, color: colour, size: 24),
        ],
      ),
    );
  }
}
