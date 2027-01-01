import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:drift3_preview/drift.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3_web/sqlite3_web.dart';
import 'package:web/web.dart' as web;

import 'protocol.dart';
import 'session.dart';
import 'stream_queries.dart';

@internal
Future<(Database, OpenedDriftConnection)> openDatabase(
  WebSqlite sqlite,
  Database db,
  String databaseName,
  DatabaseImplementation implementation,
  FutureOr<Uint8List?> Function()? initializeDatabase,
  bool canMigrateFromIndexedDb,
  bool enableMigrations,
) async {
  if ((initializeDatabase != null || canMigrateFromIndexedDb) &&
      !(await _databaseExists(db))) {
    // Migrate database or create new.
    if (canMigrateFromIndexedDb) {
      await _moveFromIndexedDBToOpfs(sqlite, db, databaseName);
    } else {
      final bytes = await initializeDatabase!();
      if (bytes != null) {
        await db.fileSystem.writeFile(.database, bytes);
      }
    }
  }

  final web.MessageChannel(:port1, :port2) = web.MessageChannel();
  await db.customRequest(
    ReceiveTableUpdates(
      port1,
      broadcastChannel: implementation.access == .throughSharedWorker
          ? null
          : databaseName,
    ),
    transfer: [port1].toJS,
  );

  return (
    db,
    OpenedDriftConnection(
      WebSession(db, enableMigrations: enableMigrations),
      WorkerStreamQueries(db, port2),
    ),
  );
}

Future<bool> _databaseExists(Database db) async {
  final response = await db.customRequest(CheckExistsRequest());
  return (response as JSBoolean).toDart;
}

Future<void> _moveFromIndexedDBToOpfs(
  WebSqlite sqlite,
  Database targetDatabase,
  String databaseName,
) async {
  // ignore: experimental_member_use
  final existing = await sqlite.exportDatabase(
    name: databaseName,
    storage: .indexedDb,
  );
  await existing.writeTo(targetDatabase.fileSystem);
  await sqlite.deleteDatabase(name: databaseName, storage: .indexedDb);
}
