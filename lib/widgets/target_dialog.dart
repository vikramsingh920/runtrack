import 'package:material_ui/material_ui.dart';

import '../analysis/best_effort.dart';
import '../best/race_distance.dart';

/// Asks for a target time. Null if cancelled.
Future<Duration?> askTarget(BuildContext context, RaceDistance distance) =>
    showDialog<Duration>(
      context: context,
      builder: (context) => _TargetDialog(distance),
    );

class _TargetDialog extends StatefulWidget {
  const _TargetDialog(this.distance);

  final RaceDistance distance;

  @override
  State<_TargetDialog> createState() => _TargetDialogState();
}

class _TargetDialogState extends State<_TargetDialog> {
  late final _hours = _field(widget.distance.target?.inHours);
  late final _minutes = _field(widget.distance.target?.inMinutes.remainder(60));
  late final _seconds = _field(widget.distance.target?.inSeconds.remainder(60));
  String? _error;

  static TextEditingController _field(int? value) =>
      TextEditingController(text: value == null || value == 0 ? '' : '$value');

  @override
  void dispose() {
    _hours.dispose();
    _minutes.dispose();
    _seconds.dispose();
    super.dispose();
  }

  void _save() {
    int? read(TextEditingController field) {
      final text = field.text.trim();
      return text.isEmpty ? 0 : int.tryParse(text);
    }

    final hours = read(_hours);
    final minutes = read(_minutes);
    final seconds = read(_seconds);
    String? error;
    Duration? time;
    if (hours == null ||
        minutes == null ||
        seconds == null ||
        hours < 0 ||
        hours > 99 ||
        minutes < 0 ||
        minutes > 59 ||
        seconds < 0 ||
        seconds > 59) {
      error = 'Minutes and seconds go up to 59';
    } else {
      time = Duration(hours: hours, minutes: minutes, seconds: seconds);
      if (time.inMilliseconds < widget.distance.meters * fastestBelievable) {
        error = 'That is faster than 2:00 /km';
      }
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(time);
  }

  Widget _input(String label, TextEditingController controller) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(labelText: label),
    onSubmitted: (_) => _save(),
  );

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: Text('${widget.distance.name} target'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _input('Hours', _hours),
          _input('Minutes', _minutes),
          _input('Seconds', _seconds),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
