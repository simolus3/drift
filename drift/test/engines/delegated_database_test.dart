import 'dart:async';

import 'package:drift/backends.dart';
import 'package:drift/drift.dart';
import 'package:drift/src/runtime/api/runtime_api.dart';
import 'package:mockito/mockito.dart';
import 'package:test/test.dart';

import '../generated/todos.dart';
import '../test_utils/test_utils.dart';

class _FakeExecutorUser extends QueryExecutorUser {
  @override
  Future<void> beforeOpen(
    QueryExecutor executor,
    OpeningDetails details,
  ) async {}

  @override
  int get schemaVersion => 1;
}

class _EmptyDb extends GeneratedDatabase {
  _EmptyDb(super.c);

  @override
  final List<TableInfo> allTables = const [];
  @override
  final int schemaVersion = 1;
}

MockDatabaseDelegate _mockDelegate() {
  final delegate = MockDatabaseDelegate();
  provideDummy<TransactionDelegate>(const NoTransactionDelegate());
  provideDummy<DbVersionDelegate>(const NoVersionDelegate());

  when(delegate.isOpen).thenAnswer((_) => Future.value(true));
  when(
    delegate.runSelect(any, any),
  ).thenAnswer((_) => Future.value(QueryResult.fromRows([])));
  when(delegate.runUpdate(any, any)).thenAnswer((_) => Future.value(3));
  when(delegate.runInsert(any, any)).thenAnswer((_) => Future.value(4));
  when(delegate.runCustom(any, any)).thenAnswer((_) => Future.value());
  when(delegate.runBatched(any)).thenAnswer((_) => Future.value());

  return delegate;
}

