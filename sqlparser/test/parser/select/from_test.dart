import 'package:sqlparser/sqlparser.dart';
import 'package:sqlparser/src/utils/ast_equality.dart';
import 'package:test/test.dart';

import '../utils.dart';

void _enforceFrom(SelectStatement stmt, Queryable expected) {
  enforceHasSpan(stmt);
  enforceEqual(stmt.from!, expected);
}

void main() {
  group('from', () {
    test('a simple table', () {
      final stmt = parseStatement('SELECT * FROM tbl') as SelectStatement;

      _enforceFrom(stmt, TableReference('tbl'));
    });

    test('schema name and alias', () {
      final stmt =
          parseStatement('SELECT * FROM main.tbl foo') as SelectStatement;
      _enforceFrom(
        stmt,
        TableReference('tbl', schemaName: 'main', as: AliasClause('foo')),
      );
    });

    test('parenthesized table', () {
      final stmt = parseStatement('SELECT * FROM (t)') as SelectStatement;
      _enforceFrom(stmt, TableReference('t'));
    });

    test('single-quoted table names', () {
      final empty = parseStatement("SELECT * FROM ('')") as SelectStatement;
      _enforceFrom(empty, TableReference(''));

      final qualified =
          parseStatement("SELECT * FROM main.'Sam''s table' AS t")
              as SelectStatement;
      _enforceFrom(
        qualified,
        TableReference("Sam's table", schemaName: 'main', as: AliasClause('t')),
      );

      expectParseError("SELECT * FROM x'41'", span: "x'41'");
    });

    test('parenthesized table with an alias', () {
      final stmt = parseStatement('SELECT * FROM (t) AS x') as SelectStatement;
      _enforceFrom(stmt, TableReference('t', as: AliasClause('x')));
    });

    test('parenthesized table with an alias without AS', () {
      final stmt = parseStatement('SELECT * FROM (t) x') as SelectStatement;
      _enforceFrom(stmt, TableReference('t', as: AliasClause('x')));
    });

    test('alias outside the parentheses wins over an inner alias', () {
      final stmt =
          parseStatement('SELECT * FROM (t AS y) x') as SelectStatement;
      _enforceFrom(stmt, TableReference('t', as: AliasClause('x')));
    });

    test('nested parentheses with an alias', () {
      final stmt =
          parseStatement('SELECT * FROM ((t)) AS x') as SelectStatement;
      _enforceFrom(stmt, TableReference('t', as: AliasClause('x')));
    });

    test('unsupported join with alias', () {
      expectParseError(
        'SELECT t1.id FROM (t1, t2) x',
        span: 'x',
        message: contains('AS is not currently supported here'),
      );
    });

    test('parenthesized table-valued function with an alias', () {
      testStatement(
        "SELECT * FROM (json_each('[]')) AS j",
        SelectStatement(
          columns: [StarResultColumn()],
          from: TableValuedFunction(
            'json_each',
            ExprFunctionParameters(parameters: [StringLiteral('[]')]),
            as: AliasClause('j'),
          ),
        ),
      );
    });

    test('parenthesized join', () {
      final stmt =
          parseStatement('SELECT * FROM (t1 JOIN t2) JOIN ((t3))')
              as SelectStatement;
      _enforceFrom(
        stmt,

        JoinClause(
          primary: JoinClause(
            primary: TableReference('t1'),
            joins: [
              Join(operator: JoinOperator(.none), query: TableReference('t2')),
            ],
          ),
          joins: [
            Join(operator: JoinOperator(.none), query: TableReference('t3')),
          ],
        ),
      );
    });

    test('from more than one table', () {
      final stmt =
          parseStatement('SELECT * FROM tbl AS test, table2')
              as SelectStatement;

      _enforceFrom(
        stmt,
        JoinClause(
          primary: TableReference('tbl', as: AliasClause('test')),
          joins: [
            Join(
              operator: JoinOperator.comma(),
              query: TableReference('table2'),
            ),
          ],
        ),
      );
    });

    test('more than one table with ON constraint', () {
      final stmt =
          parseStatement('SELECT * FROM tbl AS test, table2 ON TRUE')
              as SelectStatement;

      _enforceFrom(
        stmt,
        JoinClause(
          primary: TableReference('tbl', as: AliasClause('test')),
          joins: [
            Join(
              operator: JoinOperator.comma(),
              query: TableReference('table2'),
              constraint: OnConstraint(expression: BooleanLiteral(true)),
            ),
          ],
        ),
      );
    });

    test('inner select statements', () {
      final stmt =
          parseStatement(
                'SELECT * FROM table1, (SELECT * FROM table2 WHERE a) as "inner"',
              )
              as SelectStatement;

      _enforceFrom(
        stmt,
        JoinClause(
          primary: TableReference('table1'),
          joins: [
            Join(
              operator: JoinOperator.comma(),
              query: SelectStatementAsSource(
                statement: SelectStatement(
                  columns: [StarResultColumn(null)],
                  from: TableReference('table2'),
                  where: Reference(columnName: 'a'),
                ),
                as: AliasClause('inner'),
              ),
            ),
          ],
        ),
      );
    });

    test('inner compound select statements', () {
      final stmt =
          parseStatement(
                'SELECT SUM(*) FROM (SELECT COUNT(*) FROM table1 UNION ALL '
                'SELECT COUNT(*) from table2)',
              )
              as SelectStatement;

      final countStar = ExpressionResultColumn(
        expression: FunctionExpression(
          name: 'COUNT',
          parameters: StarFunctionParameter(),
        ),
      );

      _enforceFrom(
        stmt,
        SelectStatementAsSource(
          statement: CompoundSelectStatement(
            base: SelectStatement(
              columns: [countStar],
              from: TableReference('table1'),
            ),
            additional: [
              CompoundSelectPart(
                mode: CompoundSelectMode.unionAll,
                select: SelectStatement(
                  columns: [countStar],
                  from: TableReference('table2'),
                ),
              ),
            ],
          ),
        ),
      );
    });

    test('from a join', () {
      final stmt =
          parseStatement(
                'SELECT * FROM table1 '
                'INNER JOIN table2 USING (test) '
                'LEFT OUTER JOIN table3 ON TRUE',
              )
              as SelectStatement;

      _enforceFrom(
        stmt,
        JoinClause(
          primary: TableReference('table1'),
          joins: [
            Join(
              operator: JoinOperator(JoinOperatorKind.inner),
              query: TableReference('table2'),
              constraint: UsingConstraint(columnNames: ['test']),
            ),
            Join(
              operator: JoinOperator(JoinOperatorKind.left, outer: true),
              query: TableReference('table3'),
              constraint: OnConstraint(expression: BooleanLiteral(true)),
            ),
          ],
        ),
      );
    });

    test('table valued function', () {
      testStatement(
        '''
SELECT DISTINCT user.name
  FROM user, json_each(user.phone)
WHERE json_each.value LIKE '704-%';
        ''',
        SelectStatement(
          distinct: true,
          columns: [
            ExpressionResultColumn(
              expression: Reference(entityName: 'user', columnName: 'name'),
            ),
          ],
          from: JoinClause(
            primary: TableReference('user'),
            joins: [
              Join(
                operator: JoinOperator.comma(),
                query: TableValuedFunction(
                  'json_each',
                  ExprFunctionParameters(
                    parameters: [
                      Reference(entityName: 'user', columnName: 'phone'),
                    ],
                  ),
                ),
              ),
            ],
          ),
          where: StringComparisonExpression(
            left: Reference(entityName: 'json_each', columnName: 'value'),
            operator: token(TokenType.like),
            right: StringLiteral('704-%'),
          ),
        ),
      );
    });

    test('table-valued function with schema name', () {
      testStatement(
        'SELECT * FROM foo.bar()',
        SelectStatement(
          columns: [StarResultColumn()],
          from: TableValuedFunction(
            schemaName: 'foo',
            'bar',
            ExprFunctionParameters(),
          ),
        ),
      );
    });
  });

  group('join kinds', () {
    SelectStatement selectWith(Queryable from) {
      return SelectStatement(columns: [StarResultColumn()], from: from);
    }

    test('comma', () {
      testStatement(
        'SELECT * FROM foo, bar',
        selectWith(
          JoinClause(
            primary: TableReference('foo'),
            joins: [
              Join(
                operator: JoinOperator.comma(),
                query: TableReference('bar'),
              ),
            ],
          ),
        ),
      );
    });

    test('none', () {
      testStatement(
        'SELECT * FROM foo JOIN bar',
        selectWith(
          JoinClause(
            primary: TableReference('foo'),
            joins: [
              Join(
                operator: JoinOperator(JoinOperatorKind.none),
                query: TableReference('bar'),
              ),
            ],
          ),
        ),
      );
    });

    test('natural none', () {
      testStatement(
        'SELECT * FROM foo NATURAL JOIN bar',
        selectWith(
          JoinClause(
            primary: TableReference('foo'),
            joins: [
              Join(
                operator: JoinOperator(JoinOperatorKind.none, natural: true),
                query: TableReference('bar'),
              ),
            ],
          ),
        ),
      );
    });

    test('cross', () {
      testStatement(
        'SELECT * FROM foo CROSS JOIN bar',
        selectWith(
          JoinClause(
            primary: TableReference('foo'),
            joins: [
              Join(
                operator: JoinOperator(JoinOperatorKind.cross),
                query: TableReference('bar'),
              ),
            ],
          ),
        ),
      );
    });

    for (final natural in [true, false]) {
      group('with natural: $natural', () {
        final naturalText = natural ? 'NATURAL' : '';

        test('inner', () {
          testStatement(
            'SELECT * FROM foo $naturalText INNER JOIN bar',
            selectWith(
              JoinClause(
                primary: TableReference('foo'),
                joins: [
                  Join(
                    operator: JoinOperator(
                      JoinOperatorKind.inner,
                      natural: natural,
                    ),
                    query: TableReference('bar'),
                  ),
                ],
              ),
            ),
          );
        });

        for (final outer in [true, false]) {
          final outerText = outer ? 'OUTER' : '';
          const kinds = {
            'LEFT': JoinOperatorKind.left,
            'RIGHT': JoinOperatorKind.right,
            'FULL': JoinOperatorKind.full,
          };

          group('with outer: $outer', () {
            kinds.forEach((text, operatorKind) {
              test('operator $text', () {
                testStatement(
                  'SELECT * FROM foo $naturalText $text $outerText JOIN bar',
                  selectWith(
                    JoinClause(
                      primary: TableReference('foo'),
                      joins: [
                        Join(
                          operator: JoinOperator(
                            operatorKind,
                            natural: natural,
                            outer: outer,
                          ),
                          query: TableReference('bar'),
                        ),
                      ],
                    ),
                  ),
                );
              });
            });
          });
        }
      });
    }

    test('does not allow natural with comma', () {
      expectParseError('SELECT * FROM foo NATURAL, bar', span: ',');
    });

    test('does not allow natural with cross', () {
      expectParseError(
        'SELECT * FROM foo NATURAL CROSS JOIN bar',
        span: 'CROSS',
      );
    });

    test('does not allow INNER OUTER', () {
      expectParseError(
        'SELECT * FROM foo INNER OUTER CROSS JOIN bar',
        span: 'OUTER',
      );
    });
  });
}
