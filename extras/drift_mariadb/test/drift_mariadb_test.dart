import 'package:drift_mariadb/drift_mariadb.dart';
import 'package:drift3_testcases/tests.dart';
import 'package:mysql_client_plus/mysql_client_plus.dart';
import 'package:test/test.dart';

class MariaDbExecutor extends TestExecutor {
  @override
  bool get supportsReturning => true;

  @override
  bool get supportsNestedTransactions => true;

  @override
  DriftConnection createConnection() {
    final pool = MySQLConnectionPool(
      host: 'localhost',
      port: 3306,
      userName: 'root',
      password: 'password',
      databaseName: 'database',
      maxConnections: 1,
      secure: false,
    );

    return mariaDbDriftConnection(() async => pool);
  }

  @override
  Future clearDatabaseAndClose(Database db) async {
    await db.customStatement('DROP DATABASE `database`;');
    await db.customStatement('CREATE DATABASE `database`;');

    await db.close();
  }

  @override
  Future<void> deleteData() async {}
}

void main() {
  final executor = MariaDbExecutor();
  runAllTests(executor);

  test('throws when backslash escapes are disabled in dialect only', () async {
    // The test server uses the default sql_mode, which doesn't include
    // NO_BACKSLASH_ESCAPES.
    const dialect = MariaDbDialect.withOptions(
      MariaDbDialectOptions(backslashEscapes: false),
    );

    await expectLater(
      executor.createConnection().open(dialect),
      throwsA(
        isStateError.having(
          (e) => e.message,
          'message',
          contains('server has NO_BACKSLASH_ESCAPES disabled'),
        ),
      ),
    );
  });

  test('can include backtick in identifier', () async {
    final db = Database(executor.createConnection());
    addTearDown(db.close);
    addTearDown(executor.deleteData);

    final aliased = db.users.withAlias('u`');
    final stmt = db
        .select(db.friendships)
        .innerJoin(aliased, on: aliased.id.equalsExp(db.friendships.firstUser));

    expect(db.dialect.compile(stmt).sql, contains('AS `u```'));
    await stmt.get();
  });
}
