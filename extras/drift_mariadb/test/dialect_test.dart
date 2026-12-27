import 'dart:typed_data';

import 'package:drift3_preview/drift.dart';
import 'package:drift_mariadb/drift_mariadb.dart';
import 'package:test/test.dart';

void main() {
  test('uses MariaDB cast targets for bound values', () {
    final dialect = MariaDbDialect({});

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

  test('string escaping', () {
    const regular = MariaDbDialect.withOptions(
      MariaDbDialectOptions(backslashEscapes: true),
    );
    const noBackslashEscapes = MariaDbDialect.withOptions(
      MariaDbDialectOptions(backslashEscapes: false),
    );

    void verify<T extends Object>(
      SqlType<T> type,
      T input,
      String reg,
      String noEscapes,
    ) {
      expect(type.resolveIn(regular).sqlLiteral(input), reg);
      expect(type.resolveIn(noBackslashEscapes).sqlLiteral(input), noEscapes);
    }

    verify(.bool, true, 'true', 'true');
    verify(.text, 'Hello world', "'Hello world'", "'Hello world'");
    verify(.text, "let's go!", "'let''s go!'", "'let''s go!'");
    verify(
      .text,
      r"escaped line \n",
      r"'escaped line \\n'",
      r"'escaped line \n'",
    );
    verify(
      .json,
      DatabaseJson({'foo': 'bar'}),
      "'{\"foo\":\"bar\"}'",
      "'{\"foo\":\"bar\"}'",
    );
  });
}
