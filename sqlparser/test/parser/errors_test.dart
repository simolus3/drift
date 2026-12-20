import 'package:sqlparser/sqlparser.dart';
import 'package:sqlparser/src/utils/ast_equality.dart';
import 'package:test/test.dart';

import 'utils.dart';

void main() {
  test('WITH without following statement', () {
    expectError('WITH foo AS (SELECT * FROM bar)', [
      isParsingError(message: contains('to follow this WITH clause')),
    ]);
  });

  test('CREATE without following statement', () {
    expectError('CREATE', [
      isParsingError(message: contains('after the CREATE keyword')),
    ]);

    expectError('create from table_name', [
      isParsingError(message: contains('after the CREATE keyword')),
    ]);
  });

  group('when using keywords', () {
    test('for function calls', () {
      expectError('SELECT 1, replace(a, b, c);', [
        isParsingError(
          message: contains('Did you mean to call a function?'),
          span: 'replace',
        ),
      ]);
    });

    test('as identifiers', () {
      expectError('SELECT * FROM foo WHERE group;', [
        isParsingError(
          message: contains('Did you mean to use it as a column?'),
          span: 'group',
        ),
      ]);

      expectError('CREATE TABLE x (table TEXT NOT NULL, foo INTEGER);', [
        isParsingError(
          message:
              'Expected a column name (got keyword TABLE, try wrapping it in double quotes to escape it).',
          span: 'table',
        ),
      ]);
    });

    test('recovers from invalid comma after table reference', () {
      expectError('SELECT * FROM table_name,', [
        isParsingError(
          message: 'Expected a table name or a nested select statement',
        ),
      ]);
    });
  });

  test('missing result columns', () {
    final parsed = SqlEngine().parse(
      ParserEntrypoint.statement,
      'SELECT   FROM users;',
    );

    enforceEqual(
      parsed.rootNode,
      SelectStatement(columns: [], from: TableReference('users')),
    );
    expect(parsed.errors, [
      isParsingError(message: 'Expected a result column here.', span: 'FROM'),
    ]);
  });

  test('cast syntax errors', () {
    // Part of https://github.com/simolus3/drift/issues/3911, we used to crash.
    expectError("SELECT CAST(1 AS 'text')", [
      isParsingError(
        message: contains('closing parenthesis here'),
        span: "'text'",
      ),
    ]);
  });

  group('does not crash', () {
    // Found by fuzzing, https://github.com/simolus3/drift/issues/3912

    test('for CREATE UNIQUE without INDEX', () {
      expectError('CREATE UNIQUE TABLE x (a)', [
        isParsingError(message: 'Expected INDEX keyword here', span: 'TABLE'),
      ]);

      expectError(
        'cReAtE uNiQuE table x using x((transaCtIoN-))',
        contains(isParsingError(message: 'Expected INDEX keyword here')),
      );
    });

    test('for an upsert clause without an action', () {
      expectError('INSERT INTO x VALUES (1) ON CONFLICT DO;', [
        isParsingError(
          message: 'Expected NOTHING or UPDATE SET after DO',
          span: ';',
        ),
      ]);

      expectError(
        'rePlAcE into x sElEcT*on conFlIcT(0e0_0-null)do%',
        contains(
          isParsingError(message: 'Expected NOTHING or UPDATE SET after DO'),
        ),
      );
    });

    test('for a variable index that does not fit into an int', () {
      expectError(
        'SELECT ?99999999999999999999',
        contains(isParsingError(message: 'Variable index too big')),
      );

      expectError(
        'CREATE VIRTUAL TABLE t USING m(?99999999999999999999)',
        contains(isParsingError(message: 'Variable index too big')),
      );
    });
  });

  test('oversized hex literals', () {
    expectError('SELECT 0x10000000000000000', [
      isParsingError(
        message: 'Hex literal too big',
        span: '0x10000000000000000',
      ),
    ]);

    expectError('ALTER TABLE foo ADD bar X(0x10000000000000000)', []);
  });
}

void expectError(String sql, errorsMatcher) {
  final parsed = SqlEngine().parse(ParserEntrypoint.statement, sql);

  expect(parsed.errors, errorsMatcher);
}
