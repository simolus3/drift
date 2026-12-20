/// An `sqflite`-based implementation for the drift database packages.
///
/// The [SqfliteSession] class can be used as a drift database
/// implementation based on the `sqflite` package.
library;

import 'dart:async';

import 'package:drift/drift.dart';
import 'package:sqflite_common/sqflite.dart' as s;

/// A [DriftSession] backed by an opened [s.Database].
///
/// This will close the database when closed.
///
/// ## Example
///
/// To build a [DriftConnection] (the class expected by a drift database
/// constructor) with this, first open the database using `sqflite` and then
/// construct a [SqfliteSession]:
///
/// ```dart
/// import 'package:drift/drift.dart';
/// import 'package:drift_sqflite/drift_sqflite.dart';
/// import 'package:drift_sqlite/drift_sqlite.dart';
/// import 'package:path/path.dart';
/// import 'package:sqflite/sqflite.dart';
///
/// DriftConnection executorWithSqflite() {
///   return DriftConnection(
///     dialect: SqliteDialect.new,
///     openConnection: (_) async {
///       final path = join(await getDatabasesPath(), 'app.db');
///       final db = await openDatabase(path);
///
///       return SqfliteSession(db);
///     },
///   );
/// }
/// ```
final class SqfliteSession implements DriftSession {
  final s.Database _db;
  final Completer<void> _closed = Completer();

  SqfliteSession(this._db);

  @override
  DriftTransactionSession? get transaction => null;

  @override
  DriftTransactionParent? get transactionParent => null;

  @override
  Object? get tag => null;

  @override
  DriftSessionWithInternalLocks? get locks => null;

  @override
  PersistentSchemaVersion? get persistentSchemaVersion =>
      _SqfliteVersionDelegate(_db);

  @override
  bool get isClosed => _closed.isCompleted;

  @override
  Future<void> close() {
    if (!_closed.isCompleted) _closed.complete(_db.close());
    return closed;
  }

  @override
  Future<void> get closed => _closed.future;

  @override
  Future<QueryResult> execute(
    StatementInfo statement, {
    AbortToken? abort,
  }) async {
    if (statement.needsResultSet) {
      final rows = await _db.rawQuery(statement.sql, statement.variables);
      return QueryResult(resultSet: _mapResults(rows));
    }

    int? lastInsertRowId;
    int? affectedRows;

    switch (statement.expectedWrites.singleOrNull?.kind) {
      case UpdateKind.insert:
        lastInsertRowId = await _db.rawInsert(
          statement.sql,
          statement.variables,
        );
      default:
        affectedRows = await _db.rawUpdate(statement.sql, statement.variables);
    }

    return QueryResult(
      resultSet: null,
      lastInsertRowId: lastInsertRowId,
      affectedRows: affectedRows,
    );
  }

  @override
  Future<List<QueryResult>> executeBatch(
    StatementBatch batch, {
    AbortToken? abort,
  }) async {
    final raw = _db.batch();
    var needsResult = false;

    for (final arg in batch.statements) {
      final sql = arg.info.sql;
      final variables = arg.info.variables;

      if (arg.info.needsResultSet) {
        raw.rawQuery(sql, variables);
        needsResult = true;
      } else {
        raw.rawUpdate(sql, variables);
      }
    }

    final results = await raw.apply(noResult: !needsResult);
    return [
      for (final (i, stmt) in batch.statements.indexed)
        if (i < results.length && stmt.info.needsResultSet)
          QueryResult(
            resultSet: _mapResults(results[i] as List<Map<String, Object?>>),
          )
        else
          QueryResult(resultSet: null),
    ];
  }
}

class _SqfliteVersionDelegate implements PersistentSchemaVersion {
  final s.Database _db;

  _SqfliteVersionDelegate(this._db);

  @override
  Future<int> get schemaVersion async {
    final result = await _db.rawQuery('PRAGMA user_version;');
    return result.single.values.first as int;
  }

  @override
  Future<void> writeSchemaVersion(int version) async {
    await _db.rawUpdate('PRAGMA user_version = $version;');
  }
}

RawResultSet _mapResults(List<Map<String, Object?>> rows) {
  if (rows.isEmpty) {
    return RawResultSet.fromRows(columnNames: const [], rows: const []);
  }

  final columnNames = rows[0].keys.toList();
  return _MapResultSet(columnNames: columnNames, rows: rows);
}

final class _MapResultSet extends RawResultSet {
  final List<Map<String, Object?>> rows;

  _MapResultSet({required super.columnNames, required this.rows});

  @override
  int get length => rows.length;

  @override
  RawRow operator [](int index) => rows[index].values.toList();
}
