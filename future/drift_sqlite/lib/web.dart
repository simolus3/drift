/// @docImport 'package:sqlite3/common.dart';
library;

export 'src/connection/web/worker.dart';

import 'dart:async';
import 'dart:typed_data';

import 'package:collection/collection.dart';
import 'package:drift3_preview/drift.dart';
import 'package:meta/meta.dart';
import 'package:sqlite3_web/sqlite3_web.dart';

import 'src/connection/web/open.dart';
import 'src/connection/web/worker.dart';

export 'src/connection/web/worker.dart' show WasmDatabaseSetup;
export 'src/connection/web/session.dart' show WebSession;

/// Utilities for opening databases based on a version of SQLite that has been
/// compiled to WebAssembly.
final class WasmDatabase {
  /// The [WebSqlite] helper used to open databases in workers.
  final WebSqlite webSqlite;

  /// Creates a [WasmDatabase] wrapper from the inner [WebSqlite] instance.
  ///
  /// Alternatively, [withWorker] is probably easier to use.
  WasmDatabase(this.webSqlite);

  /// Creates a [WasmDatabase] from the `sqlite3.wasm` and `drift_worker.js`
  /// URIs.
  ///
  /// [setup] is only invoked for databases created without workers. Compile a
  /// worker using [DriftDatabaseController] or [workerMainForOpen] with the
  /// same callback to use it consistently.
  ///
  /// The `drift_worker.js` file can be downloaded from a
  /// [drift release](https://github.com/simolus3/drift/releases).
  /// Alternatively, workers can be compiled from Dart. See
  /// [DriftDatabaseController] for more details on that.
  static WasmDatabase withWorker({
    required String databaseWorker,
    required String sqlite3Uri,
    WasmDatabaseSetup? setup,
  }) {
    final sqlite = WebSqlite.open(
      workers: WorkerConnector.defaultWorkers(databaseWorker),
      wasmModule: sqlite3Uri,
      controller: DriftDatabaseController(setup: setup),
    );
    return WasmDatabase(sqlite);
  }

  /// Opens a database identified by its name with default options suitable for
  /// the current browser.
  Future<WasmDatabaseResult> open(
    String name, {
    FutureOr<Uint8List?> Function()? initializeDatabase,
    bool moveExistingIndexedDbToOpfs = false,
    bool enableMigrations = true,
  }) async {
    final features = await probe(databaseName: name);
    final availableImplementations = features.features.availableImplementations;

    for (final (location, existingName)
        in features.features.existingDatabases) {
      if (existingName != name) continue;

      // If we have an existing database, don't use implementations that would
      // make us loose data (e.g. when a browser update unlocks new impls).
      availableImplementations.removeWhere((impl) {
        if (impl.storage == location) return false;
        if (moveExistingIndexedDbToOpfs &&
            impl.storage == .opfs &&
            location == .indexedDb) {
          return false;
        }

        return true;
      });
    }

    availableImplementations.sort(DatabaseImplementation.preferrableMode);
    final selectedImplementation =
        availableImplementations.firstOrNull ?? .inMemoryLocal;

    final (db, connection) = await features._open(
      selectedImplementation,
      migrateFromIndexedDbToOpfs: moveExistingIndexedDbToOpfs,
      initializeDatabase: initializeDatabase,
      enableMigrations: enableMigrations,
    );
    return WasmDatabaseResult._(
      connection,
      ConnectToRecommendedResult(
        database: db,
        features: features.features,
        implementation: selectedImplementation,
      ),
    );
  }

  /// Probes for:
  ///
  /// - available storage implementations based on supported web APIs.
  /// - APIs not currently supported by the browser.
  /// - existing drift databases in the current browsing context.
  ///
  /// This information can be used to control whether to open a drift database,
  /// or whether the current browser is unsuitable for the persistence
  /// requirements of your app.
  /// For most apps, using [open] directly is easier. It calls [probe]
  /// internally and uses the best storage implementation available.
  ///
  /// The [databaseName] option is not strictly required. But drift can't list
  /// databases stored in IndexedDb, they are not part of
  /// [WasmProbeResult.existingDatabases] by default. This is because drift
  /// databases can't be distinguished from other IndexedDb databases without
  /// opening them, which might disturb the running operation of them. When a
  /// [databaseName] is passed, drift will explicitly probe whether a database
  /// with that name exists in IndexedDb and whether it is a drift database.
  /// Drift is always able to list databases stored in OPFS, regardless of
  /// whether [databaseName] is passed or not.
  Future<WasmProbeResult> probe({required String databaseName}) async {
    final raw = await webSqlite.runFeatureDetection(databaseName: databaseName);
    return WasmProbeResult._(webSqlite, databaseName, raw);
  }

  /// The entrypoint for a web worker suitable for use with [open].
  ///
  /// Generally, you can grab a pre-compiled worker file from a
  /// [drift release](https://github.com/simolus3/drift/releases) and don't need
  /// to call this method in your app.
  ///
  /// If you prefer to compile the worker yourself, write a simple Dart program
  /// that calls this method in its `main()` function and compile that with
  /// `dart2js`.
  ///
  /// This is particularly useful when using [setupAllDatabases], a callback
  /// that will be invoked on every new [CommonDatabase] created by the web
  /// worker. This is a suitable place to register custom functions.
  static void workerMainForOpen({WasmDatabaseSetup? setupAllDatabases}) {
    WebSqlite.workerEntrypoint(
      controller: DriftDatabaseController(setup: setupAllDatabases),
    );
  }
}

