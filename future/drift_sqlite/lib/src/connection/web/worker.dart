import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:sqlite3/wasm.dart';

import 'package:sqlite3_web/sqlite3_web.dart';
import 'package:sqlite3_web/protocol_utils.dart' as utils;
import 'package:web/web.dart' as web;

import 'protocol.dart';

/// Signature of a function that can perform setup work on a [database] before
/// drift is fully ready.
///
/// This could be used to, for instance, register custom user-defined functions
/// on the database.
typedef WasmDatabaseSetup = void Function(CommonDatabase database);

/// A [DatabaseController] opening [DriftWorkerDatabase]s.
///
/// This can be used to compile a custom `drift_worker.js` file by writing a
/// Dart program with a main method similar to this:
///
/// ```dart
/// import 'package:drift_sqlite/web.dart`;
/// import 'package:sqlite3_web/sqlite3_web.dart';
///
/// void main() {
///   WebSqlite.workerEntrypoint(controller: DriftDatabaseController());
/// }
/// ```
///
/// Compiling such file with `dart compile js` creates a drift worker.
base class DriftDatabaseController extends DatabaseController {
  /// An optional setup callback invoked for new database connections.
  final WasmDatabaseSetup? setup;

  /// Creates a database controller for drift databases.
  DriftDatabaseController({this.setup});

  @override
  Future<JSAny?> handleCustomRequest(
    ClientConnection connection,
    CustomClientRequest request,
  ) {
    throw UnsupportedError('handleCustomRequest on controller');
  }

  @override
  Future<WorkerDatabase> openDatabase(
    WasmSqlite3 sqlite3,
    String path,
    String vfs,
    JSAny? additionalData,
  ) async {
    final opened = sqlite3.open(path, vfs: vfs);
    setup?.call(opened);

    return DriftWorkerDatabase(opened);
  }
}

/// A [WorkerDatabase] handling custom requests sent by the drift client to
/// execute statements.
base class DriftWorkerDatabase extends WorkerDatabase {
  @override
  final CommonDatabase database;

  final StreamController<JSAny?> _updates = StreamController.broadcast();
  final Set<StreamSubscription<void>> _streamSubscriptions = {};
  web.BroadcastChannel? _broadcastUpdates;

  /// Wraps a synchronous database instance for the worker.
  DriftWorkerDatabase(this.database);

  @override
  void close() {
    super.close();

    for (final sub in _streamSubscriptions) {
      sub.cancel();
    }
    _streamSubscriptions.clear();
    _updates.close();
    _broadcastUpdates?.close();
  }

  @override
  Future<JSAny?> handleCustomRequest(
    ClientConnection connection,
    CustomClientDatabaseRequest request,
  ) {
    final data = request.request as BaseRequest;

    return request.useLock(() {
      switch (data.type) {
        case BaseRequest.typeExecute:
          _checkInTransaction((data as ExecuteRequest).requireInTransaction);
          return _handleExecuteRequest(data);
        case BaseRequest.typeExecuteBatch:
          _checkInTransaction(
            (data as ExecuteBatchRequest).requireInTransaction,
          );
          return _handleExecuteBatchRequest(data);
        case BaseRequest.typeReceiveTableUpdates:
          final payload = data as ReceiveTableUpdates;
          if (payload.name case final name?) {
            _enableBroadcastUpdates(name.toDart);
          }

          final port = payload.port;
          port.start();
          final subscription = _updates.stream.listen(
            (p) => port.postMessage(p),
          );
          _streamSubscriptions.add(subscription);

          connection.closed.whenComplete(() {
            if (_streamSubscriptions.remove(subscription)) {
              subscription.cancel();
            }
          });
          return null;
        case BaseRequest.typeSendTableUpdates:
          final payload = (data as SendTableUpdates).updates;
          _sendRawUpdates(payload);
          return null;
        case BaseRequest.typeCheckInitialized:
          return _handleExistsRequest(request.vfs);
        default:
          throw UnsupportedError('Unknown request type ${data.type}');
      }
    });
  }

  void _checkInTransaction(bool requireInTransaction) {
    if (requireInTransaction && database.autocommit) {
      throw SqliteException(
        extendedResultCode: 0,
        message: 'Not in a transaction',
      );
    }
  }

  JSBoolean _handleExistsRequest(VirtualFileSystem vfs) {
    if (vfs.xAccess('/database', 0) == 0) {
      return false.toJS;
    }

    final opened = vfs.xOpen(Sqlite3Filename('/database'), 0);
    try {
      return (opened.file.xFileSize() != 0).toJS;
    } finally {
      opened.file.xClose();
    }
  }

  SerializedQueryResult _handleExecuteRequest(ExecuteRequest data) {
    JSObject? resultSet;

    if (!data.needsResultSet && data.parameters.length == 0) {
      database.execute(data.sql);
    } else {
      final stmt = database.prepare(data.sql, checkNoTail: true);
      try {
        final params = data.decodedParameters;

        if (data.needsResultSet) {
          resultSet = utils.runStatementAndEncodeResults(stmt, params);
        } else {
          stmt.executeWith(params.asParameters);
        }
      } finally {
        stmt.close();
      }
    }

    return _serializeResult(resultSet);
  }

  JSArray<SerializedQueryResult> _handleExecuteBatchRequest(
    ExecuteBatchRequest request,
  ) {
    final statements = <CommonPreparedStatement>[];

    try {
      for (final sql in request.sql.toDart) {
        statements.add(database.prepare(sql.toDart, checkNoTail: true));
      }

      final results = JSArray<SerializedQueryResult>.withLength(
        request.entries.length,
      );
      for (var i = 0; i < request.entries.length; i++) {
        final entry = request.entries[i];
        final stmt = statements[entry.sqlIndex];
        final params = entry.decodedParameters;
        JSObject? resultSet;

        if (entry.needsResultSet) {
          resultSet = utils.runStatementAndEncodeResults(stmt, params);
        } else {
          stmt.executeWith(params.asParameters);
        }

        results[i] = _serializeResult(resultSet);
      }

      return results;
    } finally {
      for (final stmt in statements) {
        stmt.close();
      }
    }
  }

  SerializedQueryResult _serializeResult(JSObject? resultSet) {
    return SerializedQueryResult(
      affectedRows: database.updatedRows.toJS,
      lastInsertRowId: database.lastInsertRowId.toJS,
      serializedResultSet: resultSet,
    );
  }

  void _enableBroadcastUpdates(String name) {
    if (_broadcastUpdates == null && globalContext.has('BroadcastChannel')) {
      final broadcast = _broadcastUpdates = web.BroadcastChannel(name);

      _streamSubscriptions.add(
        web.EventStreamProviders.messageEvent.forTarget(broadcast).listen((
          event,
        ) {
          final updates = SerializedTableUpdate.read(event.data);
          if (updates != null) {
            _updates.add(event.data);
          }
        }),
      );
    }
  }

  void _sendRawUpdates(JSArray<SerializedTableUpdate> updates) {
    _broadcastUpdates?.postMessage(updates);
    _updates.add(updates);
  }
}