void main() {
  late MockDatabaseDelegate delegate;
  setUp(() => delegate = _mockDelegate());

  group('delegates queries', () {
    void runTests(bool sequential) {
      test('when sequential = $sequential', () async {
        final db = DelegatedDatabase(delegate, isSequential: sequential);
        await db.ensureOpen(_FakeExecutorUser());

        expect(await db.runSelect('select', const []), isEmpty);
        expect(await db.runUpdate('update', const []), 3);
        expect(await db.runInsert('insert', const []), 4);
        await db.runCustom('custom');
        final batched = BatchedStatements([], []);
        await db.runBatched(batched);

        verifyInOrder([
          delegate.isOpen,
          delegate.runSelect('select', const []),
          delegate.runUpdate('update', const []),
          delegate.runInsert('insert', const []),
          delegate.runCustom('custom', const []),
          delegate.runBatched(batched),
        ]);
      });
    }

    runTests(false);
    runTests(true);
  });

  group('migrations', () {
    late DelegatedDatabase db;
    final userDb = CustomQueryExecutorUser(
      schemaVersion: 3,
      beforeOpenCallback: (self, executor, details) async {
        await executor.ensureOpen(self);

        if (details.wasCreated) {
          await executor.runCustom('created', []);
        } else if (details.hadUpgrade) {
          await executor.runCustom('updated', [
            details.versionBefore,
            details.versionNow,
          ]);
        }
      },
    );

    setUp(() {
      when(delegate.isOpen).thenAnswer((_) => Future.value(false));
      db = DelegatedDatabase(delegate);
    });

    test('when the database does not support versions', () async {
      when(delegate.versionDelegate).thenReturn(const NoVersionDelegate());
      await db.ensureOpen(userDb);

      verify(delegate.open(userDb));
      verifyNever(delegate.runCustom(any, any));
    });

    test('when the database supports versions at opening', () async {
      when(
        delegate.versionDelegate,
      ).thenReturn(OnOpenVersionDelegate(() => Future.value(3)));
      await db.ensureOpen(userDb);

      verify(delegate.open(userDb));
      verifyNever(delegate.runCustom(any, any));
    });

    test('when the database supports dynamic version', () async {
      final version = MockDynamicVersionDelegate();
      when(version.schemaVersion).thenAnswer((_) => Future.value(3));
      when(delegate.versionDelegate).thenReturn(version);
      await db.ensureOpen(userDb);

      verify(delegate.open(userDb));
      verifyNever(delegate.runCustom(any, any));
      verify(version.schemaVersion);
      // Not running migrations from version 3 to 3
      verifyNever(version.setSchemaVersion(3));

      when(version.schemaVersion).thenAnswer((_) => Future.value(2));
      await db.ensureOpen(userDb);
      // Running migrations from version 2 to 3
      verify(version.setSchemaVersion(3));
    });

    test('handles database creations', () async {
      when(
        delegate.versionDelegate,
      ).thenReturn(OnOpenVersionDelegate(() => Future.value(0)));
      await db.ensureOpen(userDb);

      verify(delegate.runCustom('created', []));
    });

    test('handles database upgrades', () async {
      when(
        delegate.versionDelegate,
      ).thenReturn(OnOpenVersionDelegate(() => Future.value(1)));
      await db.ensureOpen(userDb);

      verify(delegate.runCustom('updated', argThat(equals([1, 3]))));
    });

    test('handles database downgrades', () async {
      final version = MockDynamicVersionDelegate();
      when(version.schemaVersion).thenAnswer((_) => Future.value(4));
      when(delegate.versionDelegate).thenReturn(version);
      await db.ensureOpen(userDb);

      verify(delegate.open(userDb));
      verify(delegate.runCustom('updated', argThat(equals([4, 3]))));
      verify(version.setSchemaVersion(3));
    });
  });

  group('transactions', () {
    late DelegatedDatabase db;

    setUp(() {
      db = DelegatedDatabase(delegate, isSequential: true);
    });

    test('when the delegate does not support transactions', () async {
      when(
        delegate.transactionDelegate,
      ).thenReturn(const NoTransactionDelegate());
      await db.ensureOpen(_FakeExecutorUser());

      final transaction = db.beginTransaction();
      await transaction.ensureOpen(_FakeExecutorUser());
      await transaction.runSelect('SELECT 1;', const []);
      await transaction.send();

      verifyInOrder([
        delegate.runCustom('BEGIN TRANSACTION', []),
        delegate.runSelect('SELECT 1;', const []),
        delegate.runCustom('COMMIT TRANSACTION', []),
      ]);
    });

    test('when committing or rolling back fails', () async {
      when(
        delegate.transactionDelegate,
      ).thenReturn(const NoTransactionDelegate());
      await db.ensureOpen(_FakeExecutorUser());
      when(
        delegate.runCustom('COMMIT TRANSACTION', []),
      ).thenAnswer((i) => Future.error('cannot commit'));
      when(
        delegate.runCustom('ROLLBACK TRANSACTION', []),
      ).thenAnswer((i) => Future.error('cannot rollback'));

      final transaction = db.beginTransaction();
      await transaction.ensureOpen(_FakeExecutorUser());
      await transaction.runSelect('SELECT 1;', const []);
      await expectLater(() async {
        try {
          await transaction.send();
        } catch (e) {
          await transaction.rollback();
        }
      }, throwsA('cannot rollback'));

      // Ensure that the database is still usable after this mishap
      await db.runSelect('SELECT 1', const []);
    });

    test('when the database supports transactions', () async {
      final transactionDelegate = MockSupportedTransactionDelegate();
      when(transactionDelegate.startTransaction(any)).thenAnswer((i) {
        (i.positionalArguments.single as void Function(QueryDelegate))(
          delegate,
        );
      });
      when(transactionDelegate.managesLockInternally).thenReturn(true);

      when(delegate.transactionDelegate).thenReturn(transactionDelegate);

      await db.ensureOpen(_FakeExecutorUser());
      final transaction = db.beginTransaction();
      await transaction.ensureOpen(_FakeExecutorUser());
      await transaction.send();

      verify(transactionDelegate.startTransaction(any));
    });

    test('supported transactions - begin fails', () async {
      final transactionDelegate = MockSupportedTransactionDelegate();
      final exception = Exception('expected');

      when(transactionDelegate.startTransaction(any)).thenAnswer((i) async {
        throw exception;
      });
      when(transactionDelegate.managesLockInternally).thenReturn(true);

      when(delegate.transactionDelegate).thenReturn(transactionDelegate);

      await db.ensureOpen(_FakeExecutorUser());
      final transaction = db.beginTransaction();

      await expectLater(
        transaction.ensureOpen(_FakeExecutorUser()),
        throwsA(exception),
      );
      // This is a no-op now that shouldn't throw
      await transaction.send();

      verify(transactionDelegate.startTransaction(any));
    });

    test('supported transactions - commit fails', () async {
      final transactionDelegate = MockSupportedTransactionDelegate();
      final exception = Exception('expected');

      when(transactionDelegate.startTransaction(any)).thenAnswer((i) async {
        await (i.positionalArguments.single
            as Future<Object?> Function(QueryDelegate))(delegate);
        throw exception;
      });
      when(transactionDelegate.managesLockInternally).thenReturn(true);

      when(delegate.transactionDelegate).thenReturn(transactionDelegate);

      await db.ensureOpen(_FakeExecutorUser());
      final transaction = db.beginTransaction();
      await transaction.ensureOpen(_FakeExecutorUser());
      await expectLater(transaction.send(), throwsA(exception));

      verify(transactionDelegate.startTransaction(any));
    });

    test('supported transactions - nested', () async {
      final transactionDelegate = MockSupportedTransactionDelegate();
      final nestedRunner = _mockDelegate();

      when(transactionDelegate.startTransaction(any)).thenAnswer((i) {
        (i.positionalArguments.single as void Function(QueryDelegate))(
          delegate,
        );
      });
      when(transactionDelegate.startNested).thenReturn((parent, block) async {
        await block(nestedRunner);
      });
      when(delegate.transactionDelegate).thenReturn(transactionDelegate);

      final wrapped = TodoDb(db)
        ..migration = MigrationStrategy(onCreate: (m) async {});

      await wrapped.transaction(() async {
        await wrapped.transaction(() async {
          await wrapped.customSelect('SELECT 1').get();
        }, requireNew: true);
      });

      verifyInOrder([
        transactionDelegate.startTransaction(any),
        transactionDelegate.startNested,
        nestedRunner.runSelect(any, any),
      ]);
    });
  });

  group('beginExclusive', () {
    late DelegatedDatabase db;

    setUp(() {
      db = DelegatedDatabase(delegate, isSequential: true);
    });

    test('locks the database when opened', () async {
      await db.ensureOpen(_FakeExecutorUser());

      final exclusiveA = db.beginExclusive();
      final exclusiveB = db.beginExclusive();

      await exclusiveA.ensureOpen(_FakeExecutorUser());
      final second = Completer<bool>.sync();
      exclusiveB.ensureOpen(_FakeExecutorUser()).then(second.complete);

      await pumpEventQueue();
      expect(second.isCompleted, isFalse);

      await exclusiveA.close();
      await second.future;
      await exclusiveB.close();
    });

    test('prevents concurrent transactions', () async {
      await db.ensureOpen(_FakeExecutorUser());

      final exclusive = db.beginExclusive();
      final transaction = db.beginTransaction();

      await exclusive.ensureOpen(_FakeExecutorUser());
      final second = Completer<bool>.sync();
      transaction.ensureOpen(_FakeExecutorUser()).then(second.complete);

      await pumpEventQueue();
      expect(second.isCompleted, isFalse);

      await exclusive.close();
      await second.future;
      await transaction.close();
    });

    test('supports transactions', () async {
      await db.ensureOpen(_FakeExecutorUser());

      final exclusive = db.beginExclusive();
      await exclusive.ensureOpen(_FakeExecutorUser());

      final transaction = exclusive.beginTransaction();
      await transaction.ensureOpen(_FakeExecutorUser());

      final outerDone = Completer<void>.sync();
      exclusive.runCustom('').then(outerDone.complete);

      await pumpEventQueue();
      expect(outerDone.isCompleted, isFalse);

      await transaction.send();
      await outerDone.future;
      await exclusive.close();
    });
  });

  group('open and close', () {
    test('throws when being used before ensureOpen is complete', () async {
      final db = DelegatedDatabase(delegate);
      expect(db.runSelect('', []), throwsA(isA<StateError>()));
    });

    test('does not do anything when closing before opening', () async {
      final db = DelegatedDatabase(delegate);
      await db.close();

      verifyNever(delegate.close());
    });

    test('throws when opening after closing', () async {
      final db = DelegatedDatabase(delegate);
      await db.ensureOpen(_FakeExecutorUser());
      await db.close();

      expect(db.ensureOpen(_FakeExecutorUser()), throwsStateError);
    });

    test('throws when using after closing', () async {
      final db = DelegatedDatabase(delegate);
      await db.ensureOpen(_FakeExecutorUser());
      await db.close();

      expect(db.runSelect('SELECT 1', []), throwsStateError);
    });

    test('does not close more than once', () async {
      final db = DelegatedDatabase(delegate);
      await db.ensureOpen(_FakeExecutorUser());
      await db.close();
      await db.close();

      verify(delegate.close()).called(1);
    });
  });

  test('scoped external blocks', () async {
    final rawDb = DelegatedDatabase(delegate, isSequential: true);
    final db = _EmptyDb(rawDb);

    await db.customSelect('SELECT 1').get();
    final secondDelegate = _mockDelegate();
    await db.runConnectionZoned(
      _CustomExecutor(db, rawDb.externalExecutor(secondDelegate)),
      () async {
        await db.customStatement("SELECT 'inner'");
      },
    );

    verify(secondDelegate.runCustom("SELECT 'inner'", []));
    verifyNever(delegate.runCustom("SELECT 'inner'", []));
  });

  test(
    'does not reopen a dropped connection while a transaction is active',
    () async {
      final droppable = _DroppableDelegate();
      final db = _EmptyDb(DelegatedDatabase(droppable));

      final inTx = Completer<void>();
      final resume = Completer<void>();

      final txFuture = db.transaction(() async {
        await db.customStatement('INSERT INTO t VALUES (1)');
        inTx.complete();
        await resume.future;
        await db.customStatement('INSERT INTO t VALUES (2)');
      });

      await inTx.future;
      expect(droppable.openCount, 1);

      // Simulate the connection dropping mid-transaction.
      droppable.dropConnection();

      // An unrelated query arrives and calls ensureOpen(). It must wait for the
      // active transaction to finish instead of replacing the connection under
      // the transaction.
      final otherQuery = db.customSelect('SELECT 1').get();
      await pumpEventQueue();
      expect(droppable.openCount, 1);

      resume.complete();
      await expectLater(txFuture, throwsA(isA<CouldNotRollBackException>()));

      // Once the transaction has ended, the unrelated query reopens and runs.
      await otherQuery;
      expect(droppable.openCount, 2);
      expect(droppable.statementsOnSession[2], isNot(contains('COMMIT')));
      expect(
        droppable.statementsOnSession[2],
        isNot(contains('INSERT INTO t VALUES (2)')),
      );

      await db.close();
    },
  );
}

