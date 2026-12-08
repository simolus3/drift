import 'package:sqlparser/sqlparser.dart';
import 'package:test/test.dart';

import 'data.dart';
import 'errors/utils.dart';

void main() {
  late SqlEngine engine;

  setUp(() {
    engine = SqlEngine(EngineOptions(version: SqliteVersion.v3_35));
    engine.registerTable(demoTable);
  });

  group('CREATE TRIGGER statements', () {
    group('delete', () {
      test('can use OLD references', () {
        final context = engine.analyze('''
CREATE TRIGGER my_trigger BEFORE DELETE ON demo BEGIN
  SELECT * FROM demo WHERE id = old.id;
END;
        ''');

        expect(context.errors, isEmpty);
      });

      test("can't use NEW references", () {
        final context = engine.analyze('''
CREATE TRIGGER my_trigger BEFORE DELETE ON demo BEGIN
   SELECT * FROM demo WHERE id = new.id;
END;
        ''');

        expect(
          context.errors,
          contains(
            analysisErrorWith(
              type: AnalysisErrorType.referencedUnknownTable,
              lexeme: 'new.id',
            ),
          ),
        );
      });
    });

    group('insert', () {
      test('can use NEW references', () {
        final context = engine.analyze('''
CREATE TRIGGER my_trigger BEFORE INSERT ON demo BEGIN
  SELECT * FROM demo WHERE id = new.id;
END;
        ''');

        expect(context.errors, isEmpty);
      });

      test("can't use OLD references", () {
        final context = engine.analyze('''
CREATE TRIGGER my_trigger BEFORE INSERT ON demo BEGIN
  SELECT * FROM demo WHERE id = old.id;
END;
        ''');

        expect(
          context.errors,
          contains(
            analysisErrorWith(
              type: AnalysisErrorType.referencedUnknownTable,
              lexeme: 'old.id',
            ),
          ),
        );
      });
    });

    test('update can use NEW and OLD references', () {
      final context = engine.analyze('''
CREATE TRIGGER my_trigger BEFORE UPDATE ON demo BEGIN
  SELECT * FROM demo WHERE id = new.id;
  INSERT INTO demo VALUES (1, old.content);
END;
      ''');
      expect(context.errors, isEmpty);
    });

    test('can refer to column in UPDATE OF', () {
      final context = engine.analyze('''
CREATE TRIGGER my_trigger BEFORE UPDATE OF content ON DEMO BEGIN
  SELECT * FROM demo;
END;
      ''');

      expect(context.errors, isEmpty);
    });

    test("can't use unqualified reference", () {
      final context = engine.analyze('''
CREATE TRIGGER my_trigger BEFORE DELETE ON DEMO WHEN id < 10 BEGIN
  SELECT * FROM demo;
END;
      ''');

      expect(context.errors, [
        analysisErrorWith(
          lexeme: 'id',
          type: AnalysisErrorType.referencedUnknownColumn,
        ),
      ]);
    });

    test("can't select from alias", () {
      final context = engine.analyze('''
CREATE TRIGGER my_trigger BEFORE DELETE ON demo BEGIN
  SELECT * FROM old;
END;
      ''');

      expect(context.errors, [
        analysisErrorWith(
          lexeme: 'old',
          type: AnalysisErrorType.referencedUnknownTable,
        ),
      ]);
    });
  });

  test('resolves index', () {
    final context = engine.analyze('CREATE INDEX foo ON demo (content)');
    context.expectNoError();

    final tableReference = context.root.allDescendants
        .whereType<TableReference>()
        .first;
    final columnReference =
        context.root.allDescendants.whereType<IndexedColumn>().first.expression
            as Reference;

    expect(tableReference.resolved, demoTable);
    expect(columnReference.resolvedColumn, isA<AvailableColumn>());
  });

  test("DO UPDATE action in upsert can refer to 'exluded'", () {
    final context = engine.analyze('''
INSERT INTO demo VALUES (?, ?)
  ON CONFLICT (id) DO UPDATE SET
    content = content || excluded.content;
    ''');

    expect(context.errors, isEmpty);
  });

  test('columns in an insert cannot refer to table', () {
    engine
        .analyze('INSERT INTO demo (content) VALUES (demo.content)')
        .expectError('demo.content');
  });

  test('columns from values statement', () {
    final context = engine.analyze("VALUES ('foo', 3), ('bar', 5)");

    expect(context.errors, isEmpty);
    final columns = (context.root as ResultSet).resolvedColumns!;

    expect(columns.map((e) => e.name), ['Column1', 'Column2']);
    expect(columns.map((e) => context.typeOf(e).type?.type), [
      BasicType.text,
      BasicType.int,
    ]);
  });

  test('columns from nested VALUES', () {
    final context = engine.analyze('SELECT Column1 FROM (VALUES (3))');

    expect(context.errors, isEmpty);
  });

  test('joining table with and without alias', () {
    final context = engine.analyze('''
      SELECT * FROM demo a
        JOIN demo ON demo.id = a.id
    ''');

    context.expectNoError();
  });

  test("from clause can't use its own table aliases", () {
    final context = engine.analyze('''
      SELECT * FROM demo a
        JOIN a b ON b.id = a.id
    ''');

    expect(context.errors, [
      analysisErrorWith(
        lexeme: 'a b',
        type: AnalysisErrorType.referencedUnknownTable,
      ),
      analysisErrorWith(
        lexeme: 'b.id',
        type: AnalysisErrorType.referencedUnknownTable,
      ),
    ]);
  });

  test('can use columns from deleted table', () {
    engine.analyze('DELETE FROM demo WHERE demo.id = 2').expectNoError();
  });

  test('gracefully handles tuples of different lengths in VALUES', () {
    final context = engine.analyze("VALUES ('foo', 3), ('bar')");

    expect(context.errors, isNotEmpty);
    final columns = (context.root as ResultSet).resolvedColumns!;

    expect(columns.map((e) => e.name), ['Column1', 'Column2']);
    expect(columns.map((e) => context.typeOf(e).type?.type), [
      BasicType.text,
      BasicType.int,
    ]);
  });

  test('handles update statement with from clause', () {
    // Example from here: https://www.sqlite.org/lang_update.html#upfrom
    engine
      ..registerTableFromSql('''
      CREATE TABLE inventory (
        itemId INTEGER PRIMARY KEY,
        quantity INTEGER NOT NULL DEFAULT 0,
      );
    ''')
      ..registerTableFromSql('''
      CREATE TABLE sales (
        itemId INTEGER NOT NULL,
        quantity INTEGER NOT NULL,
      );
    ''');

    final result = engine.analyze('''
      UPDATE inventory
        SET quantity = quantity - daily.amt
        FROM (SELECT sum(quantity) AS amt, itemId FROM sales GROUP BY 2)
          AS daily
        WHERE inventory.itemId = daily.itemId;
    ''');

    expect(result.errors, isEmpty);
  });

  group('resolves RETURNING clause', () {
    test('for simple inserts', () {
      final result = engine.analyze(
        "INSERT INTO demo (content) VALUES ('hi') RETURNING *;",
      );
      final returning = (result.root as InsertStatement).returnedResultSet;

      expect(returning, isNotNull);
      expect(returning!.resolvedColumns!.map((e) => e.name), ['id', 'content']);
    });

    test('for custom expressions', () {
      final result = engine.analyze(
        "INSERT INTO demo (content) VALUES ('hi') "
        'RETURNING content || content AS x;',
      );
      final returning = (result.root as InsertStatement).returnedResultSet!;

      expect(returning.resolvedColumns!.map((e) => e.name), ['x']);
    });

    test('star does not include other tables', () {
      final result = engine.analyze('''
        UPDATE demo SET content = ''
          FROM (SELECT * FROM demo) AS old
          RETURNING *;
      ''');
      final returning = (result.root as UpdateStatement).returnedResultSet!;
      expect(returning.resolvedColumns!.map((e) => e.name), ['id', 'content']);
    });

    test('can refer to columns from other tables', () {
      final result = engine.analyze('''
        UPDATE demo SET content = ''
          FROM (SELECT * FROM demo) AS old
          RETURNING old.id, old.content;
      ''');

      expect(result.errors, isEmpty);
    });
  });

  test('reports error when using star wihout tables', () {
    final result = engine.analyze('SELECT 1, 2, *;');

    expect(result.errors, hasLength(1));
    expect(
      result.errors.single,
      isA<AnalysisError>()
          .having(
            (e) => e.type,
            'type',
            AnalysisErrorType.starColumnWithoutTable,
          )
          .having((e) => e.source?.span?.text, 'source.span?.text', '*'),
    );
  });

  group('resolves target columns of INSERT', () {
    test('for regular tables', () {
      final root =
          engine.analyze('INSERT INTO demo VALUES (?, ?)').root
              as InsertStatement;

      expect(root.resolvedTargetColumns, hasLength(2));
    });

    test('when there are generated columns', () {
      engine.registerTableFromSql('''
        CREATE TABLE x (
          a TEXT NOT NULL,
          b TEXT GENERATED ALWAYS AS (a)
        );
      ''');

      final root =
          engine.analyze('INSERT INTO x VALUES (?, ?)').root as InsertStatement;

      expect(root.resolvedTargetColumns, hasLength(1));
    });
  });

  test('does not allow a subquery in from to read outer values', () {
    final result = engine.analyze(
      'SELECT * FROM demo d1, (SELECT * FROM demo i WHERE i.id = d1.id) d2;',
    );

    result.expectError('d1.id', type: AnalysisErrorType.referencedUnknownTable);
  });

  test('allows subquery expressions to read outer values', () {
    final result = engine.analyze(
      'SELECT * FROM demo d1 WHERE '
      'EXISTS (SELECT * FROM demo i WHERE i.id = d1.id);',
    );

    result.expectNoError();
  });

  test('names for alias to rowid', () {
    final outer =
        engine.analyze('SELECT RoWiD FROM demo').root as SelectStatement;
    expect(outer.resolvedColumns?.map((e) => e.name), ['id']);

    // These aliases somehow aren't renamed in nested queries
    final subquery =
        engine.analyze('SELECT * FROM (SELECT RoWiD FROM demo)').root
            as SelectStatement;
    expect(subquery.resolvedColumns?.map((e) => e.name), ['RoWiD']);

    final cte =
        engine
                .analyze('WITH x AS (SELECT RoWiD FROM demo) SELECT * FROM x')
                .root
            as SelectStatement;
    expect(cte.resolvedColumns?.map((e) => e.name), ['RoWiD']);
  });

  test('reports error for circular reference', () {
    final query = engine.analyze('WITH x AS (SELECT * FROM x) SELECT 1;');
    expect(query.errors, [
      analysisErrorWith(lexeme: 'x', type: AnalysisErrorType.circularReference),
    ]);
  });

  test('regression test for #2453', () {
    // https://github.com/simolus3/drift/issues/2453
    engine
      ..registerTableFromSql('CREATE TABLE persons (id INTEGER);')
      ..registerTableFromSql('CREATE TABLE cars (driver INTEGER);');

    final query = engine.analyze('''
SELECT * FROM cars
  JOIN persons second_person ON second_person.id = cars.driver
  JOIN persons ON persons.id = cars.driver;
''');
    query.expectNoError();
  });

  test('expands star columns', () {
    final engine = SqlEngine()
      ..registerTableFromSql('CREATE TABLE foo (bar INTEGER);');

    final result = engine.analyze("SELECT 'client' literal, * FROM foo;");
    final select = result.root as SelectStatement;

    expect(select.resolvedColumns?.map((e) => e.name), ['literal', 'bar']);
  });

  test('error for nonexisting table in IN expression', () {
    final query = engine.analyze('SELECT 1 IN no_such_table');
    query.expectError(
      'no_such_table',
      type: AnalysisErrorType.referencedUnknownTable,
    );
  });

  group('using and natural joins', () {
    final engine = SqlEngine(EngineOptions(version: SqliteVersion.v3_39))
      ..registerTableFromSql('CREATE TABLE a (id INTEGER NOT NULL, x TEXT);')
      ..registerTableFromSql('CREATE TABLE b (id INTEGER NOT NULL, y TEXT);')
      ..registerTableFromSql('CREATE TABLE c (id INTEGER NOT NULL, z TEXT);');

    List<Column> analyzeColumns(String sql) {
      final context = engine.analyze(sql);
      expect(context.errors, isEmpty);
      return (context.root as SelectStatement).resolvedColumns!;
    }

    Matcher usingColumn({
      required String primary,
      required List<String> others,
      bool isFullJoin = false,
    }) {
      String describe(Column c) => (c.source as TableColumn).toString();

      return isA<UsingColumn>()
          .having((e) => describe(e.innerColumn), 'innerColumn', primary)
          .having((e) => e.otherColumns.map(describe), 'otherColumns', others)
          .having((e) => e.isFullJoin, 'isFullJoin', isFullJoin);
    }

    test('de-duplicates', () {
      final columns = analyzeColumns('SELECT * FROM a NATURAL JOIN b;');
      expect(columns.map((e) => e.name), ['id', 'x', 'y']);
      expect(columns[0], usingColumn(primary: 'a.id', others: ['b.id']));
    });

    test('de-duplicates with USING', () {
      final columns = analyzeColumns('SELECT * FROM a JOIN b USING (id);');
      expect(columns.map((e) => e.name), ['id', 'x', 'y']);
      expect(columns[0], usingColumn(primary: 'a.id', others: ['b.id']));
    });

    test('resolves unqualified references', () {
      final context = engine.analyze(
        'SELECT id FROM a JOIN b USING (id) WHERE id > 3;',
      );
      expect(context.errors, isEmpty);

      final stmt = context.root as SelectStatement;
      final ref = (stmt.columns.single as ExpressionResultColumn).expression;
      expect(
        (ref as Reference).resolvedColumn,
        usingColumn(primary: 'a.id', others: ['b.id']),
      );
    });

    test('qualified star columns are unaffected', () {
      final columns = analyzeColumns('SELECT b.* FROM a JOIN b USING (id);');
      expect(columns.map((e) => e.name), ['id', 'y']);
    });

    test('merges across joins', () {
      final columns = analyzeColumns(
        'SELECT * FROM a NATURAL JOIN b RIGHT OUTER JOIN c USING (id);',
      );
      expect(columns.map((e) => e.name), ['id', 'x', 'y', 'z']);
      expect(
        columns[0],
        usingColumn(primary: 'c.id', others: ['a.id', 'b.id']),
      );
    });

    test('full joins', () {
      final columns = analyzeColumns('SELECT * FROM a FULL JOIN b USING (id);');
      expect(
        columns[0],
        usingColumn(primary: 'a.id', others: ['b.id'], isFullJoin: true),
      );
    });

    test('still reports ambiguous references to other tables', () {
      engine
          .analyze('SELECT ID FROM a JOIN b USING (id), c;')
          .expectError('ID', type: AnalysisErrorType.ambiguousReference);
    });

    test('reports unknown USING columns', () {
      engine
          .analyze('SELECT * FROM a JOIN b USING (x);')
          .expectError(
            'b USING (x)',
            type: .referencedUnknownColumn,
            message: contains(
              'Cannot join using column x, it is not present on the right-hand side',
            ),
          );
    });

    test('uses leftmost column for ambiguous inner joins', () {
      // this matches SQLite behavior...
      final columns = analyzeColumns(
        'SELECT * FROM a CROSS JOIN b JOIN c USING (id);',
      );
      expect(columns.map((e) => e.name), ['id', 'x', 'id', 'y', 'z']);
      expect(columns[0], usingColumn(primary: 'a.id', others: ['c.id']));

      // b.id is not merged, so unqualified references are ambiguous.
      engine
          .analyze('SELECT id FROM a CROSS JOIN b NATURAL JOIN c;')
          .expectError('id', type: AnalysisErrorType.ambiguousReference);
    });

    test('reports ambiguous USING columns for right and full joins', () {
      for (final join in ['RIGHT JOIN c USING (id)', 'NATURAL FULL JOIN c']) {
        final context = engine.analyze('SELECT * FROM a CROSS JOIN b $join;');
        expect(context.errors, [
          analysisErrorWith(type: AnalysisErrorType.ambiguousReference),
        ], reason: join);
      }
    });

    test('nullability', () {
      ResolvedType? typeOf(String sql) {
        final context = engine.analyze(sql);
        expect(context.errors, isEmpty);
        final stmt = context.root as SelectStatement;
        return context.typeOf(stmt.resolvedColumns!.single).type;
      }

      expect(
        typeOf('SELECT id FROM a LEFT JOIN b USING (id);')?.nullable,
        isFalse,
      );
      expect(
        typeOf('SELECT id FROM a RIGHT JOIN b USING (id);')?.nullable,
        isFalse,
      );

      expect(
        typeOf('SELECT id FROM a FULL JOIN b USING (id);')?.nullable,
        isTrue,
      );
      expect(
        typeOf('SELECT x FROM a FULL JOIN b USING (id);')?.nullable,
        isTrue,
      );
    });
  });
}
