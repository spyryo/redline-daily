import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

const kDbFileName = 'redline_daily.sqlite';

/// Opens the persistent on-device SQLite file with low-footprint pragmas.
QueryExecutor openPersistentConnection() => LazyDatabase(() async {
  final dir = await getApplicationSupportDirectory();
  final file = File(p.join(dir.path, kDbFileName));
  return NativeDatabase.createInBackground(
    file,
    setup: (db) {
      db.execute('PRAGMA auto_vacuum = INCREMENTAL;');
      db.execute('PRAGMA journal_mode = WAL;');
      db.execute('PRAGMA wal_autocheckpoint = 200;');
      db.execute('PRAGMA temp_store = MEMORY;');
    },
  );
});

/// Opens an in-memory SQLite database for tests.
QueryExecutor openMemoryConnection() => NativeDatabase.memory();

/// Returns total on-disk bytes consumed by the database (+ WAL/SHM files).
Future<int?> measureDatabaseBytes() async {
  try {
    final dir = await getApplicationSupportDirectory();
    var total = 0;
    for (final suffix in const ['', '-wal', '-shm']) {
      final f = File(p.join(dir.path, '$kDbFileName$suffix'));
      if (await f.exists()) total += await f.length();
    }
    return total;
  } catch (_) {
    return null;
  }
}

/// Runs incremental vacuum and truncates WAL on native SQLite.
Future<void> runNativeCompaction(GeneratedDatabase db) async {
  await db.customStatement('PRAGMA incremental_vacuum;');
  await db.customStatement('PRAGMA wal_checkpoint(TRUNCATE);');
  await db.customStatement('VACUUM;');
}
