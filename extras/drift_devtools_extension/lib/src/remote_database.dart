import 'dart:async';
import 'dart:convert';

import 'package:devtools_app_shared/service.dart';
import 'package:devtools_app_shared/utils.dart';
import 'package:devtools_extensions/devtools_extensions.dart';
import 'package:drift/drift.dart';
import 'package:drift/internal/versioned_schema.dart';
// ignore: invalid_use_of_internal_member, implementation_imports
import 'package:drift/src/devtools/shared.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:logging/logging.dart';
import 'list.dart';

/// Utilities to access a drift database via service extensions.
class RemoteDatabase {
  final TrackedDatabase db;
  final DatabaseDescription description;

  int? _remoteSubscriptionId;
  StreamSubscription? _tableNotifications;
  final StreamController<List<TableUpdate>> _tableUpdates =
      StreamController.broadcast();

  Stream<List<TableUpdate>> get tableUpdates => _tableUpdates.stream;

  RemoteDatabase({required this.db, required this.description}) {
    _tableUpdates
      ..onListen = () async {
        try {
          final id = await _newTableSubscription();

          if (_remoteSubscriptionId != null) {
            await _unsubscribeFromTables(_remoteSubscriptionId!);
          }
          _remoteSubscriptionId = id;
          _logger.fine('Received subscription $id for tables.');

          _tableNotifications =
              serviceManager.service!.onExtensionEvent.where((e) {
            return e.extensionKind == 'drift:event' &&
                e.extensionData?.data['subscription'] == id;
          }).listen((event) {
            final payload = event.extensionData!.data['payload'] as List;

            _tableUpdates.add([
              for (final event in payload)
                TableUpdate(event['table'],
                    kind: switch (event['kind']) {
                      final String kind => UpdateKind.values.byName(kind),
                      _ => null,
                    })
            ]);
          });
        } catch (e, s) {
          _tableUpdates
            ..addError(e, s)
            ..close();
        }
      }
      ..onCancel = () {
        final id = _remoteSubscriptionId;
        _remoteSubscriptionId = null;
        if (id != null) {
          _unsubscribeFromTables(id);
        }
      };
  }

  Future<RawResultSet> select(String sql, List<Object?> args) async {
    final result = await _executeQuery(sql, args, includeResults: true);
    return result!;
  }

  Future<void> execute(String sql, List<Object?> args) async {
    await _executeQuery(sql, args, includeResults: false);
  }

  Future<List<String>> get createStatements async {
    final res = await _driftRequest('collect-expected-schema');
    return (res as List).cast();
  }

  Future<void> clear() async {
    await _driftRequest('clear');
  }

  Future<Map<String, dynamic>> getSupportedFeatures() async {
    final res = await _driftRequest('get-supported-features');
    return (res as Map).cast();
  }

  Future<Map<String, String>> download() async {
    final res = await _driftRequest('download');

    return (res as Map).cast();
  }

  Future<int> _newTableSubscription() async {
    final result = await _driftRequest('subscribe-to-tables');
    return result as int;
  }

  Future<void> _unsubscribeFromTables(int subId) async {
    await _driftRequest('unsubscribe-from-tables',
        payload: {'id': subId.toString()});
    await _tableNotifications?.cancel();
    _tableNotifications = null;
  }

  Future<RawResultSet?> _executeQuery(String sql, List<Object?> parameters,
      {required bool includeResults}) async {
    final result = await _driftRequest('execute-query', payload: {
      'sql': sql,
      'parameters':
          json.encode([for (final p in parameters) encodeSqlValue(p)]),
      'includeResults': includeResults.toString(),
    });

    if (result == null) return null;

    final {'columnNames': columnNames as List, 'rows': rows as List} =
        (result as Map<String, Object?>);

    return RawResultSet.fromRows(columnNames: columnNames.cast(), rows: [
      for (final row in rows)
        [
          for (final value in row as List)
            decodeSqlValue(const SqliteDialect.withOptions(), value)
        ]
    ]);
  }

  Future<Object?> _driftRequest(String method,
      {Map<String, String> payload = const {}}) async {
    final response = await serviceManager.callServiceExtensionOnMainIsolate(
      'ext.drift.database',
      args: {
        'action': method,
        'db': db.id.toString(),
        ...payload,
      },
    );

    return response.json!['r'];
  }

