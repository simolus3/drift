import 'package:sqlparser/sqlparser.dart';
import 'package:sqlparser/src/utils/ast_equality.dart';
import 'package:test/test.dart';

import '../utils.dart';

void main() {
  test('parses group by statements', () {
    final stmt =
        SqlEngine()
                .parse(
                  ParserEntrypoint.statement,
                  "SELECT * FROM test GROUP BY country HAVING country LIKE '%G%'",
                )
                .rootNode
            as SelectStatement;

    enforceHasSpan(stmt);
    return enforceEqual(
      stmt.groupBy!,
      GroupBy(
        by: [Reference(columnName: 'country')],
        having: StringComparisonExpression(
          left: Reference(columnName: 'country'),
          operator: token(TokenType.like),
          right: StringLiteral('%G%'),
        ),
      ),
    );
  });

  test('parses HAVING without GROUP BY', () {
    final stmt =
        SqlEngine()
                .parse(
                  ParserEntrypoint.statement,
                  'SELECT COUNT(*) FROM test HAVING COUNT(*) > 1',
                )
                .rootNode
            as SelectStatement;

    enforceHasSpan(stmt);
    return enforceEqual(
      stmt.groupBy!,
      GroupBy(
        by: [],
        having: BinaryExpression(
          FunctionExpression(
            name: 'COUNT',
            parameters: StarFunctionParameter(),
          ),
          token(TokenType.more),
          NumericLiteral(1),
        ),
      ),
    );
  });
}
