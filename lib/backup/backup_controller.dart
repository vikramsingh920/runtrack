import 'dart:io';

import 'package:flutter/foundation.dart';

import '../format.dart';
import '../history/run_history.dart';
import '../history/saved_run.dart';
import '../settings/app_settings.dart';
import 'backup_files.dart';
import 'backup_format.dart';

/// A checked backup, waiting for the runner to agree.
class RestoreOffer {
  const RestoreOffer(this.file, this.contents, this.missing);

  final File file;
  final BackupContents contents;

  /// How many of its runs are not on this phone.
  final int missing;

  int get total => contents.starts.length;
}

/// Makes and restores backups, and knows when one is due.
class BackupController extends ChangeNotifier {
  BackupController(
    this.history,
    this.settings, {
    this.files = const AndroidBackupFiles(),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  /// Remind once runs have gone this long without a backup.
  static const remindAfter = Duration(days: 14);
  static const laterFor = Duration(days: 3);

  static const _atKey = 'backup_last_at';
  static const _idKey = 'backup_last_id';
  static const _laterKey = 'backup_later_until';

  final RunHistory history;
  final AppSettings settings;
  final BackupFiles files;
  final DateTime Function() _clock;

  /// True while a backup is being made or restored.
  bool busy = false;

  DateTime? _lastAt;
  DateTime? get lastBackup => _lastAt;

  /// The newest run in the last backup. Ids only go up, so newer runs have
  /// higher ones, whatever the phone's clock says.
  int _lastId = 0;
  DateTime? _laterUntil;

  Future<void> load() async {
    try {
      final store = history.store;
      Future<int?> read(String key) async =>
          int.tryParse(await store.setting(key) ?? '');
      final at = await read(_atKey);
      final later = await read(_laterKey);
      _lastId = await read(_idKey) ?? 0;
      _lastAt = at == null ? null : _date(at);
      _laterUntil = later == null ? null : _date(later);
      notifyListeners();
    } catch (error) {
      debugPrint('Could not read the backup dates: $error');
    }
  }

  static DateTime _date(int ms) =>
      DateTime.fromMillisecondsSinceEpoch(ms, isUtc: true);

  List<SavedRun> get _unsaved => [
    for (final run in history.runs)
      if (run.id > _lastId) run,
  ];

  /// Runs that are in no backup yet.
  int get unsavedRuns => _unsaved.length;

  bool get due {
    final unsaved = _unsaved;
    if (unsaved.isEmpty) return false;
    final now = _clock();
    final later = _laterUntil;
    if (later != null && now.isBefore(later)) return false;
    final since =
        _lastAt ??
        unsaved.map((r) => r.startedAt).reduce((a, b) => b.isBefore(a) ? b : a);
    return now.difference(since) >= remindAfter;
  }

  Future<void> later() async {
    final until = _clock().add(laterFor);
    _laterUntil = until;
    notifyListeners();
    try {
      await history.store.setSetting(
        _laterKey,
        '${until.millisecondsSinceEpoch}',
      );
    } catch (error) {
      debugPrint('Could not save the reminder: $error');
    }
  }

  Future<void> _remember(DateTime at, int id) async {
    final store = history.store;
    await store.setSetting(_atKey, '${at.millisecondsSinceEpoch}');
    await store.setSetting(_idKey, '$id');
    _lastAt = at.toUtc();
    _lastId = id;
  }

  Future<T?> _whileBusy<T>(Future<T?> Function() action) async {
    if (busy) return null;
    busy = true;
    notifyListeners();
    try {
      return await action();
    } finally {
      busy = false;
      notifyListeners();
    }
  }

  static Future<void> _remove(File? file) async {
    try {
      await file?.delete();
    } on FileSystemException {
      // Already gone. The folder is emptied next time in any case.
    }
  }

  /// Returns how many runs were backed up, or null if cancelled. Throws if
  /// there is no backup that can be relied on.
  Future<int?> backUp() => _whileBusy(() async {
    File? file;
    try {
      final now = _clock();
      final runs = (await history.store.list()).reversed.toList();
      if (runs.isEmpty) throw const BackupProblem('No runs to back up yet.');
      final folder = await files.folder();
      file = File('${folder.path}/backup.gz');
      await writeBackup(file, history.store, runs, now);
      // Make sure that it could be restored.
      if ((await checkBackup(file)).starts.length != runs.length) {
        throw BackupProblem.damaged;
      }
      final day = dateOf(now.toLocal()).toIso8601String().substring(0, 10);
      if (!await files.save(file, 'RunTrack-$day.gz')) return null;
      await _remember(now, _highestId(runs));
      return runs.length;
    } finally {
      await _remove(file);
    }
  });

  static int _highestId(Iterable<SavedRun> runs) =>
      runs.fold(0, (id, run) => run.id > id ? run.id : id);

  /// Asks for a backup and checks all of it. Null if cancelled. Follow with
  /// [restore] or [discard].
  Future<RestoreOffer?> openBackup() => _whileBusy(() async {
    final file = await files.open();
    if (file == null) return null;
    try {
      final contents = await checkBackup(file);
      final here = {
        for (final run in await history.store.list())
          run.startedAt.millisecondsSinceEpoch,
      };
      final missing = {
        for (final start in contents.starts) start.millisecondsSinceEpoch,
      }.difference(here);
      return RestoreOffer(file, contents, missing.length);
    } catch (_) {
      await _remove(file);
      rethrow;
    }
  });

  Future<void> discard(RestoreOffer offer) => _remove(offer.file);

  /// Adds the missing runs and returns how many there were.
  Future<int?> restore(RestoreOffer offer) => _whileBusy(() async {
    try {
      final heading = offer.contents.heading;
      final allSaved = unsavedRuns == 0;
      final added = await history.store.restore(
        backupRuns(offer.file),
        settings: heading.settings,
        distances: heading.distances,
      );
      await history.reload();
      await settings.load();
      // What was just added is in that backup, so it needs no reminder.
      if (allSaved) {
        await _remember(_lastAt ?? heading.created, _highestId(history.runs));
      }
      return added;
    } finally {
      await _remove(offer.file);
    }
  });

  /// What Settings says about the last backup.
  String get summary {
    final at = _lastAt;
    final count = unsavedRuns;
    if (at == null) {
      return count == 0 ? 'No backup yet' : 'Never backed up';
    }
    return 'Last backup ${formatDate(at.toLocal())} · '
        '${count == 0 ? 'no' : count} new ${count == 1 ? 'run' : 'runs'} since';
  }
}
