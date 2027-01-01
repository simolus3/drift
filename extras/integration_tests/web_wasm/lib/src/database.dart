import 'package:drift3_preview/drift.dart';
import 'package:drift_sqlite/drift_sqlite.dart';

part 'database.g.dart';

class TestTable extends Table {
  IntColumn get id => integer().autoIncrement();
  TextColumn get content => text();
}

@DriftDatabase(tables: [TestTable])
final class TestDatabase extends _$TestDatabase {
  TestDatabase(super.implementation);

  @override
  MigrationStrategy get migration => MigrationStrategy(
    onUpgrade: (m, from, to) async {
      await into(
        testTable,
      ).insert(TestTableCompanion.insert(content: 'from onUpgrade migration'));
    },
  );

  @override
  int schemaVersion = 1;
}
