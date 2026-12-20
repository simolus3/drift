import 'dart:io';

import 'package:drift_sqflite/drift_sqflite.dart';
import 'package:drift_sqlite/drift_sqlite.dart';
import 'package:drift_testcases/tests.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path/path.dart';
import 'package:sqflite/sqflite.dart'
    show DatabaseException, getDatabasesPath, openDatabase;

class SqfliteExecutor extends TestExecutor {
  @override
  bool get supportsNestedTransactions => true;

  @override
  DriftConnection createConnection() {
    return DriftConnection(
      dialect: SqliteDialect.new,
      openConnection: (_) async {
        final path = join(await getDatabasesPath(), 'app.db');
        final db = await openDatabase(path, singleInstance: true);

        return SqfliteSession(db);
      },
    );
  }

  @override
  Future deleteData() async {
    final folder = await getDatabasesPath();
    final file = File(join(folder, 'app.db'));

    if (await file.exists()) {
      await file.delete();
    }
  }
}

Future<void> main() async {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  runAllTests(SqfliteExecutor());

  test('can rollback transactions', () async {
    final database = EmptyDb(
      DriftConnection(
        dialect: SqliteDialect.new,
        openConnection: (_) async {
          return SqfliteSession(await openDatabase(':memory:'));
        },
      ),
    );
    addTearDown(database.close);

    final expectedException = Exception('oops');

    try {
      await database
          .customSelect('select 1')
          .getSingle(); // ensure database is open/created

      await database.transaction(() async {
        await database.customSelect('select 1').watchSingle().first;
        throw expectedException;
      });
    } catch (e) {
      expect(e, expectedException);
    } finally {
      await database
          .customSelect('select 1')
          .getSingle()
          .timeout(
            const Duration(milliseconds: 500),
            onTimeout: () => fail('deadlock?'),
          );
    }
  });

  test('handles failing commits', () async {
    final database = EmptyDb(
      DriftConnection(
        dialect: SqliteDialect.new,
        openConnection: (_) async {
          return SqfliteSession(await openDatabase(':memory:'));
        },
      ),
    );
    addTearDown(database.close);

    await database.customStatement('PRAGMA foreign_keys = ON;');
    await database.customStatement('CREATE TABLE x (foo INTEGER PRIMARY KEY);');
    await database.customStatement(
      'CREATE TABLE y (foo INTEGER PRIMARY KEY '
      'REFERENCES x (foo) DEFERRABLE INITIALLY DEFERRED);',
    );

    // On Android, the failing commit of the transaction rolls it back implicitly,
    // causing the drift's rollback recovery to fail. This is expected and not
    // harmful since the end result (transaction not applied) is the same. On
    // iOS, the transaction stays active despite the failing commit.
    final expectedException = Platform.isAndroid
        ? isA<CouldNotRollBackException>()
        : isA<DatabaseException>();

    await expectLater(
      database.transaction(() async {
        await database.customStatement('INSERT INTO y VALUES (2);');
      }),
      throwsA(expectedException),
    );
  });
}

final class EmptyDb extends GeneratedDatabase {
  EmptyDb(super.q);

  @override
  DatabaseSchema get schema => .empty;

  @override
  final schemaVersion = 1;
}
