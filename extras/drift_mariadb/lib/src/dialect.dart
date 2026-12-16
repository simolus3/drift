import 'dart:convert';
import 'dart:typed_data';

import 'package:drift3_preview/drift.dart';
import 'package:drift3_preview/internal/common_dialect.dart';

/// A [DriftDialect] implementation for MariaDB and MySQL.
final class MariaDbDialect extends DriftDialect {
  const MariaDbDialect();

  @override
  bool get supportsIndexedParameters => false;

  @override
  StatementCompiler createCompiler() => _MariaDbStatementCompiler(this);

  @override
  PhysicalSqlType<bool> get boolType => const _MySqlType(
    'BOOL',
    _MySqlType._parseBool,
    needsStringLiteral: false,
  );

  @override
  PhysicalSqlType<Uint8List> get byteArrayType =>
      const CommonByteArrayType('BLOB');

  @override
  PhysicalSqlType<DateTime> get dateTimeType => const _DateTimeType();

  @override
  PhysicalSqlType<double> get doubleType =>
      const _MySqlType('REAL', double.parse, needsStringLiteral: false);

  @override
  PhysicalSqlType<BigInt> get int64Type =>
      const _MySqlType('INT8', BigInt.parse);

  @override
  PhysicalSqlType<int> get intType => const _MySqlType('INT8', int.parse);

  @override
  PhysicalSqlType<DatabaseJson> get jsonType => const _JsonType();

  @override
  KnownSqlDialect? get known => .mariadb;

  @override
  PhysicalSqlType<String> get textType => const CommonTextType();
}

final class _MariaDbStatementCompiler extends StatementCompiler {
  @override
  final MariaDbDialect dialect;

  _MariaDbStatementCompiler(this.dialect);

  @override
  void addPositionalVariable(int index) {
    statement.buffer.write('?');
  }

  @override
  void addVariable(Variable<Object> variable) {
    if (!statement.supportsVariables) {
      return addLiteral(Literal(variable.value, variable.sqlType));
    }

    statement.variables.add(variable);
    addPositionalVariable(-1);
  }

  @override
  void addReference(String name) {
    statement.buffer
      ..write('`')
      ..write(name)
      ..write('`');
  }

  @override
  void addColumnPrimaryKeyConstraint(ColumnPrimaryKeyConstraint constraint) {
    statement.buffer.write('PRIMARY KEY');
    if (constraint.isAutoIncrementing) {
      statement.buffer.write(' AUTO_INCREMENT');
    }
  }

  @override
  void addDoUpdate(DoUpdate<Object, GeneratedTable<Object, dynamic>> clause) {
    statement.buffer.write('ON DUPLICATE KEY UPDATE ');
    final table = currentInsertStatement!.table;

    // ignore: invalid_use_of_internal_member
    final updateSet = clause.createInsertable(table).toColumns(false);
    addUpdateValues(updateSet);
  }

  @override
  void addBegin(BeginStatement stmt) {
    if (stmt.depth == 0) {
      statement.buffer.write('START TRANSACTION');
    } else {
      statement.buffer.write('SAVEPOINT s${stmt.depth}');
    }
  }

  @override
  void addCommit(CommitStatement stmt) {
    if (stmt.depth == 0) {
      statement.buffer.write('COMMIT');
    } else {
      statement.buffer.write('RELEASE SAVEPOINT s${stmt.depth}');
    }
  }

  @override
  void addRollback(RollbackStatement stmt) {
    if (stmt.depth == 0) {
      statement.buffer.write('ROLLBACK');
    } else {
      statement.buffer.write('ROLLBACK TO SAVEPOINT s${stmt.depth}');
    }
  }

  @override
  void addCastExpression(CastExpression<Object, Object> expr) {
    writeExpression(expr, () {
      statement.buffer.write('CAST(');
      expressionPrecedence = null; // We're inside of parentheses
      expr.inner.compileWith(this);
      statement.buffer.write(' AS ');
      _castTarget(expr.sqlType.resolveIn(dialect));
      statement.buffer.write(')');
    });
  }

  void _castTarget(PhysicalSqlType type) {
    // MariaDB cast targets are not the same as its type names, see
    // https://mariadb.com/docs/server/reference/sql-functions/string-functions/cast
    if (type == dialect.textType) {
      statement.buffer.write('CHAR');
    } else if (type == dialect.boolType ||
        type == dialect.intType ||
        type == dialect.int64Type) {
      statement.buffer.write('SIGNED');
    } else if (type == dialect.doubleType) {
      statement.buffer.write('DOUBLE');
    } else if (type == dialect.byteArrayType) {
      statement.buffer.write('BINARY');
    } else {
      super.addTypeName(type);
    }
  }

  @override
  void addDateExtractionOperator(DateExtractionOperator<Object> e) {
    throw UnimplementedError(
      "The mariadb dialect doesn't support extracting fields from date times",
    );
  }

  @override
  void addUnixTimestampToDateTime(UnixTimestampToDateTime e) {
    addFunctionCallExpression(
      FunctionCallExpression('FROM_UNIXTIME', [e.timestamp]),
    );
  }
}

final class _MySqlType<T extends Object> extends PhysicalSqlType<T> {
  @override
  final String typeName;
  final bool needsStringLiteral;

  final T Function(String) readValue;

  const _MySqlType(
    this.typeName,
    this.readValue, {
    this.needsStringLiteral = true,
  });

  @override
  T dartValue(Object databaseValue) => readValue(databaseValue as String);

  @override
  String sqlLiteral(T value) {
    final asString = value.toString();
    if (needsStringLiteral) {
      return const CommonTextType().sqlLiteral(asString);
    } else {
      return asString;
    }
  }

  @override
  Object? sqlParameter(T? value) => value;

  static bool _parseBool(String source) {
    return source == '0' ? false : true;
  }
}

final class _JsonType extends _MySqlType<DatabaseJson> {
  const _JsonType() : super('JSON', _read);

  @override
  String? sqlParameter(DatabaseJson? value) {
    return value == null ? null : json.encode(value.dartValue);
  }

  static DatabaseJson _read(String value) => DatabaseJson(json.decode(value));
}

final class _DateTimeType extends _MySqlType<DateTime> {
  const _DateTimeType() : super('DATETIME', DateTime.parse);
}
