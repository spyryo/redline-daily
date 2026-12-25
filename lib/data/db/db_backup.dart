import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';

/// Copies the database aside the first time a new app [version] opens it,
/// so a bad update can never cost anyone their history. Keeps the newest
/// [keep] copies in `backups/` next to the database.
///
/// Returns the copy, or null when there was nothing to do. Never throws:
/// a failed backup must not stop the app from opening.
Future<File?> backupBeforeUpgrade(
  File db,
  String version, {
  int keep = 3,
  DateTime? now,
}) async {
  try {
    final dir = Directory(p.join(db.parent.path, 'backups'));
    final marker = File(p.join(dir.path, 'last_version.txt'));
    final last = await marker.exists()
        ? (await marker.readAsString()).trim()
        : null;
    if (last == version) return null;
    await dir.create(recursive: true);
    File? copy;
    if (await db.exists()) {
      final stamp = (now ?? DateTime.now()).toIso8601String().replaceAll(
        RegExp('[^0-9]'),
        '',
      );
      copy = File(
        p.join(
          dir.path,
          'redline_${stamp.substring(0, 14)}_before_$version.sqlite',
        ),
      );
      if (await copy.exists()) await copy.delete();
      // VACUUM INTO reads through SQLite, so changes still sitting in the
      // -wal file are included. A plain file copy would miss them.
      final src = sqlite3.open(db.path);
      try {
        src.execute('VACUUM INTO ?', [copy.path]);
      } finally {
        src.close();
      }
    }
    await marker.writeAsString(version);
    final old = [
      await for (final f in dir.list())
        if (f is File && f.path.endsWith('.sqlite')) f,
    ]..sort((a, b) => b.path.compareTo(a.path));
    for (final f in old.skip(keep)) {
      await f.delete();
    }
    return copy;
  } catch (_) {
    return null;
  }
}
