import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../settings/app_settings.dart';
import '../tracking/tracking_services.dart';

/// Asks for the runner's weight and saves it.
Future<void> editWeight(BuildContext context) async {
  final settings = TrackingServices.of(context).settings;
  final messenger = ScaffoldMessenger.of(context);
  final kg = await showDialog<double>(
    context: context,
    builder: (context) => _WeightDialog(settings.weightKg),
  );
  if (kg == null) return;
  try {
    await settings.setWeight(kg);
  } catch (error) {
    debugPrint('Could not save the weight: $error');
    messenger.showSnackBar(
      const SnackBar(content: Text('Could not save your weight.')),
    );
  }
}

class _WeightDialog extends StatefulWidget {
  const _WeightDialog(this.current);

  final double? current;

  @override
  State<_WeightDialog> createState() => _WeightDialogState();
}

class _WeightDialogState extends State<_WeightDialog> {
  late final _text = TextEditingController(
    text: widget.current == null ? '' : formatWeight(widget.current!),
  );
  String? _error;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _save() {
    final kg = double.tryParse(_text.text.trim().replaceAll(',', '.'));
    if (kg == null || !AppSettings.validWeight(kg)) {
      setState(() => _error = 'Enter 30 to 250 kg');
      return;
    }
    Navigator.of(context).pop(kg);
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      scrollable: true,
      title: const Text('Your weight'),
      content: TextField(
        controller: _text,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'kg',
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
        TextButton(onPressed: _save, child: const Text('Save')),
      ],
    );
  }
}
