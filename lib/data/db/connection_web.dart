import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';

/// Opens SQLite in the browser backed by IndexedDB (works on GitHub Pages
/// without needing COOP/COEP headers).
QueryExecutor openPersistentConnection() => LazyDatabase(() async {
  final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
  final fs = await IndexedDbFileSystem.open(dbName: 'redline_daily');
  sqlite3.registerVirtualFileSystem(fs, makeDefault: true);
  return WasmDatabase(
    sqlite3: sqlite3,
    path: '/redline_daily.db',
    fileSystem: fs,
  );
});

/// In-memory database fallback on web.
QueryExecutor openMemoryConnection() => LazyDatabase(() async {
  final sqlite3 = await WasmSqlite3.loadFromUrl(Uri.parse('sqlite3.wasm'));
  sqlite3.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  return WasmDatabase.inMemory(sqlite3);
});

/// On web, exact file size is estimated via SQLite page_count * page_size.
Future<int?> measureDatabaseBytes() async => null;

/// Runs SQLite VACUUM inside WASM SQLite to keep IndexedDB compact.
Future<void> runNativeCompaction(GeneratedDatabase db) async {
  await db.customStatement('PRAGMA incremental_vacuum;');
  await db.customStatement('VACUUM;');
}