final class _DroppableDelegate extends DatabaseDelegate {
  int openCount = 0;
  bool _open = false;
  final Map<int, List<String>> statementsOnSession = {};

  @override
  bool get isOpen => _open;

  @override
  Future<void> open(QueryExecutorUser user) async {
    openCount++;
    _open = true;
    statementsOnSession[openCount] = [];
  }

  void dropConnection() {
    _open = false;
  }

  void _record(String sql) {
    if (!_open) {
      throw StateError('Connection dropped');
    }
    statementsOnSession[openCount]!.add(sql);
  }

  @override
  TransactionDelegate get transactionDelegate => const NoTransactionDelegate();

  @override
  DbVersionDelegate get versionDelegate => NoVersionDelegate();

  @override
  Future<void> runBatched(BatchedStatements statements) async {
    _record('BATCH');
  }

  @override
  Future<void> runCustom(String statement, List<Object?> args) async {
    _record(statement);
  }

  @override
  Future<int> runInsert(String statement, List<Object?> args) async {
    _record(statement);
    return 0;
  }

  @override
  Future<QueryResult> runSelect(String statement, List<Object?> args) async {
    _record(statement);
    return QueryResult(const [], const []);
  }

  @override
  Future<int> runUpdate(String statement, List<Object?> args) async {
    _record(statement);
    return 0;
  }
}

final class _CustomExecutor extends DatabaseConnectionUser {
  @override
  final GeneratedDatabase attachedDatabase;

  _CustomExecutor(this.attachedDatabase, super.executor);
}
