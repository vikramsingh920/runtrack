import 'package:material_ui/material_ui.dart';

import '../backup/backup_format.dart';
import '../format.dart';
import '../tracking/tracking_services.dart';
import 'confirm_dialog.dart';

void _say(ScaffoldMessengerState messenger, String text) =>
    messenger.showSnackBar(SnackBar(content: Text(text)));

/// Makes a backup and says how it went.
Future<void> backUpNow(BuildContext context) async {
  final backup = TrackingServices.of(context).backup;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final count = await backup.backUp();
    if (count != null) _say(messenger, 'Backed up ${formatRuns(count)}.');
  } on BackupProblem catch (problem) {
    _say(messenger, problem.message);
  } catch (error) {
    debugPrint('Backup failed: $error');
    _say(
      messenger,
      'The backup could not be finished, so do not rely on that file. Your '
      'phone may be full. Your runs are not affected.',
    );
  }
}

/// Asks for a backup, says what is in it, and adds it if the runner agrees.
Future<void> restoreBackup(BuildContext context) async {
  final backup = TrackingServices.of(context).backup;
  final messenger = ScaffoldMessenger.of(context);
  try {
    final offer = await backup.openBackup();
    if (offer == null) return;
    if (offer.missing == 0) {
      await backup.discard(offer);
      _say(messenger, 'All runs in this backup are already on this phone.');
      return;
    }
    if (!context.mounted) return await backup.discard(offer);
    final one = offer.missing == 1;
    final yes = await confirm(
      context,
      'Restore this backup?',
      'Made on ${formatDate(offer.contents.heading.created.toLocal())}. It has '
          '${formatRuns(offer.total)}. ${offer.missing} ${one ? 'is' : 'are'} '
          'not on this phone. Add ${one ? 'it' : 'them'}? Runs already on this '
          'phone are not changed.',
      'Add ${formatRuns(offer.missing)}',
    );
    if (!yes) return await backup.discard(offer);
    final added = await backup.restore(offer);
    if (added != null) _say(messenger, 'Added ${formatRuns(added)}.');
  } on BackupProblem catch (problem) {
    _say(messenger, problem.message);
  } catch (error) {
    debugPrint('Restore failed: $error');
    _say(
      messenger,
      'Could not restore the backup. Your phone may be full. Nothing was '
      'changed.',
    );
  }
}
