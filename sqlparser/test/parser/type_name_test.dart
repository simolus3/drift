import 'package:sqlparser/sqlparser.dart';
import 'package:sqlparser/utils/node_to_text.dart';
import 'package:test/test.dart';

void main() {
  final engine = SqlEngine();

  const types = [
    'DOUBLE PRECISION',
    'UNSIGNED BIG INT',
    'VARYING CHARACTER(255)',
    'DECIMAL(10, -2)',
  ];

  for (final type in types) {
    test('parses $type', () {
      for (final sql in [
        'SELECT CAST(a AS $type) FROM t',
        'CREATE TABLE t(a $type NOT NULL)',
      ]) {
        final result = engine.parse(ParserEntrypoint.statement, sql);

        expect(result.errors, isEmpty, reason: sql);
        expect(result.rootNode.toSql(), sql);
      }
    });
  }

  test('does not read constraints as part of the type name', () {
    for (final constraint in [
      'GENERATED ALWAYS AS (1)',
      'AS (1) STORED',
      'CONSTRAINT c UNIQUE',
      'PRIMARY KEY AUTOINCREMENT',
      'COLLATE nocase',
      'MAPPED BY `const Converter()`',
      'JSON KEY foo',
    ]) {
      final sql = 'CREATE TABLE t (a BIG INT $constraint)';
      final result = SqlEngine(
        EngineOptions(driftOptions: const DriftSqlOptions()),
      ).parse(ParserEntrypoint.statement, sql);

      expect(result.errors, isEmpty, reason: sql);
      final table = result.rootNode as CreateTableStatement;
      expect(table.columns.single.typeName, 'BIG INT', reason: sql);
    }
  });

  test('keeps an alias without AS after a :: cast', () {
    final result = SqlEngine(
      EngineOptions(supportPostgresCasts: true),
    ).parse(ParserEntrypoint.statement, 'SELECT a::text name FROM t');

    expect(result.errors, isEmpty);
    final column =
        (result.rootNode as SelectStatement).columns.single
            as ExpressionResultColumn;
    expect(column.as?.name, 'name');
    expect((column.expression as CastExpression).typeName, 'text');
  });
}
