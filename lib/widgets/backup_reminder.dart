import 'package:material_ui/material_ui.dart';

import '../format.dart';
import '../tracking/tracking_services.dart';
import 'backup_actions.dart';

/// Shown on Home when a backup is due.
class BackupReminder extends StatelessWidget {
  const BackupReminder({super.key});

  @override
  Widget build(BuildContext context) {
    final services = TrackingServices.of(context);
    final backup = services.backup;
    return ListenableBuilder(
      listenable: Listenable.merge([backup, services.history]),
      builder: (context, _) {
        if (!backup.due) return const SizedBox.shrink();
        final count = backup.unsavedRuns;
        return Padding(
          padding: const EdgeInsets.only(top: 16),
          child: Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Column(
                children: [
                  Text(
                    '${formatRuns(count)} ${count == 1 ? 'is' : 'are'} not '
                    'backed up',
                    textAlign: TextAlign.center,
                  ),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: backup.busy
                            ? null
                            : () => backUpNow(context),
                        child: const Text('Back up'),
                      ),
                      TextButton(
                        onPressed: backup.busy ? null : backup.later,
                        child: const Text('Later'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
