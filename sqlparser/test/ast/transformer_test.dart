import 'package:sqlparser/sqlparser.dart';
import 'package:test/test.dart';

class _IdentityTransformer extends Transformer<void> {}

void main() {
  test('transforms nodes without their optional children', () {
    final engine = SqlEngine();

    for (final sql in [
      'UPDATE a SET b = 1',
      'CREATE TABLE a (b REFERENCES c (d))',
    ]) {
      final root = engine.parse(ParserEntrypoint.statement, sql).rootNode;
      expect(_IdentityTransformer().transform(root, null), same(root));
    }
  });
}
