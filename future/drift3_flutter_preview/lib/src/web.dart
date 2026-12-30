import 'package:drift3_preview/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:drift_sqlite/web.dart' hide WasmDatabaseResult;

import 'connect.dart';

/// A web drift database implementation based on the `sqlite3_web` package.
DriftConnection driftDatabase({
  required String name,
  DriftWebOptions? web,
  DriftNativeOptions? native,
}) {
  if (web == null) {
    throw ArgumentError(
      'When compiling to the web, the `web` parameter needs to be set.',
    );
  }

  return DriftConnection.withImplementation(
    dialect: SqliteDialect.new,
    implementation: (_) async {
      final helper = WasmDatabase.withWorker(
        databaseWorker: web.driftWorker.toString(),
        sqlite3Uri: web.sqlite3Wasm.toString(),
      );
      final opened = await helper.open(
        name,
        initializeDatabase: web.initializeDatabase,
      );
      final resultHandler = web.onResult ?? _defaultResultHandler;
      resultHandler(
        WasmDatabaseResult(
          connection: opened.connection,
          features: opened.result.features,
          databaseImplementation: opened.result.implementation,
        ),
      );

      return opened.connection;
    },
  );
}

void _defaultResultHandler(WasmDatabaseResult result) {
  if (result.features.missingFeatures.isNotEmpty) {
    // Depending how central local persistence is to your app, you may want
    // to show a warning to the user if only unrealiable implemetentations
    // are available.
    print(
      'Using ${result.databaseImplementation} due to missing browser '
      'features: ${result.features.missingFeatures}',
    );
  }
}
