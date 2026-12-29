import 'package:material_ui/material_ui.dart';

import '../best/best_times.dart';
import '../best/race_distance.dart';

/// Asks for a distance of the runner's own, in metres. Null if cancelled.
Future<int?> askDistance(BuildContext context, BestTimes times) =>
    showDialog<int>(
      context: context,
      builder: (context) => _DistanceDialog(times),
    );

class _DistanceDialog extends StatefulWidget {
  const _DistanceDialog(this.times);

  final BestTimes times;

  @override
  State<_DistanceDialog> createState() => _DistanceDialogState();
}

class _DistanceDialogState extends State<_DistanceDialog> {
  final _text = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final text = _text.text.trim().replaceAll(',', '.');
    final km = RegExp(r'^\d{0,3}(\.\d{1,2})?$').hasMatch(text)
        ? double.tryParse(text)
        : null;
    final meters = km == null ? null : (km * 1000).round();
    String? error;
    if (meters == null ||
        meters < RaceDistance.minCustom ||
        meters > RaceDistance.maxCustom) {
      error = 'Enter 0.4 to 100 km, with up to 2 decimals';
    } else if (!widget.times.isNew(meters)) {
      error = 'That distance is already listed';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(meters);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Add distance'),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'km',
          errorText: _error,
          errorMaxLines: 3,
        ),
        onSubmitted: (_) => _save(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        TextButton(onPressed: _save, child: const Text('Add')),
      ],
    );
  }
}
