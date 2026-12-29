import 'dart:io';

import 'package:flutter/services.dart';

import 'backup_format.dart';

/// Moves backups in and out of the app. Tests use a fake one.
abstract class BackupFiles {
  /// An empty temporary folder.
  Future<Directory> folder();

  /// Asks where to save [file] and copies it there. Returns false if the
  /// runner cancelled, and throws unless the copy was read back and matches.
  Future<bool> save(File file, String name);

  /// Asks for a file and copies it into the temporary folder. Null if the
  /// runner cancelled.
  Future<File?> open();
}

/// Uses Android's own file chooser.
class AndroidBackupFiles implements BackupFiles {
  const AndroidBackupFiles();

  static const _channel = MethodChannel('runtrack/backup');

  @override
  Future<Directory> folder() async =>
      Directory((await _channel.invokeMethod<String>('folder'))!);

  @override
  Future<bool> save(File file, String name) async => (await _channel
      .invokeMethod<bool>('save', {'path': file.path, 'name': name}))!;

  @override
  Future<File?> open() async {
    try {
      final path = await _channel.invokeMethod<String>('open');
      return path == null ? null : File(path);
    } on PlatformException catch (error) {
      if (error.code == 'not_backup') throw BackupProblem.notBackup;
      rethrow;
    }
  }
}
