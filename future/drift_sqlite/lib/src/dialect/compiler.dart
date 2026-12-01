import 'package:drift3_preview/drift.dart';
import 'package:meta/meta.dart';

import 'dialect.dart';
import 'statements.dart';
import 'table_valued_function.dart';
import 'types.dart';

@internal
final class SqliteCompiler extends StatementCompiler {
  @override
  final SqliteDialect dialect;

  SqliteCompiler(this.dialect);

  @override
  void addPositionalVariable(int index) {
    statement.buffer
      ..write('?')
      ..write(index);
  }

  @override
  void addTableModifiers(CreateTableStatement stmt) {
    final table = stmt.entity;
    final options = [
      if (table.withoutRowId) 'WITHOUT ROWID',
      if (table.isStrict) 'STRICT',
    ].join(', ');

    if (options.isNotEmpty) {
      statement.buffer
        ..write(' ')
        ..write(options);
    }
  }

  @override
  void addCastExpression(CastExpression expr) {
    final type = expr.sqlType.resolveIn(dialect);
    if (type is AnyType) {
      return expr.inner.compileWith(this);
    } else {
      return super.addCastExpression(expr);
    }
  }

  bool _needsToMakeDateTimeComparable(Expression inner) {
    if (!dialect.options.storeDateTimesAsText) {
      // We store timestamps which can be compared directly
      return false;
    }

    final type = inner.sqlType.resolveIn(dialect);
    return type is DateTimeType;
  }

  Expression<double> _makeDateTimeComparable(Expression inner) {
    // When we're storing date time values as text, comparison operators need to
    // use the julianday() format to be comparable.
    return FunctionCallExpression('julianday', [inner]);
  }

  @override
  void addBinaryExpression(BinaryExpression<Object> expr) {
    if (expr.precedence == Precedence.comparison &&
        _needsToMakeDateTimeComparable(expr.left)) {
      return super.addBinaryExpression(
        BinaryExpression(
          _makeDateTimeComparable(expr.left),
          expr.operator,
          _makeDateTimeComparable(expr.right),
        ),
      );
    }

    super.addBinaryExpression(expr);
  }

  @override
  void addBetweenExpression(BetweenExpression expression) {
    if (_needsToMakeDateTimeComparable(expression.target)) {
      return super.addBetweenExpression(
        _makeDateTimeComparable(expression.target).isBetween(
          _makeDateTimeComparable(expression.lower),
          _makeDateTimeComparable(expression.higher),
          not: expression.not,
        ),
      );
    }

    super.addBetweenExpression(expression);
  }

  @override
  void addCurrentDateOrTimeExpression(CurrentDateOrTimeExpression e) {
    if (!dialect.options.storeDateTimesAsText) {
      final literal = e.includeTime ? 'CURRENT_TIMESTAMP' : 'CURRENT_TIME';
      statement.buffer.write("CAST(strftime('%s',$literal) AS INTEGER)");
    } else {
      return super.addCurrentDateOrTimeExpression(e);
    }
  }

  @override
  void addUnixTimestampToDateTime(UnixTimestampToDateTime e) {
    if (dialect.options.storeDateTimesAsText) {
      FunctionCallExpression('datetime', [
        e.timestamp,
        Literal<String>('unixepoch'),
      ]).compileWith(this);
    } else {
      // We're already using unix timestamps as our representation for dates.
      e.timestamp.compileWith(this);
    }
  }

  @override
  void addDateExtractionOperator(DateExtractionOperator<Object> e) {
    final storingAsText = dialect.options.storeDateTimesAsText;
    if (e.field == DateExtractionField.unixepoch) {
      if (storingAsText) {
        return FunctionCallExpression('UNIXEPOCH', [e.value]).compileWith(this);
      } else {
        // Already represented as the target value
        return e.value.compileWith(this);
      }
    }

    const simpleOperators = {
      DateExtractionField.year: '%Y',
      DateExtractionField.month: '%m',
      DateExtractionField.day: '%d',
      DateExtractionField.hour: '%H',
      DateExtractionField.minute: '%M',
      DateExtractionField.second: '%S',
    };

    if (simpleOperators[e.field] case final operator?) {
      statement.buffer.write("CAST(strftime('$operator', ");
      e.value.compileWith(this);

      if (!storingAsText) {
        statement.buffer.write(", 'unixepoch'");
      }
      statement.buffer.write(') AS INTEGER)');
      return;
    }

    const functionNames = {
      DateExtractionField.date: 'DATE',
      DateExtractionField.time: 'TIME',
      DateExtractionField.datetime: 'DATETIME',
      DateExtractionField.julianday: 'JULIANDAY',
    };

    if (functionNames[e.field] case final function?) {
      return FunctionCallExpression(function, [
        e.value,
        if (!storingAsText) const Literal<String>('unixepoch'),
      ]).compileWith(this);
    }

    throw UnsupportedError('Operator ${e.field}');
  }

  @override
  void addInsertStatementMode(InsertStatement insert) {
    final mode =
        insert.dialectSpecificOptions[insertModeKey] ?? InsertMode.insert;
    statement.buffer
      ..write(_insertKeywords[mode])
      ..write(' INTO');
  }

  void addTableValuedFunction(TableValuedFunction function) {
    statement.buffer
      ..write(function.functionName)
      ..write('(');

    var first = true;
    for (final argument in function.arguments) {
      if (!first) {
        statement.comma();
      }

      argument.compileWith(this);
      first = false;
    }

    statement.buffer.write(')');
  }

  @override
  void addDialectSpecificDefaultColumnConstraints(TableColumn<Object> column) {
    if (column.sqlType == SqlType.bool) {
      statement.buffer.write(' CHECK (');
      addReference(column.name);
      statement.buffer.write(' IN (0, 1))');
    }
  }
}

/// The key used for [DialectSpecificComponent.dialectSpecificOptions] to set
/// the [InsertMode] on [InsertStatement]s.
@internal
const insertModeKey = Symbol('drift.dialect.sqlite3.insert.mode');

const _insertKeywords = <InsertMode, String>{
  InsertMode.insert: 'INSERT',
  InsertMode.replace: 'REPLACE',
  InsertMode.insertOrReplace: 'INSERT OR REPLACE',
  InsertMode.insertOrRollback: 'INSERT OR ROLLBACK',
  InsertMode.insertOrAbort: 'INSERT OR ABORT',
  InsertMode.insertOrFail: 'INSERT OR FAIL',
  InsertMode.insertOrIgnore: 'INSERT OR IGNORE',
};
