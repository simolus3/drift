import 'package:sqlparser/src/reader/tokenizer/scanner.dart';
import 'package:sqlparser/src/reader/tokenizer/token_source.dart';
import 'package:test/test.dart';

import '../parser/utils.dart';

List<Token> scan(
  String source, {
  bool scanDriftTokens = false,
  bool scanDoubleColonTokens = false,
}) {
  final (tokens, errors) = scanWithErrors(
    source,
    scanDriftTokens: scanDriftTokens,
    scanDoubleColonTokens: scanDoubleColonTokens,
  );
  expect(errors, isEmpty);
  return tokens;
}

(List<Token>, List<TokenizerError>) scanWithErrors(
  String source, {
  bool scanDriftTokens = false,
  bool scanDoubleColonTokens = false,
}) {
  final scanner = Scanner(
    fakeSpan(source),
    scanDriftTokens: scanDriftTokens,
    scanDoubleColonTokens: scanDoubleColonTokens,
  );
  final tokenSource = TokenSource(scanner);

  while (tokenSource.consume().type != .eof) {
    // Keep reading tokens
  }

  return (tokenSource.tokens, scanner.errors);
}
