import 'dart:convert';
import 'dart:typed_data';

import 'package:drift3_preview/drift.dart';
import 'package:drift3_preview/internal/common_dialect.dart';
import 'package:meta/meta.dart';

/// Dialect configuration for [MariaDbDialect].
final class MariaDbDialectOptions {
  /// Whether to generate string literals for databases without
  /// `NO_BACKSLASH_ESCAPES` enabled.
  ///
  /// When this is enabled (the default), drift escapes backslashes in string
  /// literals.
  final bool backslashEscapes;

  const MariaDbDialectOptions({this.backslashEscapes = true});
}

/// A [DriftDialect] implementation for MariaDB and MySQL.
final class MariaDbDialect extends DriftDialect {
  final MariaDbDialectOptions _options;

  factory MariaDbDialect(Map<KnownSqlDialect, Object> options) {
    final mariadbOptions =
        options[KnownSqlDialect.mariadb] as MariaDbDialectOptions?;

    return MariaDbDialect.withOptions(
      mariadbOptions ?? const MariaDbDialectOptions(),
    );
  }

  /// @nodoc
  const MariaDbDialect.withOptions([
    this._options = const MariaDbDialectOptions(),
  ]);

  @override
  bool get supportsIndexedParameters => false;

  @override
  StatementCompiler createCompiler() => _MariaDbStatementCompiler(this);

  @override
  PhysicalSqlType<bool> get boolType =>
      const _MySqlType('BOOL', _MySqlType._parseBool, _StringMode.none);

  @override
  PhysicalSqlType<Uint8List> get byteArrayType =>
      const CommonByteArrayType('BLOB');

  @override
  PhysicalSqlType<DateTime> get dateTimeType {
    if (_options.backslashEscapes) {
      return const _DateTimeType(.includingBackslash);
    } else {
      return const _DateTimeType(.sql);
    }
  }

  @override
  PhysicalSqlType<double> get doubleType =>
      const _MySqlType('REAL', double.parse, _StringMode.none);

  @override
  PhysicalSqlType<BigInt> get int64Type =>
      const _MySqlType('INT8', BigInt.parse, _StringMode.none);

  @override
  PhysicalSqlType<int> get intType =>
      const _MySqlType('INT8', int.parse, _StringMode.none);

  @override
  PhysicalSqlType<DatabaseJson> get jsonType {
    if (_options.backslashEscapes) {
      return const _JsonType(.includingBackslash);
    } else {
      return const _JsonType(.sql);
    }
  }

  @override
  KnownSqlDialect? get known => .mariadb;

  @override
  PhysicalSqlType<String> get textType {
    if (_options.backslashEscapes) {
      return const _MySqlType('TEXT', _dbStringToDart, .includingBackslash);
    } else {
      return const CommonTextType();
    }
  }
}

String _dbStringToDart(String a) => a;

@internal
extension InternalMariaDbDialect on MariaDbDialect {
  MariaDbDialectOptions get options => _options;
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
      ..write(name.replaceAll('`', '``'))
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
  final _StringMode stringMode;

  final T Function(String) readValue;

  const _MySqlType(this.typeName, this.readValue, this.stringMode);

  @override
  T dartValue(Object databaseValue) => readValue(databaseValue as String);

  @override
  String sqlLiteral(T value) => stringMode.wrap(value.toString());

  @override
  Object? sqlParameter(T? value) => value;

  static bool _parseBool(String source) {
    return source == '0' ? false : true;
  }
}

enum _StringMode {
  /// Escape MariaDB strings with `NO_BACKSLASH_ESCAPES` disabled (the default).
  ///
  /// Unlike in ASCII SQL, backslashes in string literals need to be escaped
  /// with backslashes.
  includingBackslash,

  /// Backslashes in string literals don't need to be escaped.
  ///
  /// This is the case when `NO_BACKSLASH_ESCAPES` is enabled on the MariaDB
  /// server.
  sql,

  /// For literals that aren't strings.
  none;

  String wrap(String source) {
    switch (this) {
      case _StringMode.includingBackslash:
        final escaped = source.replaceAllMapped(_backslashOrQuote, (match) {
          assert(match.end - match.start == 1);
          // This matches either a backslash or a single quote. Both escape
          // themselves.
          return source.substring(match.start, match.start + 1) * 2;
        });

        return "'$escaped'";
      case _StringMode.sql:
        return const CommonTextType().sqlLiteral(source);
      case _StringMode.none:
        return source;
    }
  }

  static final _backslashOrQuote = RegExp(r"[\\']");
}

final class _JsonType extends _MySqlType<DatabaseJson> {
  const _JsonType(_StringMode mode) : super('JSON', _read, mode);

  @override
  String? sqlParameter(DatabaseJson? value) {
    return value == null ? null : json.encode(value.dartValue);
  }

  @override
  String sqlLiteral(DatabaseJson value) =>
      stringMode.wrap(json.encode(value.dartValue));

  static DatabaseJson _read(String value) => DatabaseJson(json.decode(value));
}

final class _DateTimeType extends _MySqlType<DateTime> {
  const _DateTimeType(_StringMode mode)
    : super('DATETIME', DateTime.parse, mode);
}
