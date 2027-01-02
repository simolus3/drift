@TestOn('browser')
library;

import 'package:drift/drift.dart';
import 'package:drift/src/web/wasm_setup/navigator_locks_interceptor.dart';
import 'package:drift/wasm.dart';
import 'package:sqlite3/wasm.dart';
import 'package:test/test.dart';

import '../../generated/todos.dart';
import '../../test_utils/database_web.dart' as loader;

void main() {
  late WasmSqlite3 sqlite3;

  setUpAll(() async {
    final sqlite = sqlite3 = await loader.sqlite3;
    sqlite.registerVirtualFileSystem(InMemoryFileSystem(), makeDefault: true);
  });

  late CommonDatabase rawDb;

  setUp(() => rawDb = sqlite3.openInMemory());
  tearDown(() => rawDb.close());

  QueryExecutor connect() {
    return NavigatorLocksExecutor(
      WasmDatabase.opened(rawDb, closeUnderlyingOnClose: false),
      'navigator-locks',
    );
  }

  test('smoke test', () async {
    final db = TodoDb(connect());
    addTearDown(db.close);
    await db.todosTable.insertOne(
      TodosTableCompanion.insert(content: 'test content'),
    );

    expect(await db.todosTable.all().get(), isNotEmpty);
  });

  test("can't have concurrent transactions", () async {
    var concurrentTransactions = 0;
    var totalTransactions = 0;

    Future<void> handleTransaction() async {
      concurrentTransactions++;
      totalTransactions++;

      try {
        expect(concurrentTransactions, 1);
        await pumpEventQueue();
        expect(concurrentTransactions, 1);
      } finally {
        concurrentTransactions--;
      }
    }

    final a = TodoDb(connect());
    final b = TodoDb(connect());
    addTearDown(a.close);
    addTearDown(b.close);

    final futures = <Future<void>>[];

    for (var i = 0; i < 10; i++) {
      futures.add(a.transaction(handleTransaction));
      futures.add(b.transaction(handleTransaction));
    }

    await futures.wait;
    expect(totalTransactions, 20);
  });

  test('can nest transactions', () async {
    final a = TodoDb(connect());
    addTearDown(a.close);

    await a.transaction(() async {
      await a.transaction(() async {
        await a.exclusively(() async {});
      });
    });
  });

  test("can't have concurrent exclusive", () async {
    var concurrentTransactions = 0;
    var totalTransactions = 0;

    Future<void> handleExlusive() async {
      concurrentTransactions++;
      totalTransactions++;

      try {
        expect(concurrentTransactions, 1);
        await pumpEventQueue();
        expect(concurrentTransactions, 1);
      } finally {
        concurrentTransactions--;
      }
    }

    final a = TodoDb(connect());
    final b = TodoDb(connect());
    addTearDown(a.close);
    addTearDown(b.close);

    final futures = <Future<void>>[];

    for (var i = 0; i < 10; i++) {
      futures.add(a.exclusively(handleExlusive));
      futures.add(b.exclusively(handleExlusive));
    }

    await futures.wait;
    expect(totalTransactions, 20);
  });

  test('returns lock when a transaction fails to open', () async {
    final a = TodoDb(
      NavigatorLocksExecutor(
        WasmDatabase.opened(sqlite3.openInMemory()),
        'navigator-locks',
      ),
    );
    await a.todosTable.all().get();

    final transactions = [
      for (var i = 0; i < 3; i++) a.transaction(() => pumpEventQueue()),
    ];
    await Future<void>.delayed(const Duration(milliseconds: 1));
    await a.close();
    await transactions.map((f) => f.then((_) {}, onError: (_) {})).wait;

    final b = TodoDb(connect());
    addTearDown(b.close);
    await expectLater(
      b.todosTable.all().get().timeout(const Duration(seconds: 5)),
      completes,
    );
  });
}