/// The result of opening a WASM database with default options.
final class WasmDatabaseResult {
  /// The drift database connection to return from the [DriftConnection]
  /// callback to use the database.
  final OpenedDriftConnection connection;

  /// Results with information about available browser features.
  final ConnectToRecommendedResult result;

  WasmDatabaseResult._(this.connection, this.result);

  /// For your reference, the chosen storage implementation.
  ///
  /// Depending on the features available in the browser your app runs on, drift
  /// will use the most reliable implementation in [DatabaseImplementation].
  ///
  /// If the implementation can't store data reliably ([DatabaseImplementation.storage]
  /// is [StorageMode.indexedDb]) or not at all ([StorageMode.inMemory]), you
  /// may want to show a warning to the user if persistence is important in your
  /// app.
  @Deprecated('Use result.implementation instead')
  DatabaseImplementation get chosenImplementation => result.implementation;

  /// An enumeration of missing browser features probed by drift.
  ///
  /// The lack of support of features listed here contributed to the
  /// [chosenImplementation] for the virtual file system used to store databases.
  @Deprecated('Use result.features.misssingFeatures instead')
  List<MissingBrowserFeature> get missingFeatures =>
      result.features.missingFeatures;
}

/// The result of probing the current browser for wasm compatibility.
///
/// This reports available storage implementations ([availableStorages]) and
/// [missingFeatures] that contributed to some storage implementations not being
/// available.
///
/// In addition, [existingDatabases] reports a list of existing databases. Note
/// that databases stored in IndexedDb can't be listed reliably. Only databases
/// with the name given in [WasmDatabase.probe] are listed. Databases stored in
/// OPFS are always listed.
final class WasmProbeResult {
  final WebSqlite _sqlite;
  final String _databaseName;

  /// Browser features returned by the `sqlite3_web` package.
  final FeatureDetectionResult features;

  WasmProbeResult._(this._sqlite, this._databaseName, this.features);

  /// All available [DatabaseImplementation]s supported by the current
  /// browsing context.
  ///
  /// Depending on the features available in the browser your app runs on and
  /// whether your app is served with the required headers for shared array
  /// buffers, different implementations might be available.
  ///
  /// You can see the [DatabaseImplementation]s and
  /// [the web documentation](https://drift.simonbinder.eu/web/#storages) to
  /// learn more about which implementations drift can use.
  @Deprecated('Use features.availableImplementations directly')
  List<DatabaseImplementation> get availableStorages =>
      features.availableImplementations;

  /// For every storage found, drift also reports existing drift databases.
  @Deprecated('Use features.existingDatabases directly')
  List<ExistingDatabase> get existingDatabases => features.existingDatabases;

  /// An enumeration of missing browser features probed by drift.
  ///
  /// Missing browser features limit the available storage implementations.
  @Deprecated('Use features.missingFeatures directly')
  List<MissingBrowserFeature> get missingFeatures => features.missingFeatures;

  /// Opens a connection to a database via the chosen [implementation].
  ///
  /// When this database doesn't exist, [initializeDatabase] is invoked to
  /// optionally return the initial bytes of the database.
  Future<OpenedDriftConnection> open(
    DatabaseImplementation implementation, {
    FutureOr<Uint8List?> Function()? initializeDatabase,
    bool enableMigrations = true,
  }) async {
    final (_, db) = await _open(
      implementation,
      initializeDatabase: initializeDatabase,
      enableMigrations: enableMigrations,
    );
    return db;
  }

  Future<(Database, OpenedDriftConnection)> _open(
    DatabaseImplementation implementation, {
    FutureOr<Uint8List?> Function()? initializeDatabase,
    bool migrateFromIndexedDbToOpfs = false,
    bool enableMigrations = true,
  }) async {
    final db = await _sqlite.connect(_databaseName, implementation);

    final canMigrateFromIndexedDb =
        migrateFromIndexedDbToOpfs &&
        implementation.storage == .opfs &&
        features.existingDatabases.any(
          (e) => e.$1 == .indexedDb && e.$2 == _databaseName,
        );

    return openDatabase(
      _sqlite,
      db,
      _databaseName,
      implementation,
      initializeDatabase,
      canMigrateFromIndexedDb,
      enableMigrations,
    );
  }

  /// Deletes an [ExistingDatabase] from storage.
  ///
  /// This method should not be called while a connection to the database is
  /// opened.
  @Deprecated('Use WebSqlite.deleteDatabase instead')
  Future<void> deleteDatabase(ExistingDatabase database) {
    return _sqlite.deleteDatabase(name: database.$2, storage: database.$1);
  }

  /// Attempts to read an [ExistingDatabase] from storage.
  @experimental
  @Deprecated('Use WebSqlite.exportDatabase instead')
  Future<ExportedDatabase> exportDatabase(ExistingDatabase database) {
    return _sqlite.exportDatabase(name: database.$2, storage: database.$1);
  }
}
