import 'dart:typed_data';

import 'package:drift3_preview/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:test/test.dart';

import '../../test_utils.dart';

void main() {
  test('maps the variable to sql', () {
    final variable = Variable(
      DateTime.fromMillisecondsSinceEpoch(1551297563000),
    );
    expect(
      variable,
      generatesWithDialect(
        '?1',
        dialect: SqliteDialect.withOptions(
          options: SqliteOptions(storeDateTimesAsText: false),
        ),
        variables: [1551297563],
      ),
    );
  });

  test('distinguishes equal numeric values of different SQL types', () {
    expect(const Variable<int>(1), isNot(const Variable<double>(1.0)));
    expect(const Literal<int>(1), isNot(const Literal<double>(1.0)));
  });

  test('distinguishes 1 and 1.0 with the same SQL type', () {
    const one = Variable<num>(1, _NumType());
    const oneDouble = Variable<num>(1.0, _NumType());
    expect(one, isNot(oneDouble));
    expect(one.equalsExp(oneDouble), generates('?1 = ?2', [1, 1.0]));
  });

  test('gives nulls of different types their own parameters', () {
    expect(
      Variable<int>(null).equalsExp(Variable<String>(null).cast<int>()),
      generates('?1 = CAST(?2 AS INTEGER)', [null, null]),
    );
  });

  test('maps null to null', () {
    expect(Variable<Object>(null), generates('?1', [null]));
  });

  test('can infer type by value', () {
    expect(Variable('hello').sqlType, SqlType.text);
    expect(Variable(123).sqlType, SqlType.int);
    expect(Variable(BigInt.one).sqlType, SqlType.int64);
    expect(Variable(1.23).sqlType, SqlType.double);
    expect(Variable(Uint8List(1)).sqlType, SqlType.byteArray);
    expect(Variable(true).sqlType, SqlType.bool);
    expect(Variable(DateTime.now()).sqlType, SqlType.dateTime);
    expect(Variable(DatabaseJson({'foo': 'bar'})).sqlType, SqlType.json);
  });

  group('can write variables with wrong type parameter', () {
    test('true', () {
      expect(const Variable<Object>(true), generates('?1', [1]));
    });
    test('false', () {
      expect(const Variable<Object>(false), generates('?1', [0]));
    });

    test('string', () {
      expect(const Variable<Object>('hi'), generates('?1', ['hi']));
    });

    test('int', () {
      expect(const Variable<Object>(123), generates('?1', [123]));
    });

    test('big int', () {
      expect(Variable(BigInt.from(123)), generates('?1', [BigInt.from(123)]));
    });

    test('date time', () {
      const stamp = 12345678;
      final dateTime = DateTime.fromMillisecondsSinceEpoch(stamp * 1000);
      expect(
        Variable(dateTime),
        generatesWithDialect(
          '?1',
          dialect: SqliteDialect.withOptions(
            options: SqliteOptions(storeDateTimesAsText: false),
          ),
          variables: [stamp],
        ),
      );
    });

    test('blob', () {
      final data = Uint8List.fromList([1, 2, 3]);
      expect(Variable(data), generates('?1', [data]));
    });

    test('double', () {
      expect(const Variable(12.3), generates('?1', [12.3]));
    });
  });

  test('writes constants when variables are not supported', () {
    const variable = Variable("hello world'");
    final stmt = const SqliteDialect.withOptions().createCompiler();
    stmt.statement.supportsVariables = false;

    variable.compileWith(stmt);

    expect(stmt.statement.buffer.toString(), "'hello world'''");
  });
}

final class _NumType extends PhysicalSqlType<num> {
  const _NumType();

  @override
  String get typeName => 'NUMERIC';

  @override
  Object? sqlParameter(num? value) => value;

  @override
  String sqlLiteral(num value) => '$value';

  @override
  num dartValue(Object databaseValue) => databaseValue as num;
}
