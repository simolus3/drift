import 'package:drift/drift.dart';
import 'package:test/test.dart';

import '../../test_utils/test_utils.dart';

void main() {
  const a = CustomExpression(
    'a',
    customType: _NegatedIntType(),
    precedence: Precedence.primary,
  );

  test('equals', () {
    expect(a.equals(123), generates('a = ?', [-123]));
  });

  test('is', () {
    expect(a.isValue(42), generates('a IS ?', [-42]));
    expect(a.isNotValue(42), generates('a IS NOT ?', [-42]));

    expect(a.isIn([1, 2, 3]), generates('a IN (?, ?, ?)', [-1, -2, -3]));
    expect(a.isNotIn([1, 2, 3]), generates('a NOT IN (?, ?, ?)', [-1, -2, -3]));
  });

  test('is and in for custom date time types', () {
    // These should not be wrapped in julianday, which can't parse the values.
    const date = CustomExpression(
      'a',
      customType: _UnixMillisType(),
      precedence: Precedence.primary,
    );
    const builtinDate = CustomExpression<DateTime>(
      'b',
      precedence: Precedence.primary,
    );
    final value = DateTime.fromMillisecondsSinceEpoch(1234);

    Matcher generatesSql(String sql, [List<Object?> variables = const []]) {
      return generatesWithOptions(
        sql,
        variables: variables,
        options: const DriftDatabaseOptions(storeDateTimeAsText: true),
      );
    }

    expect(date.isValue(value), generatesSql('a IS ?', [1234]));
    expect(date.isNotValue(value), generatesSql('a IS NOT ?', [1234]));
    expect(date.isExp(date), generatesSql('a IS a'));
    expect(date.isNotExp(date), generatesSql('a IS NOT a'));

    expect(date.isIn([value]), generatesSql('a IN (?)', [1234]));
    expect(date.isNotIn([value]), generatesSql('a NOT IN (?)', [1234]));
    expect(date.isInExp([builtinDate]), generatesSql('a IN (b)'));
    expect(builtinDate.isInExp([date]), generatesSql('b IN (a)'));
  });

  test('comparison', () {
    expect(a.isSmallerThanValue(42), generates('a < ?', [-42]));
    expect(a.isSmallerOrEqualValue(42), generates('a <= ?', [-42]));

    expect(a.isBiggerThanValue(42), generates('a > ?', [-42]));
    expect(a.isBiggerOrEqualValue(42), generates('a >= ?', [-42]));

    expect(
      a.isBetweenValues(12, 24),
      generates('a BETWEEN ? AND ?', [-12, -24]),
    );
    expect(
      a.isBetweenValues(12, 24, not: true),
      generates('a NOT BETWEEN ? AND ?', [-12, -24]),
    );
  });

  test('cast', () {
    expect(
      Variable.withInt(10).cast<int>(const _NegatedIntType()),
      generates('CAST(? AS custom_int)', [10]),
    );
  });

  test('dartCast', () {
    final exp = Variable.withInt(
      10,
    ).dartCast<int>(customType: const _NegatedIntType());

    expect(exp, generates('?', [10]));
    expect(exp.driftSqlType, isA<_NegatedIntType>());
  });

  test('also supports dialect-aware types', () {
    const b = CustomExpression(
      'b',
      customType: DialectAwareSqlType<int>.via(
        fallback: _NegatedIntType(),
        overrides: {SqlDialect.postgres: DriftSqlType.int},
      ),
      precedence: Precedence.primary,
    );

    expect(b.equals(3), generates('b = ?', [-3]));
    expect(
      b.equals(3),
      generatesWithOptions(
        'b = \$1',
        variables: [3],
        dialect: SqlDialect.postgres,
      ),
    );
  });
}

class _NegatedIntType implements CustomSqlType<int> {
  const _NegatedIntType();

  @override
  String mapToSqlLiteral(int dartValue) {
    return '-$dartValue';
  }

  @override
  Object mapToSqlParameter(int dartValue) {
    return -dartValue;
  }

  @override
  int read(Object fromSql) {
    return -(fromSql as int);
  }

  @override
  String sqlTypeName(GenerationContext context) {
    return 'custom_int';
  }
}

class _UnixMillisType implements CustomSqlType<DateTime> {
  const _UnixMillisType();

  @override
  String mapToSqlLiteral(DateTime dartValue) {
    return dartValue.millisecondsSinceEpoch.toString();
  }

  @override
  Object mapToSqlParameter(DateTime dartValue) {
    return dartValue.millisecondsSinceEpoch;
  }

  @override
  DateTime read(Object fromSql) {
    return DateTime.fromMillisecondsSinceEpoch(fromSql as int);
  }

  @override
  String sqlTypeName(GenerationContext context) {
    return 'INTEGER';
  }
}
