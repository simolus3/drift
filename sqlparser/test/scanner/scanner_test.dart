import 'package:sqlparser/sqlparser.dart';
import 'package:test/test.dart';

import 'utils.dart';

void main() {
  test('parses ** as two tokens when not using drift mode', () {
    final tokens = scan('**');
    expect(
      tokens.map((e) => e.type),
      containsAllInOrder([TokenType.star, TokenType.star]),
    );
  });

  test('throws when seeing an invalid token', () {
    final (token, errors) = scanWithErrors('!');
    expect(errors, isNotEmpty);
  });

  test('scans identifiers with backticks', () {
    expect(
      scan('`SELECT`'),
      contains(
        isA<IdentifierToken>().having(
          (e) => e.identifier,
          'identifier',
          'SELECT',
        ),
      ),
    );
  });

  test('scans identifiers with double quotes', () {
    expect(
      scan('"SELECT"'),
      contains(
        isA<IdentifierToken>().having(
          (e) => e.identifier,
          'identifier',
          'SELECT',
        ),
      ),
    );
  });

  test('scans new tokens for JSON extraction', () {
    expect(scan('- -> ->>'), [
      isA<Token>().having((e) => e.type, 'tokenType', TokenType.minus),
      isA<Token>().having((e) => e.type, 'tokenType', TokenType.dashRangle),
      isA<Token>().having(
        (e) => e.type,
        'tokenType',
        TokenType.dashRangleRangle,
      ),
      isA<Token>().having((e) => e.type, 'tokenType', TokenType.eof),
    ]);
  });

  test('scans unquoted identifiers with non-ASCII characters', () {
    final tokens = SqlEngine().tokenizeString('SELECT اسم FROM جدول');
    expect(tokens.whereType<IdentifierToken>().map((e) => e.identifier), [
      'اسم',
      'جدول',
    ]);

    final parsed = SqlEngine().parse(
      ParserEntrypoint.statement,
      'SELECT اسم FROM جدول WHERE اسم = :الاسم',
    );
    expect(parsed.errors, isEmpty);
  });

  group('reports error message', () {
    test(r'for missing identifier after `$`', () {
      final (_, errors) = scanWithErrors(r'$ order');

      expect(
        errors,
        contains(
          isA<TokenizerError>()
              .having(
                (e) => e.message,
                'message',
                r'Expected identifier after `$`',
              )
              .having((e) => e.location.offset, 'location.offset', 1),
        ),
      );
    });

    test('for missing identifier after `@`', () {
      final (_, errors) = scanWithErrors('@ order');

      expect(
        errors,
        contains(
          isA<TokenizerError>()
              .having(
                (e) => e.message,
                'message',
                r'Expected identifier after `@`',
              )
              .having((e) => e.location.offset, 'location.offset', 1),
        ),
      );
    });
  });

  test('does not crash on non-SQL input', () async {
    // Regression test for https://github.com/simolus3/drift/issues/3273#issuecomment-2468988502
    const badInput = '''
class Screen extends ConsumerStatefulWidget {
  const Screen({super.key});

  @override
  ConsumerState<Screen> createState() => _ScreenState();
}
''';

    final (_, errors) = scanWithErrors(badInput);
    expect(errors, isNotEmpty);

    final parsed = SqlEngine().parse(ParserEntrypoint.statement, badInput);
    expect(parsed.errors, isNotEmpty);
    expect(parsed.rootNode, isA<InvalidStatement>());
  });
}
