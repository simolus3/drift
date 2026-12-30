import 'package:sqlparser/sqlparser.dart';
import 'package:test/test.dart';

import '../data.dart';

void main() {
  final engine = SqlEngine(EngineOptions(driftOptions: const DriftSqlOptions()))
    ..registerTable(demoTable)
    ..registerTable(anotherTable);

  TypeResolver obtainResolver(String sql, {AnalyzeStatementOptions? options}) {
    final context = engine.analyze(sql, stmtOptions: options);
    return TypeResolver(TypeInferenceSession(context))..run(context.root);
  }

  Iterable<ResolvedType?> resolveVariableTypes(
    String sql, {
    AnalyzeStatementOptions? options,
  }) {
    final resolver = obtainResolver(sql, options: options);
    final session = resolver.session;
    return session.context.root.allDescendants.whereType<Variable>().map(
      (variable) => session.typeOf(variable),
    );
  }

  ResolvedType? resolveFirstVariable(
    String sql, {
    AnalyzeStatementOptions? options,
  }) {
    return resolveVariableTypes(sql, options: options).first;
  }

  ResolvedType? resolveResultColumn(String sql) {
    final resolver = obtainResolver(sql);
    final session = resolver.session;
    final stmt = session.context.root as BaseSelectStatement;
    return session.typeOf(stmt.resolvedColumns!.single);
  }

  test('resolves literals', () {
    expect(
      resolveResultColumn('SELECT NULL'),
      const ResolvedType(type: BasicType.nullType, nullable: true),
    );

    expect(resolveResultColumn('SELECT TRUE'), const ResolvedType.bool());
    expect(
      resolveResultColumn("SELECT x''"),
      const ResolvedType(type: BasicType.blob),
    );
    expect(
      resolveResultColumn("SELECT ''"),
      const ResolvedType(type: BasicType.text),
    );
    expect(
      resolveResultColumn('SELECT 3'),
      const ResolvedType(type: BasicType.int),
    );
    expect(
      resolveResultColumn('SELECT 3.5'),
      const ResolvedType(type: BasicType.real),
    );
    expect(
      resolveResultColumn('SELECT 1e5'),
      const ResolvedType(type: BasicType.real),
    );
  });

  test('infers boolean type in where conditions', () {
    expect(
      resolveFirstVariable('SELECT * FROM demo WHERE :foo'),
      const ResolvedType.bool(),
    );
  });

  test('does not infer boolean for grandchildren of where clause', () {
    expect(
      resolveFirstVariable("SELECT * FROM demo WHERE 'foo' = :foo"),
      const ResolvedType(type: BasicType.text),
    );
  });

  test('infers boolean type in a join ON clause', () {
    expect(
      resolveFirstVariable('SELECT * FROM demo JOIN tbl ON :foo'),
      const ResolvedType.bool(),
    );
  });

  test('infers type in a string concatenation', () {
    expect(
      resolveFirstVariable("SELECT '' || :foo"),
      const ResolvedType(type: BasicType.text),
    );
  });

  test('resolves arithmetic expressions', () {
    expect(
      resolveFirstVariable('SELECT ((3 + 4) * 5) = ?'),
      const ResolvedType(type: BasicType.int),
    );
  });

  group('cast expressions', () {
    test('resolve to type argument', () {
      expect(
        resolveResultColumn('SELECT CAST(3+4 AS TEXT)'),
        const ResolvedType(type: BasicType.text),
      );
    });

    test('allow anything as their operand', () {
      expect(resolveFirstVariable('SELECT CAST(? AS TEXT)'), null);
    });
  });

  group('iif', () {
    test('has type of arguments', () {
      expect(
        resolveResultColumn('SELECT IIF(false, 0, 1)'),
        const ResolvedType(type: BasicType.int),
      );
    });

    test('is nullable if argument is', () {
      expect(
        resolveResultColumn('SELECT IIF(false, NULL, 1)'),
        const ResolvedType(type: BasicType.int, nullable: true),
      );
    });

    test('is not nullable just because the condition is', () {
      expect(
        resolveResultColumn('SELECT IIF(NULL, 0, 1)'),
        const ResolvedType(type: BasicType.int),
      );
    });

    test('infers one argument based on the other', () {
      expect(
        resolveFirstVariable('SELECT IIF(false, ?, 1)'),
        const ResolvedType(type: BasicType.int),
      );
      expect(
        resolveFirstVariable('SELECT IIF(false, 0, ?)'),
        const ResolvedType(type: BasicType.int),
      );
    });

    test('infers condition', () {
      expect(
        resolveFirstVariable('SELECT IIF(?, 0, 1)'),
        const ResolvedType(type: BasicType.int, hints: [IsBoolean()]),
      );
    });

    test('infers variadic conditions and branch values', () {
      final engine = SqlEngine(EngineOptions(version: SqliteVersion.v3_49));
      final result = engine.analyze('''
        SELECT if(NULL, 1, ?, 2, 3), iif(0, 'first', 0, ?)
      ''');
      final stmt = result.root as SelectStatement;

      expect(result.errors, isEmpty);
      expect(stmt.resolvedColumns!.map(result.types2.typeOf), [
        const ResolvedType(type: BasicType.int),
        const ResolvedType(type: BasicType.text, nullable: true),
      ]);
      expect(
        stmt.allDescendants.whereType<Variable>().map(result.types2.typeOf),
        [ResolvedType.bool(), const ResolvedType(type: BasicType.text)],
      );
    });
  });

  group('types in insert statements', () {
    test('for VALUES', () {
      final resolver = obtainResolver(
        'INSERT INTO demo VALUES (:id, :content);',
      );
      final root = resolver.session.context.root;
      final variables = root.allDescendants.whereType<Variable>();

      final idVar = variables.singleWhere((v) => v.resolvedIndex == 1);
      final contentVar = variables.singleWhere((v) => v.resolvedIndex == 2);

      expect(resolver.session.typeOf(idVar), id.type);
      expect(resolver.session.typeOf(contentVar), content.type);
    });

    test('for SELECT', () {
      final resolver = obtainResolver('INSERT INTO demo SELECT :id, :content');
      final root = resolver.session.context.root;
      final variables = root.allDescendants.whereType<Variable>();

      final idVar = variables.singleWhere((v) => v.resolvedIndex == 1);
      final contentVar = variables.singleWhere((v) => v.resolvedIndex == 2);

      expect(resolver.session.typeOf(idVar), id.type);
      expect(resolver.session.typeOf(contentVar), content.type);
    });
  });

  test('recognizes that variables are the same', () {
    // semantically, :var and ?1 are the same variable
    final type = resolveFirstVariable('SELECT :var WHERE ?1');
    expect(type, const ResolvedType.bool());
  });

  test('respects variable types set from options', () {
    const type = ResolvedType(type: BasicType.text);
    // should resolve to string, even though it would be a boolean normally
    final found = resolveFirstVariable(
      'SELECT * FROM demo WHERE ?',
      options: const AnalyzeStatementOptions(indexedVariableTypes: {1: type}),
    );

    expect(found, type);
  });

  test('handles LIMIT clauses', () {
    const int = ResolvedType(type: BasicType.int);

    final type = resolveFirstVariable('SELECT 0 LIMIT ?');
    expect(type, int);

    final offsetType = resolveFirstVariable('SELECT 0 LIMIT 1, ?');
    expect(offsetType, int);
  });

  test('handles string matching expressions', () {
    final type = resolveFirstVariable(
      'SELECT * FROM demo WHERE content LIKE ?',
    );
    expect(type, const ResolvedType(type: BasicType.text));

    final escapedType = resolveFirstVariable(
      "SELECT * FROM demo WHERE content LIKE 'foo' ESCAPE ?",
    );
    expect(escapedType, const ResolvedType(type: BasicType.text));
  });

  group('function', () {
    test('timediff', () {
      final resultType = resolveResultColumn('SELECT timediff(?, ?)');
      final argType = resolveFirstVariable('SELECT timediff(?, ?)');

      // `timediff` returns NULL when an argument isn't a valid date or time.
      expect(
        resultType,
        const ResolvedType(type: BasicType.text, nullable: true),
      );
      expect(
        argType,
        const ResolvedType(type: BasicType.text, hints: [IsDateTime()]),
      );
    });

    test('octet_length', () {
      // A byte literal is never NULL, so neither is the length of it.
      expect(
        resolveResultColumn("SELECT octet_length(x'0102')"),
        equals(const ResolvedType(type: BasicType.int)),
      );
    });

    test('unicode can return null for an empty string', () {
      expect(
        resolveResultColumn("SELECT unicode('')"),
        equals(const ResolvedType(type: BasicType.int, nullable: true)),
      );
    });

    test('round', () {
      // SQLite always returns a REAL here, but drift intentionally reports an
      // int for the single-argument form, see TypeResolver.
      expect(resolveResultColumn('SELECT round(2.5)')!.type, BasicType.int);
      expect(resolveResultColumn('SELECT round(2)')!.type, BasicType.int);
      expect(
        resolveResultColumn('SELECT round(2.567, 2)')!.type,
        BasicType.real,
      );
    });

    test('julianday', () {
      final type = resolveResultColumn("SELECT julianday('now')")!;
      expect(type.type, BasicType.real);
      // `julianday` returns NULL for a NULL argument or an invalid date.
      expect(type.nullable, isTrue);
    });

    test('sqlite_compileoption_get', () {
      final get = resolveResultColumn('SELECT sqlite_compileoption_get(0)')!;
      expect(get.type, BasicType.text);
      // NULL if there is no compile option with that index.
      expect(get.nullable, isTrue);

      final used = resolveResultColumn(
        "SELECT sqlite_compileoption_used('X')",
      )!;
      expect(used.type, BasicType.int);
      expect(used.nullable, isFalse);
    });

    test('date and time functions are nullable', () {
      for (final expr in [
        "date('now')",
        "time('now')",
        "strftime('%Y', 'now')",
        "timediff('now', 'now')",
      ]) {
        final type = resolveResultColumn('SELECT $expr')!;
        expect(type.type, BasicType.text, reason: expr);
        // An invalid date, time or modifier string makes these return NULL,
        // just like `datetime` and `unixepoch`, which were already nullable.
        expect(type.nullable, isTrue, reason: expr);
      }
    });

    test('string functions returning a non-null text', () {
      for (final expr in ['char(65)', "hex('a')", 'quote(1)', 'typeof(1)']) {
        final type = resolveResultColumn('SELECT $expr')!;
        expect(type.type, BasicType.text, reason: expr);
        expect(type.nullable, isFalse, reason: expr);
      }
    });

    test('nth_value', () {
      final resolver = obtainResolver("SELECT nth_value('string', ?1) = ?2");
      final variables = resolver.session.context.root.allDescendants
          .whereType<Variable>()
          .iterator;
      variables.moveNext();
      final firstVar = variables.current;
      variables.moveNext();
      final secondVar = variables.current;

      expect(
        resolver.session.typeOf(firstVar),
        equals(const ResolvedType(type: BasicType.int)),
      );

      expect(
        resolver.session.typeOf(secondVar),
        equals(const ResolvedType(type: BasicType.text, nullable: true)),
      );
    });

    test('sign', () {
      expect(
        resolveResultColumn('SELECT sign(-2)'),
        // NULL for a NULL argument and for non-numeric arguments.
        equals(const ResolvedType(type: BasicType.int, nullable: true)),
      );
    });

    test('substring', () {
      expect(
        resolveResultColumn("SELECT substring('abc', 1, 1)"),
        equals(const ResolvedType(type: BasicType.text)),
      );

      expect(
        resolveResultColumn("SELECT substr(x'414243', 2)"),
        equals(const ResolvedType(type: BasicType.blob)),
      );
      expect(
        resolveResultColumn("SELECT substring(x'414243', 2, NULL)"),
        equals(const ResolvedType(type: BasicType.blob, nullable: true)),
      );
      expect(
        resolveResultColumn('SELECT substr(123, 2)'),
        equals(const ResolvedType(type: BasicType.text)),
      );
    });

    test('sqlite_source_id', () {
      expect(
        resolveResultColumn('SELECT sqlite_source_id()'),
        equals(const ResolvedType(type: BasicType.text)),
      );
    });

    test('like and glob', () {
      // `LIKE` and `GLOB` are keywords, so the function forms have to be
      // quoted to be parsed as a function call.
      expect(
        resolveResultColumn('SELECT "like"(\'a%\', \'abc\')'),
        equals(const ResolvedType.bool()),
      );
      expect(
        resolveResultColumn('SELECT "glob"(\'a*\', \'abc\')'),
        equals(const ResolvedType.bool()),
      );
      // The optional third argument of `like` is the escape character.
      expect(
        resolveResultColumn('SELECT "like"(\'a%\', \'abc\', \'^\')'),
        equals(const ResolvedType.bool()),
      );
    });

    test('like and glob infer their arguments as text', () {
      expect(
        resolveFirstVariable('SELECT "like"(?, \'abc\')'),
        equals(const ResolvedType(type: BasicType.text)),
      );
      expect(
        resolveFirstVariable('SELECT "glob"(?, \'abc\')'),
        equals(const ResolvedType(type: BasicType.text)),
      );
    });
  });

  group('case expressions', () {
    test('infers base clause from when', () {
      final type = resolveFirstVariable("SELECT CASE ? WHEN 1 THEN 'two' END");
      expect(type, const ResolvedType(type: BasicType.int));
    });

    test('infers when condition from base', () {
      final type = resolveFirstVariable("SELECT CASE 1 WHEN ? THEN 'two' END");
      expect(type, const ResolvedType(type: BasicType.int));
    });

    test('infers when conditions as boolean when no base is set', () {
      final type = resolveFirstVariable("SELECT CASE WHEN ? THEN 'two' END;");
      expect(type, const ResolvedType.bool());
    });

    test('infers type of whole when expression', () {
      final type = resolveResultColumn(
        "SELECT CASE WHEN false THEN 'one' "
        "WHEN true THEN 'two' ELSE 'three' END;",
      );
      expect(type, const ResolvedType(type: BasicType.text));
    });

    group('nullability', () {
      // SQLite returns NULL when no WHEN branch matches and there is no ELSE.
      const nonNull = ResolvedType(type: BasicType.text);
      const nullable = ResolvedType(type: BasicType.text, nullable: true);

      test('without ELSE is nullable', () {
        final type = resolveResultColumn(
          'SELECT CASE WHEN id > 1 THEN content END FROM demo;',
        );
        expect(type, nullable);
      });

      test('with a non-null ELSE stays non-nullable', () {
        final type = resolveResultColumn(
          "SELECT CASE WHEN id > 1 THEN content ELSE 'x' END FROM demo;",
        );
        expect(type, nonNull);
      });

      test('with ELSE NULL is nullable', () {
        final type = resolveResultColumn(
          'SELECT CASE WHEN id > 1 THEN content ELSE NULL END FROM demo;',
        );
        expect(type, nullable);
      });

      test('with a nullable THEN is nullable', () {
        final type = resolveResultColumn(
          "SELECT CASE WHEN id > 1 THEN NULLIF(content, 'a') ELSE 'x' END "
          'FROM demo;',
        );
        expect(type, nullable);
      });

      test('with base expression and without ELSE is nullable', () {
        final type = resolveResultColumn(
          "SELECT CASE id WHEN 1 THEN 'a' END FROM demo;",
        );
        expect(type, nullable);
      });

      test('with base expression and ELSE stays non-nullable', () {
        final type = resolveResultColumn(
          "SELECT CASE id WHEN 1 THEN 'a' ELSE 'b' END FROM demo;",
        );
        expect(type, nonNull);
      });

      test('nested without ELSE in a THEN is nullable', () {
        final type = resolveResultColumn(
          'SELECT CASE WHEN id > 1 THEN '
          "CASE WHEN id > 2 THEN 'a' END ELSE 'b' END FROM demo;",
        );
        expect(type, nullable);
      });

      test('nested without ELSE in the outer CASE is nullable', () {
        final type = resolveResultColumn(
          'SELECT CASE WHEN id > 1 THEN '
          "CASE WHEN id > 2 THEN 'a' ELSE 'b' END END FROM demo;",
        );
        expect(type, nullable);
      });
    });
  });

  test('can select columns', () {
    final type = resolveResultColumn('SELECT id FROM demo;');
    expect(type, const ResolvedType(type: BasicType.int));
  });

  test('infers type of EXISTS expressions', () {
    final type = resolveResultColumn('SELECT EXISTS(SELECT * FROM demo);');
    expect(type, const ResolvedType.bool());
  });

  test('resolves subqueries', () {
    expect(
      resolveResultColumn('SELECT (SELECT COUNT(*) FROM demo);'),
      const ResolvedType(type: BasicType.int, nullable: false),
    );

    expect(
      resolveResultColumn('SELECT (SELECT id FROM demo);'),
      const ResolvedType(type: BasicType.int, nullable: true),
    );

    expect(
      resolveResultColumn('SELECT (SELECT COUNT(*) == 0 FROM demo);'),
      const ResolvedType.bool(nullable: false),
    );

    expect(
      resolveResultColumn(
        'SELECT (SELECT COUNT(*) == 0 FROM demo GROUP BY id);',
      ),
      const ResolvedType.bool(nullable: true),
    );

    expect(
      resolveResultColumn('SELECT (SELECT IFNULL(MIN(id), 0) FROM demo);'),
      const ResolvedType(type: BasicType.int, nullable: false),
    );

    expect(
      resolveResultColumn(
        'SELECT (SELECT IFNULL(CAST(SUM(id) AS INT), 0) FROM demo);',
      ),
      const ResolvedType(type: BasicType.int, nullable: false),
    );
  });

  test('infers types for dart placeholders', () {
    final resolver = obtainResolver(r'SELECT * FROM demo WHERE $pred');
    final type = resolver.session.typeOf(
      resolver.session.context.root.allDescendants.firstWhere(
            (e) => e is DartExpressionPlaceholder,
          )
          as DartExpressionPlaceholder,
    );

    expect(type, const ResolvedType.bool());
  });

  test('supports unions', () {
    void check(String sql) {
      final resolver = obtainResolver(sql);
      final column = (resolver.session.context.root as CompoundSelectStatement)
          .resolvedColumns!
          .single;
      final type = resolver.session.typeOf(column)!;
      expect(type.type, BasicType.text);
      expect(type.nullable, isTrue);
    }

    check("SELECT 'foo' AS r UNION ALL SELECT NULL AS r");
    check("SELECT NULL AS r UNION ALL SELECT 'foo' AS r");
  });

  test('mixed types keep their nullability', () {
    engine.registerTableFromSql(
      'CREATE TABLE mixed (a TEXT, b INTEGER NOT NULL, c REAL);',
    );
    const text = ResolvedType(type: BasicType.text);
    const nullableText = ResolvedType(type: BasicType.text, nullable: true);

    expect(
      resolveResultColumn('SELECT b FROM mixed UNION ALL SELECT a FROM mixed'),
      nullableText,
    );
    expect(resolveResultColumn("VALUES ('a'), (NULL), (1)"), nullableText);
    expect(
      resolveResultColumn('SELECT CASE WHEN b THEN b ELSE a END FROM mixed'),
      nullableText,
    );
    expect(resolveResultColumn('SELECT IIF(b, b, a) FROM mixed'), nullableText);
    expect(
      resolveResultColumn('SELECT COALESCE(a, c) FROM mixed'),
      nullableText,
    );

    // No source can be NULL here, or coalesce has a non-nullable argument.
    expect(resolveResultColumn('SELECT COALESCE(a, b) FROM mixed'), text);
    expect(
      resolveResultColumn("SELECT b FROM mixed UNION ALL SELECT 'x'"),
      text,
    );
  });

  test('handles recursive CTEs', () {
    final type = resolveResultColumn('''
WITH RECURSIVE
  cnt(x) AS (
    SELECT 1
      UNION ALL
      SELECT x+1 FROM cnt
      LIMIT 1000000
    )
  SELECT x FROM cnt
      ''');

    expect(type, const ResolvedType(type: BasicType.int));
  });

  test('handles set components in updates', () {
    final type = resolveFirstVariable('UPDATE demo SET id = ?');
    expect(type, const ResolvedType(type: BasicType.int));
  });

  test('handles multi column set components in updates', () {
    final variableTypes = resolveVariableTypes(
      'UPDATE demo SET (id, content) = (?, ?)',
    );
    expect(variableTypes.first, const ResolvedType(type: BasicType.int));
    expect(
      variableTypes.elementAt(1),
      const ResolvedType(type: BasicType.text),
    );
  });

  test(
    'handles multi column set components in updates with select subquery',
    () {
      final variableTypes = resolveVariableTypes(
        'UPDATE demo SET (id, content) = (SELECT ?,?)',
      );
      expect(variableTypes.first, const ResolvedType(type: BasicType.int));
      expect(
        variableTypes.elementAt(1),
        const ResolvedType(type: BasicType.text),
      );
    },
  );

  test(
    'handles multi column set components in updates with values subquery',
    () {
      final variableTypes = resolveVariableTypes(
        'UPDATE demo SET (id, content) = (VALUES(?,?))',
      );
      expect(variableTypes.first, const ResolvedType(type: BasicType.int));
      expect(
        variableTypes.elementAt(1),
        const ResolvedType(type: BasicType.text),
      );
    },
  );

  test('infers offsets in frame specs', () {
    final type = resolveFirstVariable('SELECT SUM(id) OVER (ROWS ? PRECEDING)');
    expect(type, const ResolvedType(type: BasicType.int));
  });

  test('resolves type hints from between expressions', () {
    const dateTime = ResolvedType(type: BasicType.int, hints: [IsDateTime()]);
    final session = obtainResolver(
      'SELECT 1 WHERE :date BETWEEN :start AND :end',
      options: const AnalyzeStatementOptions(
        namedVariableTypes: {':date': dateTime},
      ),
    ).session;

    Variable? start, end;
    for (final variable
        in session.context.root.allDescendants.whereType<NamedVariable>()) {
      if (variable.name == 'start') start = variable;
      if (variable.name == 'end') end = variable;
    }
    assert(start != null && end != null);

    expect(session.typeOf(start!), dateTime);
    expect(session.typeOf(end!), dateTime);
  });

  group('IS IN expressions', () {
    test('infer the variable as an array type', () {
      final type = resolveFirstVariable('SELECT 3 IN ?');
      expect(type, const ResolvedType(type: BasicType.int, isArray: true));
    });

    test('does not infer the variable as an array when in a tuple', () {
      final type = resolveFirstVariable('SELECT 3 IN (?)');
      expect(type, const ResolvedType(type: BasicType.int, isArray: false));
    });
  });

  test('columns from LEFT OUTER joins are nullable', () {
    final resolver = obtainResolver('''
    WITH
     sq_1 (one ) AS (SELECT 1),
     sq_2 (two) AS (SELECT 2),
     sq_3 (three) AS (SELECT 3)

    SELECT one, two, three
     FROM sq_1
     LEFT JOIN sq_2
     LEFT OUTER JOIN sq_3
    ''');

    final session = resolver.session;
    final stmt = resolver.session.context.root as SelectStatement;
    final columns = stmt.resolvedColumns!;

    expect(session.typeOf(columns[0]), const ResolvedType(type: BasicType.int));
    expect(
      session.typeOf(columns[1]),
      const ResolvedType(type: BasicType.int, nullable: true),
    );
    expect(
      session.typeOf(columns[2]),
      const ResolvedType(type: BasicType.int, nullable: true),
    );
  });

  test('COLLATE keeps the type and nullability of its operand', () {
    engine.registerTableFromSql(
      'CREATE TABLE collated (a INTEGER NOT NULL, b TEXT, c REAL);',
    );

    // SQLite's COLLATE operator only assigns a collating sequence, the value
    // keeps its type: typeof(1 COLLATE NOCASE) is integer, and a NULL operand
    // gives NULL.
    expect(
      resolveResultColumn('SELECT b COLLATE NOCASE FROM collated'),
      const ResolvedType(type: BasicType.text, nullable: true),
    );
    expect(
      resolveResultColumn('SELECT c COLLATE RTRIM FROM collated'),
      const ResolvedType(type: BasicType.real, nullable: true),
    );
    expect(
      resolveResultColumn('SELECT a COLLATE BINARY FROM collated'),
      const ResolvedType(type: BasicType.int, nullable: false),
    );
    expect(
      resolveResultColumn('SELECT 1 COLLATE NOCASE'),
      const ResolvedType(type: BasicType.int),
    );
    expect(
      resolveResultColumn("SELECT 'a' COLLATE NOCASE"),
      const ResolvedType(type: BasicType.text),
    );
    expect(
      resolveFirstVariable('SELECT ? COLLATE BINARY'),
      const ResolvedType(type: BasicType.text),
    );
  });

  test('analyzes nested columns', () {
    engine.registerTableFromSql('''
      CREATE TABLE x (
        id INTEGER NOT NULL,
        other INTEGER
      );
    ''');

    final resolver = obtainResolver('''
      SELECT xxx.id FROM (
        SELECT * FROM (
          SELECT id FROM x
        ) xx
      ) xxx;
    ''');

    final session = resolver.session;
    final stmt = resolver.session.context.root as SelectStatement;
    final columns = stmt.resolvedColumns!;

    expect(columns, hasLength(1));
    expect(
      session.typeOf(columns[0]),
      const ResolvedType(type: BasicType.int, nullable: false),
    );
  });

  group('operators are nullable when an operand is', () {
    ResolvedType? columnType(String expression) {
      final engine = SqlEngine()
        ..registerTableFromSql(
          'CREATE TABLE t (a INTEGER NOT NULL, c INTEGER)',
        );
      final result = engine.analyze('SELECT $expression FROM t');
      final column = (result.root as SelectStatement).resolvedColumns!.single;
      return result.typeOf(column).type;
    }

    for (final operator in [
      '{} = 1',
      '{} != 1',
      '{} < 1',
      '{} >= 1',
      '{} > 0 AND 1',
      '{} > 0 OR 0',
      '{} BETWEEN 0 AND 1',
      '1 BETWEEN 0 AND {}',
      '{} IN (1, 2)',
      '1 IN ({})',
      '{} & 1',
      '{} << 1',
      // Nested operators, where the operand's nullability is found later
      'NOT ({} = 1)',
    ]) {
      test(operator, () {
        final nullable = columnType(operator.replaceAll('{}', 'c'));
        expect(nullable?.nullable, isTrue);

        final nonNullable = columnType(operator.replaceAll('{}', 'a'));
        expect(nonNullable?.nullable, isFalse);
      });
    }
  });
}