  Future<void> close() async {
    await _tableUpdates.close();
  }

  static Future<RemoteDatabase> resolve(
    TrackedDatabase database,
    EvalOnDartLibrary eval,
    Disposable isAlive,
  ) async {
    final stringVal = await eval.evalInstance(
      'describe(db)',
      isAlive: isAlive,
      scope: {'db': database.database.id!},
    );
    final value = await eval.service
        .retrieveFullStringValue(eval.isolateRef!.id!, stringVal);

    final description = DatabaseDescription.fromJson(json.decode(value!));

    return RemoteDatabase(db: database, description: description);
  }

  static final _logger = Logger('RemoteDatabase');
}

/// Pretends to be a [GeneratedDatabase] by mirroring the schema from the
/// description obtained by a [RemoteDatabase] and forwarding queries.
final class RemoteDatabaseAsDatabase extends GeneratedDatabase {
  final RemoteDatabase database;

  @override
  final DatabaseSchema schema = DatabaseSchema([]);

  @override
  int get schemaVersion => 1;

  RemoteDatabaseAsDatabase(this.database)
      : super(DriftConnection(
          dialect: SqliteDialect.new,
          openConnection: (_) async => RemoteSession(database),
          streamQueries: RemoteStreamQueries(database),
        )) {
    for (final entry in database.description.entities) {
      final parsed = switch (entry.type) {
        'table' => VersionedTable(
            columns: [
              for (final column in entry.columns ?? const <ColumnDescription>[])
                column.columnIn,
            ],
            entityName: entry.name,
            isStrict: false,
            tableConstraints: const [],
            withoutRowId: false,
          ),
        'view' => VersionedView(
            columns: [
              for (final column in entry.columns ?? const <ColumnDescription>[])
                column.columnIn,
            ],
            entityName: entry.name,
            createViewStmt: '',
          ),
        _ => null,
      };

      if (parsed != null) {
        schema.entities.add(parsed as DatabaseSchemaEntity);
      }
    }
  }
}

final class RemoteSession implements DriftSession {
  final RemoteDatabase remote;

  RemoteSession(this.remote);

  @override
  Future<void> close() async {}

  @override
  Future<void> get closed => Completer().future;

  @override
  bool get isClosed => false;

  @override
  DriftSessionWithInternalLocks? get locks => null;

  @override
  PersistentSchemaVersion? get persistentSchemaVersion => null;

  @override
  Object? get tag => null;

  @override
  DriftTransactionSession? get transaction => null;

  @override
  DriftTransactionParent? get transactionParent => null;

  @override
  Future<QueryResult> execute(StatementInfo statement, {AbortToken? abort}) {
    // TODO: implement execute
    throw UnimplementedError();
  }

  @override
  Future<List<QueryResult>> executeBatch(StatementBatch batch,
      {AbortToken? abort}) {
    throw UnimplementedError();
  }
}

// ignore: invalid_use_of_internal_member
final class RemoteStreamQueries extends StreamQueryStore {
  final RemoteDatabase remote;
  final StreamController<Set<TableUpdate>> _tableUpdates =
      StreamController.broadcast(sync: true);

  RemoteStreamQueries(this.remote) {
    remote.tableUpdates.forEach((update) {
      _logger.fine('Received update notification: $update.');

      _tableUpdates.add(update.toSet());
    });
  }

  @override
  Stream<Set<TableUpdate>> updatesForSync(TableUpdateQuery query) {
    return _tableUpdates.stream
        .map((e) => e.where(query.matches).toSet())
        .where((e) => e.isNotEmpty);
  }

  @override
  void handleTableUpdates(Set<TableUpdate> updates) {
    if (isShuttingDown) return;
    _tableUpdates.add(updates);
  }

  static final _logger = Logger('RemoteStreamQueries');
}

extension on ColumnDescription {
  TableColumn columnIn() {
    return TableColumn(
      name: name,
      sqlType: type.builtin ?? _FakeCustomType(type.sqlTypeName!),
    );
  }
}

final class _FakeCustomType extends PhysicalSqlType implements SqlType {
  final String sqlName;

  _FakeCustomType(this.sqlName);

  @override
  Object dartValue(Object databaseValue) => databaseValue;

  @override
  String sqlLiteral(Object value) => value.toString();

  @override
  Object? sqlParameter(Object? value) => value;

  @override
  String get typeName => sqlName;
}
