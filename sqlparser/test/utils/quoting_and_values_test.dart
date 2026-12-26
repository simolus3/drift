import 'package:sqlparser/sqlparser.dart';
import 'package:sqlparser/utils/node_to_text.dart';
import 'package:test/test.dart';

void main() {
  final engine = SqlEngine();

  String format(String sql) {
    final result = engine.parse(ParserEntrypoint.statement, sql);
    expect(result.errors, isEmpty);
    return result.rootNode.toSql();
  }

  test('keeps doubled quotes in quoted identifiers', () {
    expect(format('SELECT "a""b" FROM t'), 'SELECT "a""b" FROM t');
    expect(format('SELECT `a``b` FROM t'), 'SELECT "a`b" FROM t');
    expect(format('SELECT 1 AS "a""b"'), 'SELECT 1 AS "a""b"');
  });

  test('keeps the schema of table valued functions', () {
    const sql = "SELECT body FROM aux.docs('hello')";
    expect(format(sql), sql);
  });

  test('keeps a WITH clause before VALUES', () {
    const sql = 'WITH c (x) AS (SELECT 1) VALUES ((SELECT x FROM c))';
    expect(format(sql), sql);
    expect(engine.analyze(sql).errors, isEmpty);
  });

  test('keeps parentheses around NOT after IS', () {
    expect(
      format('SELECT NULL IS NOT DISTINCT FROM NOT NULL'),
      'SELECT NULL IS (NOT NULL)',
    );
  });
}
