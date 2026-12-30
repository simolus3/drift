@TestOn('browser')
library;

import 'package:drift3_preview/drift.dart';
import 'package:drift_sqlite/web.dart';
import 'package:sqlite3_web/sqlite3_web.dart';
import 'package:test/test.dart';

import 'load_wasm_url.dart';

void main() {
  late String sqlite3WasmUri;

  setUpAll(() async {
    sqlite3WasmUri = (await loadWasmUrl()).toString();
  });

  WasmDatabase useWorkers(FakeWorkerEnvironment env) {
    return WasmDatabase(
      WebSqlite.open(
        workers: _FakeWorkerConnector(env),
        wasmModule: sqlite3WasmUri,
      ),
    );
  }

  test('runs setup callback', () async {
    final workers = _openFakeWorkers((db) {
      db.createFunction(functionName: 'test_fn', function: (_) => 123);
    });
    final util = useWorkers(workers);
    final features = await util.probe(databaseName: 'testing');
    final connection = await features.open(.inMemoryShared);

    final results = await connection.session.execute(
      StatementInfo('SELECT test_fn()', needsResultSet: true),
    );
    expect(results.resultSet, [
      [123],
    ]);
  });

  group('shares updates across connections', () {
    test('in a single connection', () async {
      final workers = _openFakeWorkers();
      final util = useWorkers(workers);
      final features = await util.probe(databaseName: 'testing');
      final first = await features.open(.inMemoryShared);
      final second = await features.open(.inMemoryShared);

      final didEmit = expectLater(
        second.streamQueries.updatesForSync(.any()),
        emits(anything),
      );
      first.streamQueries.handleTableUpdates({TableUpdate('foo')});
      await didEmit;
    });

    test('across broadcast channel', () async {
      final workers = _openFakeWorkers();
      final util = useWorkers(workers);
      final features = await util.probe(databaseName: 'broadcast-channel');
      final first = await features.open(.indexedDbUnsafeWorker);
      final second = await features.open(.indexedDbUnsafeWorker);

      final didEmit = expectLater(
        second.streamQueries.updatesForSync(.any()),
        emits(anything),
      );
      first.streamQueries.handleTableUpdates({TableUpdate('foo')});
      await didEmit;
    });
  });
}

FakeWorkerEnvironment _openFakeWorkers([WasmDatabaseSetup? setup]) {
  final fakeWorkers = FakeWorkerEnvironment();
  WebSqlite.workerEntrypoint(
    controller: DriftDatabaseController(setup: setup),
    environment: fakeWorkers,
  );
  addTearDown(fakeWorkers.close);
  return fakeWorkers;
}

final class _FakeWorkerConnector implements WorkerConnector {
  final FakeWorkerEnvironment _env;

  _FakeWorkerConnector(this._env);

  @override
  WorkerHandle? spawnDedicatedWorker() => _env;

  @override
  WorkerHandle? spawnSharedWorker() => _env;
}
