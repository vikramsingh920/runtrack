import 'package:material_ui/material_ui.dart';

import '../credit.dart';
import '../format.dart';
import '../tracking/tracking_services.dart';
import '../widgets/backup_actions.dart';
import '../widgets/goal_dialog.dart';
import '../widgets/weight_dialog.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  /// Keep in step with `version` in pubspec.yaml.
  static const appVersion = '1.0.4';

  Future<void> _setAutoPause(BuildContext context, bool on) async {
    final settings = TrackingServices.of(context).settings;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await settings.setAutoPause(on);
    } catch (error) {
      debugPrint('Could not save auto-pause: $error');
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not save the change.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final services = TrackingServices.of(context);
    final settings = services.settings;
    final backup = services.backup;
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        children: [
          ListenableBuilder(
            listenable: settings,
            builder: (context, _) {
              final kg = settings.weightKg;
              return ListTile(
                leading: const Icon(Icons.monitor_weight_outlined),
                title: const Text('Weight'),
                subtitle: Text(
                  kg == null
                      ? 'Not set. Used to estimate calories.'
                      : '${formatWeight(kg)} kg',
                ),
                onTap: () => editWeight(context),
              );
            },
          ),
          ListenableBuilder(
            listenable: settings,
            builder: (context, _) {
              final km = settings.monthGoalKm;
              return ListTile(
                leading: const Icon(Icons.flag_outlined),
                title: const Text('Monthly goal'),
                subtitle: Text(km == null ? 'Not set' : '$km km'),
                onTap: () => editGoal(context),
              );
            },
          ),
          ListenableBuilder(
            listenable: settings,
            builder: (context, _) => SwitchListTile(
              secondary: const Icon(Icons.pause_circle_outline),
              title: const Text('Auto-pause'),
              subtitle: const Text(
                'Stops the clock while you stand still. Starts with your next '
                'run.',
              ),
              value: settings.autoPause,
              onChanged: (on) => _setAutoPause(context, on),
            ),
          ),
          ListenableBuilder(
            listenable: Listenable.merge([backup, services.history]),
            builder: (context, _) => Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.save_alt),
                  title: const Text('Back up now'),
                  subtitle: Text(
                    '${backup.busy ? 'Working…' : backup.summary}\n'
                    'The file is not locked. Anyone who has it can see your '
                    'routes, so keep it private.',
                  ),
                  enabled: !backup.busy,
                  onTap: () => backUpNow(context),
                ),
                ListTile(
                  leading: const Icon(Icons.restore),
                  title: const Text('Restore a backup'),
                  subtitle: const Text(
                    'Adds missing runs. Never deletes or changes any.',
                  ),
                  enabled: !backup.busy,
                  onTap: () => restoreBackup(context),
                ),
              ],
            ),
          ),
          const ListTile(
            leading: Icon(Icons.directions_run),
            title: Text('RunTrack'),
            subtitle: Text('Version $appVersion\n$credit'),
          ),
        ],
      ),
    );
  }
}
