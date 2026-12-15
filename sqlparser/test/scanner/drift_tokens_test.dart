import 'package:sqlparser/sqlparser.dart';
import 'package:test/test.dart';

import 'utils.dart';

void main() {
  test('parses drift specific tokens', () {
    const part = 'c INTEGER MAPPED BY `const Mapper()` NOT NULL **';
    final tokens = scan(part, scanDriftTokens: true);

    expect(tokens.map((t) => t.type), [
      TokenType.identifier, // c
      TokenType.identifier, // INTEGER
      TokenType.mapped,
      TokenType.by,
      TokenType.inlineDart, // `const Mapper()`
      TokenType.not,
      TokenType.$null,
      TokenType.doubleStar,
      TokenType.eof,
    ]);

    expect(
      tokens.whereType<InlineDartToken>().single.dartCode,
      'const Mapper()',
    );
  });

  test('unterminated dart', () {
    final (_, errors) = scanWithErrors(
      '`unterminated dart',
      scanDriftTokens: true,
    );
    expect(errors, isNotEmpty);
  });
}
