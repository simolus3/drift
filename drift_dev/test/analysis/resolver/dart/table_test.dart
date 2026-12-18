import 'package:collection/collection.dart';
import 'package:drift_dev/src/analysis/driver/state.dart';
import 'package:drift_dev/src/analysis/options.dart';
import 'package:drift_dev/src/analysis/results/results.dart';
import 'package:sqlparser/sqlparser.dart' show ReferenceAction;
import 'package:test/test.dart';

import '../../test_utils.dart';

void main() {
  late TestBackend backend;

  setUpAll(() async {
    backend = await TestBackend.init({
      'a|lib/main.dart': '''
import 'package:drift/drift.dart';

TypeConverter<Dart, SQL> typeConverter<Dart, SQL>() {
  throw 'stub';
}

class TableWithCustomName extends Table {
  @override String get tableName => 'my-fancy-table';

  @override bool get withoutRowId => true;
}

class Users extends Table {
  /// The user id
  IntColumn get id => integer().autoIncrement()();
  /// The username
  ///
  /// The username must be between 6-32 characters
  TextColumn get name => text().named("user_name").withLength(min: 6, max: 32)();
  TextColumn get onlyMax => text().withLength(max: 100)();

  DateTimeColumn get defaults => dateTime().withDefault(currentDate)();
}

class CustomPrimaryKey extends Table {
  IntColumn get partA => integer()();
  IntColumn get partB => integer().customConstraint('custom')();

  @override
  Set<Column> get primaryKey => {partA, partB};
}

class WrongName extends Table {
    String constructTableName() => 'my-table-name';
    String get tableName => constructTableName();
}

mixin IntIdTable on Table {
  IntColumn get id => integer().autoIncrement()();
}

abstract class HasNameTable extends Table {
  TextColumn get name => text()();
}

class Foos extends HasNameTable with IntIdTable {
  TextColumn get name => text().nullable()();
}

class Socks extends Table {
  TextColumn get name => text()();
  IntColumn get id => integer()();

  @override
  Set<Column> get primaryKey => {id};
}

class ArchivedSocks extends Socks {
  TextColumn get archivedBy => text()();
  DateTimeColumn get archivedOn => dateTime()();
}

class WithAliasForRowId extends Table {
  IntColumn get id => integer()();
  TextColumn get name => text()();

  @override
  Set<Column> get primaryKey => {id};
}

class PrimaryKeyAndAutoIncrement extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get other => text()();

  @override
  Set<Column> get primaryKey => {other};
}

class InvalidConstraints extends Table {
  IntColumn get a => integer().autoIncrement().customConstraint('foo')();
  IntColumn get b => integer().customConstraint('a').customConstraint('b')();
}

class Properties extends Table {
  IntColumn get id => integer().autoIncrement()();
}

class Cats extends Table {
  IntColumn get id => integer().autoIncrement()();
}

class Messages extends Table {
  IntColumn get id => integer().autoIncrement()();
}

class Pianos extends Table {
  IntColumn get id => integer().autoIncrement()();
}
''',
    });
  });

  tearDownAll(() => backend.dispose());

  final uri = Uri.parse('package:a/main.dart');

  Future<ElementAnalysisState?> findTable(String dartName) async {
    final state = await backend.driver.resolveElements(uri);

    return state.analysis.values.firstWhereOrNull((e) {
      final result = e.result;
      if (result is DriftTable) {
        return result.baseDartName == dartName;
      } else {
        return false;
      }
    });
  }

  group('table names', () {
    test('use overridden name', () async {
      final result = await findTable('TableWithCustomName');
      final table = result!.result as DriftTable;

      expect(result.errorsDuringAnalysis, isEmpty);
      expect(table.schemaName, 'my-fancy-table');
      expect(table.withoutRowId, isTrue);
    });

    test('use re-cased class name', () async {
      final parsed = await findTable('Users');
      final table = parsed!.result as DriftTable;

      expect(parsed.errorsDuringAnalysis, isEmpty);
      expect(table.schemaName, 'users');
    });

    test('getter is named after the class by default', () async {
      final result = await findTable('TableWithCustomName');
      final table = result!.result as DriftTable;

      expect(
        table.computeDbGetterName(const DriftOptions.defaults()),
        'tableWithCustomName',
      );
    });

    test('getter uses sql name with useSqlTableNameForAccessors', () async {
      final withOption = await TestBackend.inTest(
        {
          'a|lib/a.dart': '''
import 'package:drift/drift.dart';

class TableWithCustomName extends Table {
  @override String get tableName => 'my-fancy-table';

  @override bool get withoutRowId => true;
}
''',
        },
        options: const DriftOptions.defaults(useSqlTableNameForAccessors: true),
      );

      final state = await withOption.analyze('package:a/a.dart');
      final table = state.analyzedElements.single as DriftTable;

      expect(table.schemaName, 'my-fancy-table');
      expect(
        table.computeDbGetterName(withOption.driver.options),
        'myFancyTable',
      );
    });

    test('reports discovery error for table with wrong name', () async {
      final state = await backend.driver.resolveElements(uri);
      expect(state.errorsDuringDiscovery, [
        isDriftError(
          contains('This getter must directly return a string literal'),
        ).withSpan('tableName'),
      ]);
    });
  });

  group("class name inflection", () {
    test("singularizes table name that end in -ies", () async {
      final result = await findTable('Properties');
      final table = result!.result as DriftTable;

      expect(table.nameOfRowClass, 'Property');
    });

    test("singularizes table name that end in -s", () async {
      final result = await findTable('Cats');
      final table = result!.result as DriftTable;

      expect(table.nameOfRowClass, 'Cat');
    });

    test("singularizes table name that end in -es", () async {
      final result = await findTable('Messages');
      final table = result!.result as DriftTable;

      expect(table.nameOfRowClass, 'Message');
    });

    test("singularizes table name that end in -os", () async {
      final result = await findTable('Pianos');
      final table = result!.result as DriftTable;

      expect(table.nameOfRowClass, 'Piano');
    });
  });
  group('Columns', () {
    test('should use field name if no name has been set explicitly', () async {
      final result = await findTable('Users');
      final table = result!.result as DriftTable;
      final idColumn = table.columns.singleWhere(
        (col) => col.nameInDart == 'id',
      );

      expect(idColumn.nameInSql, 'id');
    });

    test('should use explicit name, if it exists', () async {
      final result = await findTable('Users');
      final table = result!.result as DriftTable;
      final idColumn = table.columns.singleWhere(
        (col) => col.nameInDart == 'name',
      );

      expect(idColumn.nameInSql, 'user_name');
    });

    test('should parse min and max length for text columns', () async {
      final result = await findTable('Users');
      final table = result!.result as DriftTable;
      final idColumn = table.columns.singleWhere(
        (col) => col.nameInDart == 'name',
      );

      expect(
        idColumn.constraints,
        contains(LimitingTextLength(minLength: 6, maxLength: 32)),
      );
    });

    test('should only parse max length when relevant', () async {
      final table = (await findTable('Users'))!.result as DriftTable;
      final idColumn = table.columns.singleWhere(
        (col) => col.nameInDart == 'onlyMax',
      );

      expect(
        idColumn.constraints,
        contains(LimitingTextLength(maxLength: 100)),
      );
    });

    test('parses custom constraints', () async {
      final table = (await findTable('CustomPrimaryKey'))!.result as DriftTable;

      final partA = table.columns.singleWhere((c) => c.nameInDart == 'partA');
      final partB = table.columns.singleWhere((c) => c.nameInDart == 'partB');

      expect(partB.customConstraints, 'custom');
      expect(partA.customConstraints, isNull);
    });

    test('parsed default values', () async {
      final table = (await findTable('Users'))!.result as DriftTable;
      final defaultsColumn = table.columns.singleWhere(
        (c) => c.nameInSql == 'defaults',
      );

      expect(defaultsColumn.defaultArgument.toString(), 'currentDate');
    });

    test('parses documentation comments', () async {
      final table = (await findTable('Users'))!.result as DriftTable;
      final idColumn = table.columns.singleWhere(
        (col) => col.nameInSql == 'id',
      );

      final usernameColumn = table.columns.singleWhere(
        (col) => col.nameInSql == 'user_name',
      );

      expect(idColumn.documentationComment, '/// The user id');
      expect(
        usernameColumn.documentationComment,
        '/// The username\n///\n/// The username must be between 6-32 characters',
      );
    });
  });

  test('parses custom primary keys', () async {
    final table = (await findTable('CustomPrimaryKey'))!.result as DriftTable;

    final pkFromTable = table.tableConstraints
        .whereType<PrimaryKeyColumns>()
        .first;
    expect(pkFromTable.primaryKey, containsAll(table.columns));
    expect(
      table.columns.any(
        (column) => column.constraints.any((c) => c is PrimaryKeyColumn),
      ),
      isFalse,
    );
  });

  test('warns when using primaryKey and autoIncrement()', () async {
    final result = await findTable('PrimaryKeyAndAutoIncrement');

    expect(
      result!.errorsDuringAnalysis,
      contains(
        isDriftError(contains('override primaryKey and use autoIncrement()')),
      ),
    );
  });

  test('recognizes aliases for rowid', () async {
    final table = (await findTable('WithAliasForRowId'))!.result as DriftTable;
    final idColumn = table.columns.singleWhere((c) => c.nameInSql == 'id');

    expect(table.isColumnRequiredForInsert(idColumn), isFalse);
  });

  group('inheritance', () {
    test('from abstract classes or mixins', () async {
      final table = (await findTable('Foos'))!.result as DriftTable;

      expect(table.columns, hasLength(2));
      expect(
        table.columns.map((c) => c.nameInSql),
        containsAll(['id', 'name']),
      );
    });

    test('from regular classes', () async {
      final socks = (await findTable('Socks'))!.result as DriftTable;
      final archivedSocks =
          (await findTable('ArchivedSocks'))!.result as DriftTable;

      expect(socks.columns, hasLength(2));
      expect(socks.columns.map((c) => c.nameInSql), ['name', 'id']);

      expect(archivedSocks.columns, hasLength(4));
      expect(archivedSocks.columns.map((c) => c.nameInSql), [
        'name',
        'id',
        'archived_by',
        'archived_on',
      ]);

      final pkFromTable = archivedSocks.tableConstraints
          .whereType<PrimaryKeyColumns>()
          .first;
      expect(pkFromTable.primaryKey.map((e) => e.nameInSql), ['id']);
    });
  });

  test('reports errors around suspicous customConstraint uses', () async {
    final result = await findTable('InvalidConstraints');

    expect(
      result!.errorsDuringAnalysis,
      containsAll([
        isDriftError(
          allOf(
            contains('both drift-defined constraints'),
            contains('and a customConstraint()'),
          ),
        ).withSpan('a'),
        isDriftError(
          contains("You've already set custom constraints on this column"),
        ).withSpan('customConstraint'),
      ]),
    );
  });

  test('reads custom constraints from table', () async {
    final backend = await TestBackend.inTest({
      'a|lib/a.dart': '''
import 'package:drift/drift.dart';

class BadTable extends Table {
  IntColumn get id => integer().autoIncrement()();

  @override
  List<String> get customConstraints => constructConstraints();
}

class WithConstraints extends Table {
  IntColumn get id => integer().autoIncrement()();

  @override
  List<String> get customConstraints => [
    1, 'two', 'three'
  ];
}
''',
    });

    final state = await backend.analyze('package:a/a.dart');
    final badTable = state.analysis[state.id('bad_table')]!;
    final withConstraints = state.analysis[state.id('with_constraints')]!;

    expect((badTable.result as DriftTable).overrideTableConstraints, []);
    //expect(withConstraints.overrideTableConstraints, ['two', 'three']);

    expect(state.errorsDuringDiscovery, isEmpty);
    expect(badTable.errorsDuringAnalysis, [
      isDriftError(
        'This must return a list literal!',
      ).withSpan('customConstraints'),
    ]);
    expect(withConstraints.errorsDuringAnalysis, [
      isDriftError(
        contains(
          'can only verify custom constraints set as constant string literals',
        ),
      ).withSpan('1'),
      isDriftError('Could not parse this table constraint').withSpan("'two'"),
      isDriftError('Could not parse this table constraint').withSpan("'three'"),
    ]);
  });

  test('parses custom primary key constraint', () async {
    final backend = await TestBackend.inTest({
      'a|lib/a.dart': '''
import 'package:drift/drift.dart';

class FromConstraint extends Table {
  IntColumn get id => integer()();

  @override
  List<String> get customConstraints => [
    'PRIMARY KEY (id)'
  ];
}

class DuplicateFromOverride extends Table {
  IntColumn get id => integer()();

  @override
  Set<Column> get primaryKey => {id};

  @override
  List<String> get customConstraints => [
    'PRIMARY KEY (id)'
  ];
}

class DuplicateFromColumnConstraint extends Table {
  IntColumn get id => integer().autoIncrement()();

  @override
  List<String> get customConstraints => [
    'PRIMARY KEY (id)'
  ];
}

class UnknownColumn extends Table {
  IntColumn get id => integer()();

  @override
  List<String> get customConstraints => [
    'PRIMARY KEY (missing_ref)'
  ];
}
''',
    });

    final state = await backend.analyze('package:a/a.dart');

    final fromConstraint = state.analysis[state.id('from_constraint')]!;
    final duplicateOverride =
        state.analysis[state.id('duplicate_from_override')]!;
    final duplicateColumns =
        state.analysis[state.id('duplicate_from_column_constraint')]!;
    final unknownColumn = state.analysis[state.id('unknown_column')]!;

    {
      expect(fromConstraint.errorsDuringAnalysis, isEmpty);

      final table = fromConstraint.result as DriftTable;
      expect(table.fullPrimaryKey, hasLength(1));
      expect(table.tableConstraints, [isA<PrimaryKeyColumns>()]);
      expect(table.overrideTableConstraints, hasLength(1));
    }

    expect(duplicateOverride.errorsDuringAnalysis, [
      isDriftError(contains('already has a primary key declaration')),
    ]);
    expect(duplicateColumns.errorsDuringAnalysis, [
      isDriftError(contains('already has a primary key declaration')),
    ]);
    expect(unknownColumn.errorsDuringAnalysis, [
      isDriftError(contains("Columns missing_ref don't exist locally")),
    ]);
  });

  test('parses key constraints with COLLATE', () async {
    final backend = await TestBackend.inTest({
      'a|lib/a.dart': '''
import 'package:drift/drift.dart';

class WithCollation extends Table {
  TextColumn get foo => text()();
  TextColumn get bar => text()();

  @override
  List<String> get customConstraints => [
    'PRIMARY KEY (foo, bar COLLATE NOCASE)',
    'UNIQUE (foo, missing_ref COLLATE NOCASE)',
  ];
}
''',
    });

    final state = await backend.analyze('package:a/a.dart');
    final withCollation = state.analysis[state.id('with_collation')]!;

    // Columns behind a COLLATE are checked like other columns.
    expect(withCollation.errorsDuringAnalysis, [
      isDriftError(contains("Columns missing_ref don't exist locally")),
    ]);

    final table = withCollation.result as DriftTable;
    expect(table.fullPrimaryKey.map((e) => e.nameInSql), ['foo', 'bar']);
  });

  test('warns about foreign key references from customConstraints', () async {
    final backend = await TestBackend.inTest({
      'a|lib/a.dart': '''
import 'package:drift/drift.dart';

class References extends Table {
  IntColumn get id => integer().autoIncrement()();
}

class WithConstraints extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get foo => integer()();

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (bar) REFERENCES foo (bar)',
    'FOREIGN KEY (foo) REFERENCES "references" (bar)',
    'FOREIGN KEY (foo) REFERENCES "references" (id)',
  ];
}
''',
    });

    final state = await backend.analyze('package:a/a.dart');
    final withConstraints = state.analysis[state.id('with_constraints')]!;

    expect(withConstraints.errorsDuringAnalysis, [
      isDriftError("Columns bar don't exist locally."),
      isDriftError("`foo` could not be found in any import."),
      isDriftError("Columns bar not found in table `references`."),
    ]);
  });

  test('can resolve references from import', () async {
    final backend = await TestBackend.inTest({
      'a|lib/topic.dart': '''
import 'package:drift/drift.dart';

import 'language.dart';

class Topics extends Table {
  IntColumn get id => integer()();
  TextColumn get langCode => text()();
}

''',
      'a|lib/video.dart': '''
import 'package:drift/drift.dart';

import 'topic.dart';

class Videos extends Table {
  IntColumn get id => integer()();

  IntColumn get topicId => integer()();
  TextColumn get topicLang => text()();

  @override
  List<String> get customConstraints => [
        'FOREIGN KEY (topic_id, topic_lang) REFERENCES topics (id, lang_code)',
      ];
}
''',
    });

    final state = await backend.analyze('package:a/video.dart');
    backend.expectNoErrors();

    final table = state.analyzedElements.single as DriftTable;
    expect(
      table.references,
      contains(
        isA<DriftTable>().having((e) => e.schemaName, 'schemaName', 'topics'),
      ),
    );
  });

  test('supports autoIncrement on int64 columns', () async {
    final backend = await TestBackend.inTest({
      'a|lib/a.dart': '''
import 'package:drift/drift.dart';

class MyTable extends Table {
  Int64Column get id => int64().autoIncrement()();
}
''',
    });

    final state = await backend.analyze('package:a/a.dart');
    backend.expectNoErrors();

    final table = state.analyzedElements.single as DriftTable;
    final id = table.columns.single;
    expect(table.fullPrimaryKey, {id});
    expect(
      id.constraints,
      contains(
        isA<PrimaryKeyColumn>().having(
          (e) => e.isAutoIncrement,
          'isAutoIncrement',
          isTrue,
        ),
      ),
    );
  });

  test('warns about using ANY outside of strict tables', () async {
    final backend = await TestBackend.inTest({
      'a|lib/main.dart': '''
import 'package:drift/drift.dart';

class Preferences extends Table {
  TextColumn get key => text()();
  AnyColumn get value => sqliteAny()();
}
''',
    });

    final file = await backend.analyze('package:a/main.dart');

    expect(file.allErrors, [
      isDriftError(contains('is only meaningful for `STRICT` tables')),
    ]);
  });

  test('warns about non-constant custom constraints', () async {
    final backend = await TestBackend.inTest({
      'a|lib/main.dart': r'''
import 'package:drift/drift.dart';

@DataClassName('MyTable')
class MyTables extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get name => text().nullable()();
}

@DataClassName('MyOtherThing')
class MyOtherThings extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get otherId => integer()();
  IntColumn get blahId => integer()();
  TextColumn get name => text().nullable()();

  @override
  List<String> get customConstraints => ["UNIQUE(${otherId.name}, ${blahId.name})"];
}

''',
    });

    final file = await backend.analyze('package:a/main.dart');
    expect(file.allErrors, [
      isDriftError(
        contains(
          'can only verify custom constraints set as constant string literals.',
        ),
      ),
    ]);
  });

  test('supports dot shorthand syntax', () async {
    final backend = await TestBackend.inTest({
      'a|lib/main.dart': r'''
import 'package:drift/drift.dart';

class Users extends Table {
  IntColumn get id => integer().autoIncrement()();
  IntColumn get otherId => integer().references(Users, #id, onDelete: .cascade)();
}
''',
    });

    final file = await backend.analyze('package:a/main.dart');
    backend.expectNoErrors();

    final table = file.analyzedElements.single as DriftTable;
    final otherId = table.columns[1];
    expect(otherId.nameInSql, 'other_id');
    expect(
      otherId.constraints,
      contains(
        isA<ForeignKeyReference>().having(
          (e) => e.onDelete,
          'onDelete',
          ReferenceAction.cascade,
        ),
      ),
    );
  });

  test('can use references with correct casing', () async {
    // Regression test for https://github.com/simolus3/drift/issues/3817.
    final backend = await TestBackend.inTest({
      'a|lib/main.dart': r'''
import 'package:drift/drift.dart';

class User extends Table {
  late final userId = text()();
}

class UserReference extends Table {
  late final userId = text()();

  @override
  List<String> get customConstraints => [
    'FOREIGN KEY (userId) REFERENCES user (userId)'
  ];
}
''',
    }, options: DriftOptions.defaults(caseFromDartToSql: .camel));

    final results = await backend.analyze('package:a/main.dart');
    expect(results.allErrors, isEmpty);
  });

  test('can use circular references to self', () async {
    final backend = await TestBackend.inTest({
      'a|lib/main.dart': r'''
import 'package:drift/drift.dart';

class TableA extends Table {
  late final a = text().references(TableA, #a)();
}
''',
    });

    final file = await backend.analyze('package:a/main.dart');
    backend.expectNoErrors();

    final table = file.analyzedElements.single as DriftTable;
    expect(table.references, [table]);
  });

  test('can parse circular references', () async {
    final backend = await TestBackend.inTest({
      'a|lib/main.dart': r'''
import 'package:drift/drift.dart';

class TableA extends Table {
  late final a = text().references(TableB, #b)();
}

class TableB extends Table {
  late final b = text().references(TableA, #a)();
}
''',
    });

    final file = await backend.analyze('package:a/main.dart');
    backend.expectNoErrors();

    final [tableA, tableB] = file.analyzedElements.cast<DriftTable>().toList();
    expect(tableA.references, [tableB]);
    expect(tableB.references, [tableA]);
  });
}
