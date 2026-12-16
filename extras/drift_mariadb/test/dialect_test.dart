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
}
