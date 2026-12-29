import 'package:material_ui/material_ui.dart';

import '../settings/app_settings.dart';
import '../tracking/tracking_services.dart';

/// Asks for the monthly goal and saves it.
Future<void> editGoal(BuildContext context) async {
  final settings = TrackingServices.of(context).settings;
  final messenger = ScaffoldMessenger.of(context);
  final answer = await showDialog<({int? km})>(
    context: context,
    builder: (context) => _GoalDialog(settings.monthGoalKm),
  );
  if (answer == null) return;
  try {
    await settings.setMonthGoal(answer.km);
  } catch (error) {
    debugPrint('Could not save the goal: $error');
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not save your goal.')),
    );
  }
}

class _GoalDialog extends StatefulWidget {
  const _GoalDialog(this.current);

  final int? current;

  @override
  State<_GoalDialog> createState() => _GoalDialogState();
}

class _GoalDialogState extends State<_GoalDialog> {
  late final _text = TextEditingController(text: '${widget.current ?? ''}');
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final km = int.tryParse(_text.text.trim());
    if (km == null || !AppSettings.validGoal(km)) {
      setState(() => _error = 'Enter a whole number from 1 to 2000');
      return;
    }
    Navigator.of(context).pop((km: km));
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Monthly goal'),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: TextInputType.number,
        decoration: InputDecoration(
          labelText: 'km each month',
          errorText: _error,
          errorMaxLines: 3,
        ),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        if (widget.current != null)
          TextButton(
            onPressed: () => Navigator.of(context).pop((km: null)),
            child: const Text('Remove goal'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
