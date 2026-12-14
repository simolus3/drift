import 'dart:typed_data';

import 'package:drift3_preview/drift.dart';
import 'package:drift_mariadb/drift_mariadb.dart';
import 'package:test/test.dart';

void main() {
  test('uses MariaDB cast targets for bound values', () {
    const dialect = MariaDbDialect();

    void check<T extends Object>(T? value, String target) {
      final compiler = dialect.createCompiler();
      Variable<T>(value).cast<T>().compileWith(compiler);
      expect(compiler.statement.buffer.toString(), 'CAST(? AS $target)');
      expect(compiler.statement.variables.single.value, value);
    }

    check<String>(null, 'CHAR');
    check('foo bar', 'CHAR');
    check(true, 'SIGNED');
    check(-42, 'SIGNED');
    check(BigInt.one, 'SIGNED');
    check(3.14, 'DOUBLE');
    check<Uint8List>(null, 'BINARY');
    check(DateTime(2026), 'DATETIME');
  });

  test('binds bytes without stringifying the list', () {
    final compiler = const MariaDbDialect().createCompiler();
    Variable(
      Uint8List.fromList([0, 128, 255]),
    ).cast<Uint8List>().compileWith(compiler);
    expect(
      compiler.statement.buffer.toString(),
      'CAST(FROM_BASE64(?) AS BINARY)',
    );
    expect(compiler.statement.toStatementInfo().variables, ['AID/']);
  });

  test('maps numeric values to and from mysql_client strings', () {
    const dialect = MariaDbDialect();
    expect(dialect.boolType.sqlParameter(true), '1');
    expect(dialect.boolType.sqlParameter(false), '0');
    expect(dialect.doubleType.dartValue('3.14'), 3.14);
    expect(
      dialect.int64Type.dartValue('9007199254740993'),
      BigInt.parse('9007199254740993'),
    );
  });
}
