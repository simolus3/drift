import 'package:drift/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:drift_sqlite/web.dart';
import 'package:flutter/foundation.dart';

class PlatformInterface {
  static DriftConnection createDatabaseConnection(String databaseName) {
    return DriftConnection(
      dialect: SqliteDialect.new,
      openConnection: (_) async {
        final client = WasmDatabase.withWorker(
          databaseWorker:
              kReleaseMode ? '/worker.dart.min.js' : '/worker.dart.js',
          sqlite3Uri: '/sqlite3.wasm',
        );

        final opened = await client.open(databaseName);
        return opened.session;
      },
    );
  }
}
